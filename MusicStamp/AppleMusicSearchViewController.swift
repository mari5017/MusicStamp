//
//  AppleMusicSearchViewController.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/03/28.
//

import MusicKit
import UIKit

final class AppleMusicSearchViewController: UIViewController {

    private struct SearchResult: Hashable {
        let song: StickerSong
        let source: SearchSource
    }

    private enum SearchSource: String {
        case appleMusic = "Apple Music"
        case itunes = "iTunes Search"
    }

    private struct ITunesSearchResponse: Decodable {
        let results: [ITunesSong]
    }

    private struct ITunesSong: Decodable {
        let trackId: Int?
        let trackName: String?
        let artistName: String?
        let artworkUrl100: String?
        let previewUrl: String?
    }

    var onSongSelected: ((StickerSong) -> Void)?

    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyStateLabel = UILabel()
    private let loadingIndicator = UIActivityIndicatorView(style: .large)

    private var searchTask: Task<Void, Never>?
    private var results: [SearchResult] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        configureLayout()
    }

    deinit {
        searchTask?.cancel()
    }

    private func configureLayout() {
        view.backgroundColor = UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1.0)
        navigationItem.title = "曲を検索"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: self,
            action: #selector(closeTapped)
        )

        searchBar.translatesAutoresizingMaskIntoConstraints = false
        tableView.translatesAutoresizingMaskIntoConstraints = false
        emptyStateLabel.translatesAutoresizingMaskIntoConstraints = false
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false

        searchBar.placeholder = "曲名またはアーティスト名で検索"
        searchBar.delegate = self
        searchBar.searchBarStyle = .minimal
        searchBar.returnKeyType = .search
        searchBar.becomeFirstResponder()

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .singleLine
        tableView.dataSource = self
        tableView.delegate = self

        emptyStateLabel.text = "曲を検索"
        emptyStateLabel.font = .systemFont(ofSize: 16, weight: .medium)
        emptyStateLabel.textColor = UIColor(red: 0.43, green: 0.42, blue: 0.48, alpha: 1.0)
        emptyStateLabel.textAlignment = .center
        emptyStateLabel.numberOfLines = 0

        loadingIndicator.hidesWhenStopped = true

        view.addSubview(searchBar)
        view.addSubview(tableView)
        view.addSubview(emptyStateLabel)
        view.addSubview(loadingIndicator)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 8),
            searchBar.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 12),
            searchBar.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -12),

            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),

            emptyStateLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyStateLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyStateLabel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 32),
            emptyStateLabel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -32),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @objc
    private func closeTapped() {
        dismiss(animated: true)
    }

    private func performSearch(with query: String) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            results = []
            emptyStateLabel.text = "曲を検索"
            emptyStateLabel.isHidden = false
            tableView.reloadData()
            return
        }

        searchTask?.cancel()
        loadingIndicator.startAnimating()
        emptyStateLabel.isHidden = true

        searchTask = Task { [weak self] in
            guard let self else { return }

            do {
                let musicKitResults = try await self.searchWithMusicKit(term: trimmedQuery)
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    self.results = musicKitResults
                    self.loadingIndicator.stopAnimating()
                    self.warmPreviewCache(for: musicKitResults)

                    if self.results.isEmpty {
                        self.emptyStateLabel.text = "検索結果が見つかりませんでした"
                        self.emptyStateLabel.isHidden = false
                    } else {
                        self.emptyStateLabel.text = ""
                        self.emptyStateLabel.isHidden = true
                    }

                    self.tableView.reloadData()
                }
            } catch {
                guard !Task.isCancelled else { return }

                do {
                    let fallbackResults = try await self.searchWithITunes(term: trimmedQuery)
                    guard !Task.isCancelled else { return }

                    await MainActor.run {
                        self.results = fallbackResults
                        self.loadingIndicator.stopAnimating()
                        self.warmPreviewCache(for: fallbackResults)
                        self.emptyStateLabel.text = self.results.isEmpty
                            ? "検索結果が見つかりませんでした"
                            : "Apple Music検索が使えなかったため、iTunes Search の結果を表示しています。"
                        self.emptyStateLabel.isHidden = !self.results.isEmpty
                        self.tableView.reloadData()
                    }
                } catch {
                    guard !Task.isCancelled else { return }

                    await MainActor.run {
                        self.results = []
                        self.loadingIndicator.stopAnimating()
                        self.emptyStateLabel.text = "検索に失敗しました。\nネットワーク接続とApple Music設定を確認してください。"
                        self.emptyStateLabel.isHidden = false
                        self.tableView.reloadData()
                    }
                }
            }
        }
    }

    private func searchWithMusicKit(term: String) async throws -> [SearchResult] {
        var request = MusicCatalogSearchRequest(term: term, types: [MusicKit.Song.self])
        request.limit = 25
        let response = try await request.response()
        let itunesResults = (try? await searchWithITunes(term: term)) ?? []
        let previewLookup = itunesResults.reduce(into: [String: URL]()) { partialResult, result in
            let key = normalizedLookupKey(title: result.song.title, artistName: result.song.artistName)
            if partialResult[key] == nil, let previewURL = result.song.previewURL {
                partialResult[key] = previewURL
            }
        }

        let mappedResults: [SearchResult] = response.songs.map { song in
            let lookupKey = normalizedLookupKey(title: song.title, artistName: song.artistName)
            return SearchResult(
                song: StickerSong(
                    id: String(describing: song.id),
                    title: song.title,
                    artistName: song.artistName,
                    artworkURL: song.artwork?.url(width: 240, height: 240),
                    previewURL: previewLookup[lookupKey]
                ),
                source: .appleMusic
            )
        }

        if !mappedResults.isEmpty {
            return mappedResults
        }

        return try await searchWithITunes(term: term)
    }

    private func searchWithITunes(term: String) async throws -> [SearchResult] {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "25"),
            URLQueryItem(name: "country", value: "JP"),
            URLQueryItem(name: "lang", value: "ja_jp")
        ]

        guard let url = components?.url else {
            throw URLError(.badURL)
        }

        let (data, _) = try await URLSession.shared.data(from: url)
        let response = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)

        return response.results.compactMap { item in
            guard
                let trackId = item.trackId,
                let title = item.trackName,
                let artistName = item.artistName
            else {
                return nil
            }

            return SearchResult(
                song: StickerSong(
                    id: "itunes-\(trackId)",
                    title: title,
                    artistName: artistName,
                    artworkURL: URL(string: item.artworkUrl100 ?? ""),
                    previewURL: URL(string: item.previewUrl ?? "")
                ),
                source: .itunes
            )
        }
    }

    private func normalizedLookupKey(title: String, artistName: String) -> String {
        "\(title.lowercased())|\(artistName.lowercased())"
    }

    private func warmPreviewCache(for results: [SearchResult]) {
        let previewURLs = Array(Set(results.compactMap(\.song.previewURL))).prefix(8)
        guard !previewURLs.isEmpty else { return }

        Task {
            await PreviewAudioLoader.shared.preload(urls: Array(previewURLs))
        }
    }
}

