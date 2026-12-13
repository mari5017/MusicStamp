//
//  SongExchangeRequestsViewController.swift
//  MusicStamp
//

import FirebaseAuth
import FirebaseFirestore
import UIKit

private struct IncomingSongExchangeRequest: Hashable {
    let requestID: String
    let fromUserName: String
    let requestedSong: StickerSong
    let offeredSongs: [StickerSong]
    let createdAt: Date
}

final class SongExchangeRequestsViewController: UIViewController {

    private let db = Firestore.firestore()
    private var listener: ListenerRegistration?
    private var incomingRequests: [IncomingSongExchangeRequest] = []

    private let descriptionLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let emptyStateLabel = UILabel()
    private let loadingIndicator = UIActivityIndicatorView(style: .large)

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()
        startListeningForExchangeRequests()
    }

    deinit {
        listener?.remove()
    }

    private func configureView() {
        title = "曲の交換申請"
        view.backgroundColor = .systemBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: self,
            action: #selector(didTapClose)
        )

        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
        descriptionLabel.font = .systemFont(ofSize: 15, weight: .medium)
        descriptionLabel.textColor = .secondaryLabel
        descriptionLabel.numberOfLines = 0
        descriptionLabel.text = "申請を開き、相手が提案した3曲から1曲を選んで承認できます。"

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "SongExchangeRequestCell")

        emptyStateLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyStateLabel.font = .systemFont(ofSize: 16, weight: .medium)
        emptyStateLabel.textColor = .secondaryLabel
        emptyStateLabel.textAlignment = .center
        emptyStateLabel.numberOfLines = 0
        emptyStateLabel.isHidden = true

        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false
        loadingIndicator.hidesWhenStopped = true

        view.addSubview(descriptionLabel)
        view.addSubview(tableView)
        view.addSubview(emptyStateLabel)
        view.addSubview(loadingIndicator)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            descriptionLabel.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 16),
            descriptionLabel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 20),
            descriptionLabel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -20),

            tableView.topAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),

            emptyStateLabel.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            emptyStateLabel.centerYAnchor.constraint(equalTo: safeArea.centerYAnchor),
            emptyStateLabel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 32),
            emptyStateLabel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -32),

            loadingIndicator.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: safeArea.centerYAnchor)
        ])
    }

    private func startListeningForExchangeRequests() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            showEmptyState(message: "ログインすると曲の交換申請を確認できます。")
            return
        }

        loadingIndicator.startAnimating()
        emptyStateLabel.isHidden = true
        listener?.remove()
        listener = db.collection("songExchangeRequests")
            .whereField("toUserID", isEqualTo: currentUserID)
            .addSnapshotListener { [weak self] snapshot, error in
                DispatchQueue.main.async {
                    guard let self else { return }

                    self.loadingIndicator.stopAnimating()
                    if let error {
                        self.incomingRequests = []
                        self.tableView.reloadData()
                        self.showEmptyState(message: "交換申請を読み込めませんでした。\n\(error.localizedDescription)")
                        return
                    }

                    self.incomingRequests = (snapshot?.documents ?? [])
                        .compactMap { self.exchangeRequest(from: $0) }
                        .sorted { $0.createdAt > $1.createdAt }
                    self.tableView.reloadData()

                    if self.incomingRequests.isEmpty {
                        self.showEmptyState(message: "届いている曲の交換申請はありません。")
                    } else {
                        self.emptyStateLabel.isHidden = true
                    }
                }
            }
    }

    private func exchangeRequest(from document: QueryDocumentSnapshot) -> IncomingSongExchangeRequest? {
        let data = document.data()
        guard (data["status"] as? String ?? "").lowercased() == "pending",
              let requestedSongData = data["requestedSong"] as? [String: Any],
              let requestedSong = stickerSong(from: requestedSongData) else {
            return nil
        }

        let offeredSongs = (data["offeredSongs"] as? [[String: Any]] ?? [])
            .compactMap(stickerSong(from:))
        guard offeredSongs.count == 3 else { return nil }

        let senderName = (data["fromUserName"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return IncomingSongExchangeRequest(
            requestID: document.documentID,
            fromUserName: senderName.isEmpty ? "名前未設定" : senderName,
            requestedSong: requestedSong,
            offeredSongs: offeredSongs,
            createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? .distantPast
        )
    }

    private func stickerSong(from data: [String: Any]) -> StickerSong? {
        let title = (data["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let artistName = (data["artistName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let songID = (data["songID"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !artistName.isEmpty, !songID.isEmpty else { return nil }

        return StickerSong(
            id: songID,
            title: title,
            artistName: artistName,
            artworkURL: URL(string: data["artworkURL"] as? String ?? ""),
            previewURL: URL(string: data["previewURL"] as? String ?? "")
        )
    }

    private func showEmptyState(message: String) {
        loadingIndicator.stopAnimating()
        emptyStateLabel.text = message
        emptyStateLabel.isHidden = false
    }

    @objc private func didTapClose() {
        dismiss(animated: true)
    }

}

extension SongExchangeRequestsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        incomingRequests.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        incomingRequests.isEmpty ? nil : "届いた交換申請"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "SongExchangeRequestCell", for: indexPath)
        let request = incomingRequests[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = "\(request.fromUserName) さんからの交換申請"
        content.secondaryText = "あなたの「\(request.requestedSong.title)」\n提案された3曲から1曲を選んでください"
        content.textProperties.font = .systemFont(ofSize: 17, weight: .semibold)
        content.secondaryTextProperties.font = .systemFont(ofSize: 13, weight: .regular)
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.numberOfLines = 2
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let detailViewController = SongExchangeRequestDetailViewController(
            request: incomingRequests[indexPath.row]
        )
        navigationController?.pushViewController(detailViewController, animated: true)
    }
}

private final class SongExchangeRequestDetailViewController: UIViewController {

    private enum Constants {
        static let sideInset: CGFloat = 20
        static let gridSpacing: CGFloat = 12
    }

    private let request: IncomingSongExchangeRequest
    private let db = Firestore.firestore()
    private var selectedSongID: String?

    private let descriptionLabel = UILabel()
    private let collectionView: UICollectionView
    private let approveButton = UIButton(type: .system)

    init(request: IncomingSongExchangeRequest) {
        self.request = request

        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = Constants.gridSpacing
        layout.minimumInteritemSpacing = Constants.gridSpacing
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()
    }

    private func configureView() {
        title = "受け取る曲を選ぶ"
        view.backgroundColor = .systemBackground

        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
        descriptionLabel.font = .systemFont(ofSize: 16, weight: .medium)
        descriptionLabel.textColor = .secondaryLabel
        descriptionLabel.numberOfLines = 0
        descriptionLabel.text = "\(request.fromUserName) さんが、あなたの「\(request.requestedSong.title)」との交換を希望しています。受け取りたいシールを1枚選んでください。"

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.isScrollEnabled = false
        collectionView.register(
            SongExchangeOfferStickerCell.self,
            forCellWithReuseIdentifier: SongExchangeOfferStickerCell.reuseIdentifier
        )

        approveButton.translatesAutoresizingMaskIntoConstraints = false
        var configuration = UIButton.Configuration.filled()
        configuration.title = "1曲選ぶと承認できます"
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = .systemPink
        configuration.baseForegroundColor = .white
        approveButton.configuration = configuration
        approveButton.isEnabled = false
        approveButton.alpha = 0.55
        approveButton.addTarget(self, action: #selector(didTapApprove), for: .touchUpInside)

        view.addSubview(descriptionLabel)
        view.addSubview(collectionView)
        view.addSubview(approveButton)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            descriptionLabel.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 20),
            descriptionLabel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: Constants.sideInset),
            descriptionLabel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -Constants.sideInset),

            collectionView.topAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 24),
            collectionView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: Constants.sideInset),
            collectionView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -Constants.sideInset),
            collectionView.heightAnchor.constraint(equalToConstant: 190),

            approveButton.topAnchor.constraint(equalTo: collectionView.bottomAnchor, constant: 28),
            approveButton.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 40),
            approveButton.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -40),
            approveButton.heightAnchor.constraint(equalToConstant: 52)
        ])
    }

    private func updateApproveButton() {
        let selectedSong = request.offeredSongs.first(where: { $0.id == selectedSongID })
        var configuration = approveButton.configuration ?? .filled()
        configuration.title = selectedSong.map { "「\($0.title)」で承認する" } ?? "1曲選ぶと承認できます"
        approveButton.configuration = configuration
        approveButton.isEnabled = selectedSong != nil
        approveButton.alpha = selectedSong == nil ? 0.55 : 1.0
    }

    @objc private func didTapApprove() {
        guard let selectedSong = request.offeredSongs.first(where: { $0.id == selectedSongID }) else {
            return
        }

        let alert = UIAlertController(
            title: "この曲で承認しますか？",
            message: "「\(selectedSong.title)」を選んで交換申請を承認します。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "キャンセル", style: .cancel))
        alert.addAction(UIAlertAction(title: "承認する", style: .default) { [weak self] _ in
            self?.accept(selectedSong: selectedSong)
        })
        present(alert, animated: true)
    }

    private func accept(selectedSong: StickerSong) {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            showResultAlert(title: "承認できません", message: "ログイン情報を確認してください。")
            return
        }

        approveButton.isEnabled = false
        let musicCollection = db.collection("users")
            .document(currentUserID)
            .collection("musicCollection")
        var acceptedSongData: [String: Any] = songData(for: selectedSong)
        acceptedSongData["updatedAt"] = FieldValue.serverTimestamp()

        let batch = db.batch()
        batch.setData(
            acceptedSongData,
            forDocument: musicCollection.document(firestoreDocumentID(for: selectedSong.id))
        )
        if selectedSong.id != request.requestedSong.id {
            batch.deleteDocument(
                musicCollection.document(firestoreDocumentID(for: request.requestedSong.id))
            )
        }
        batch.updateData([
                "status": "accepted",
                "acceptedByUserID": currentUserID,
                "acceptedSong": songData(for: selectedSong),
                "respondedAt": FieldValue.serverTimestamp(),
                "updatedAt": FieldValue.serverTimestamp()
            ], forDocument: db.collection("songExchangeRequests").document(request.requestID))
        batch.commit { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }

                if let error {
                    self.updateApproveButton()
                    self.showResultAlert(
                        title: "承認できませんでした",
                        message: "交換申請の更新に失敗しました。\n\(error.localizedDescription)"
                    )
                    return
                }

                let alert = UIAlertController(
                    title: "交換申請を承認しました",
                    message: "「\(selectedSong.title)」を自分のコレクションへ追加しました。",
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
                    self.navigationController?.popViewController(animated: true)
                })
                self.present(alert, animated: true)
            }
        }
    }

    private func firestoreDocumentID(for songID: String) -> String {
        songID.replacingOccurrences(of: "/", with: "_")
    }

    private func songData(for song: StickerSong) -> [String: String] {
        [
            "songID": song.id,
            "title": song.title,
            "artistName": song.artistName,
            "artworkURL": song.artworkURL?.absoluteString ?? "",
            "previewURL": song.previewURL?.absoluteString ?? ""
        ]
    }

    private func showResultAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

extension SongExchangeRequestDetailViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        request.offeredSongs.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: SongExchangeOfferStickerCell.reuseIdentifier,
            for: indexPath
        ) as? SongExchangeOfferStickerCell else {
            return UICollectionViewCell()
        }

        let song = request.offeredSongs[indexPath.item]
        cell.configure(with: song, isSelected: song.id == selectedSongID)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        selectedSongID = request.offeredSongs[indexPath.item].id
        collectionView.reloadData()
        updateApproveButton()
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

private final class SongExchangeOfferStickerCell: UICollectionViewCell {

    static let reuseIdentifier = "SongExchangeOfferStickerCell"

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
        contentView.clipsToBounds = false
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
