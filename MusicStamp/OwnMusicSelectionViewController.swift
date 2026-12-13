//
//  OwnMusicSelectionViewController.swift
//  MusicStamp
//

import FirebaseAuth
import FirebaseFirestore
import UIKit

final class OwnMusicSelectionViewController: UIViewController {

    private enum Constants {
        static let maximumSelectionCount = 3
        static let sideInset: CGFloat = 20
        static let gridSpacing: CGFloat = 12
    }

    var initiallySelectedSongIDs: [String] = []
    var onSongsSelected: (([StickerSong]) -> Void)?

    private let db = Firestore.firestore()
    private var songs: [StickerSong] = []
    private var selectedSongIDs: [String] = []

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = Constants.gridSpacing
        layout.minimumInteritemSpacing = Constants.gridSpacing

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .systemBackground
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(
            OwnMusicSelectionCell.self,
            forCellWithReuseIdentifier: OwnMusicSelectionCell.reuseIdentifier
        )
        return collectionView
    }()

    private let emptyStateLabel = UILabel()
    private let activityIndicator = UIActivityIndicatorView(style: .large)

    override func viewDidLoad() {
        super.viewDidLoad()
        selectedSongIDs = Array(initiallySelectedSongIDs.prefix(Constants.maximumSelectionCount))
        configureView()
        loadMusicCollection()
    }

    private func configureView() {
        title = "自分の曲を3曲選ぶ"
        view.backgroundColor = .systemBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel,
            target: self,
            action: #selector(didTapCancel)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "完了",
            style: .done,
            target: self,
            action: #selector(didTapDone)
        )

        emptyStateLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyStateLabel.font = .systemFont(ofSize: 16, weight: .medium)
        emptyStateLabel.textColor = .secondaryLabel
        emptyStateLabel.textAlignment = .center
        emptyStateLabel.numberOfLines = 0
        emptyStateLabel.isHidden = true

        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.hidesWhenStopped = true

        view.addSubview(collectionView)
        view.addSubview(emptyStateLabel)
        view.addSubview(activityIndicator)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 16),
            collectionView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: Constants.sideInset),
            collectionView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -Constants.sideInset),
            collectionView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),

            emptyStateLabel.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            emptyStateLabel.centerYAnchor.constraint(equalTo: safeArea.centerYAnchor),
            emptyStateLabel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 32),
            emptyStateLabel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -32),

            activityIndicator.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: safeArea.centerYAnchor)
        ])

        updateNavigationTitle()
    }

    private func loadMusicCollection() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            showEmptyState(message: "ログインすると自分のコレクションを選択できます。")
            return
        }

        activityIndicator.startAnimating()
        db.collection("users")
            .document(currentUserID)
            .collection("musicCollection")
            .getDocuments { [weak self] snapshot, error in
                guard let self else { return }

                self.activityIndicator.stopAnimating()
                if let error {
                    self.showEmptyState(message: "コレクションを読み込めませんでした。\n\(error.localizedDescription)")
                    return
                }

                self.songs = (snapshot?.documents ?? []).compactMap { document in
                    let data = document.data()
                    let title = (data["title"] as? String ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let artistName = (data["artistName"] as? String ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)

                    guard !title.isEmpty, !artistName.isEmpty else { return nil }

                    return StickerSong(
                        id: data["songID"] as? String ?? document.documentID,
                        title: title,
                        artistName: artistName,
                        artworkURL: URL(string: data["artworkURL"] as? String ?? ""),
                        previewURL: URL(string: data["previewURL"] as? String ?? "")
                    )
                }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }

                self.selectedSongIDs.removeAll { selectedSongID in
                    !self.songs.contains(where: { $0.id == selectedSongID })
                }
                self.collectionView.reloadData()
                self.emptyStateLabel.isHidden = !self.songs.isEmpty
                if self.songs.isEmpty {
                    self.emptyStateLabel.text = "自分のコレクションに曲がありません。"
                }
                self.updateNavigationTitle()
            }
    }

    private func updateNavigationTitle() {
        navigationItem.title = "自分の曲を選択 (\(selectedSongIDs.count)/\(Constants.maximumSelectionCount))"
        navigationItem.rightBarButtonItem?.isEnabled =
            selectedSongIDs.count == Constants.maximumSelectionCount
    }

    private func showEmptyState(message: String) {
        activityIndicator.stopAnimating()
        emptyStateLabel.text = message
        emptyStateLabel.isHidden = false
    }

    @objc private func didTapCancel() {
        dismiss(animated: true)
    }

    @objc private func didTapDone() {
        guard selectedSongIDs.count == Constants.maximumSelectionCount else { return }

        let selectedSongs = selectedSongIDs.compactMap { selectedSongID in
            songs.first(where: { $0.id == selectedSongID })
        }
        onSongsSelected?(selectedSongs)
        dismiss(animated: true)
    }
}

extension OwnMusicSelectionViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        songs.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: OwnMusicSelectionCell.reuseIdentifier,
            for: indexPath
        ) as? OwnMusicSelectionCell else {
            return UICollectionViewCell()
        }

        let song = songs[indexPath.item]
        cell.configure(with: song, isSelected: selectedSongIDs.contains(song.id))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let song = songs[indexPath.item]

        if let selectedIndex = selectedSongIDs.firstIndex(of: song.id) {
            selectedSongIDs.remove(at: selectedIndex)
        } else {
            guard selectedSongIDs.count < Constants.maximumSelectionCount else {
                let alert = UIAlertController(
                    title: "3曲まで選択できます",
                    message: "選択済みの曲をもう一度タップすると、選択を解除できます。",
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                present(alert, animated: true)
                return
            }
            selectedSongIDs.append(song.id)
        }

        collectionView.reloadData()
        updateNavigationTitle()
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let totalSpacing = Constants.gridSpacing * 2
        let itemWidth = floor((collectionView.bounds.width - totalSpacing) / 3)
        return CGSize(width: itemWidth, height: itemWidth * 1.58)
    }
}

private final class OwnMusicSelectionCell: UICollectionViewCell {

    static let reuseIdentifier = "OwnMusicSelectionCell"

    private let stickerView = MusicStickerView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureLayout()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureLayout()
    }

    func configure(with song: StickerSong, isSelected: Bool) {
        stickerView.configure(with: song, isPlaying: false, isSelected: isSelected)
    }

    private func configureLayout() {
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        contentView.addSubview(stickerView)
        stickerView.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            stickerView.topAnchor.constraint(equalTo: contentView.topAnchor),
            stickerView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stickerView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stickerView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }
}