extension AppleMusicSearchViewController: UISearchBarDelegate {
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        performSearch(with: searchBar.text ?? "")
    }
}

extension AppleMusicSearchViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        results.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cellIdentifier = "SearchResultCell"
        let cell = tableView.dequeueReusableCell(withIdentifier: cellIdentifier)
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: cellIdentifier)

        let result = results[indexPath.row]
        let song = result.song
        cell.backgroundColor = UIColor(white: 1.0, alpha: 0.78)
        cell.layer.cornerRadius = 16
        cell.layer.masksToBounds = true
        cell.textLabel?.text = song.title
        cell.textLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        cell.detailTextLabel?.text = "\(song.artistName) ・ \(result.source.rawValue)"
        cell.detailTextLabel?.textColor = UIColor(red: 0.42, green: 0.41, blue: 0.47, alpha: 1.0)
        cell.accessoryType = .disclosureIndicator
        cell.imageView?.image = UIImage(systemName: "music.note")
        cell.imageView?.tintColor = UIColor(red: 0.90, green: 0.39, blue: 0.40, alpha: 1.0)
        return cell
    }
}

extension AppleMusicSearchViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let selectedSong = results[indexPath.row].song
        Task {
            await PreviewAudioLoader.shared.preload(url: selectedSong.previewURL)
        }
        dismiss(animated: true) { [weak self] in
            self?.onSongSelected?(selectedSong)
        }
    }
}
