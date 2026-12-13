//
//  ViewController.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/03/28.
//

import AVFAudio
import FirebaseAuth
import FirebaseFirestore
import MusicKit
import UIKit

final class ViewController: UIViewController {

    private let db = Firestore.firestore()

    private enum Constants {
        static let maxSongs = 5
        static let maxDeletes = 10
        static let sideInset: CGFloat = 20
        static let bottomSpacing: CGFloat = 24
        static let buttonHeight: CGFloat = 52
        static let buttonToStatusSpacing: CGFloat = 32
        static let gridSpacing: CGFloat = 12
        static let preferredPreviewStartRatio = 0.38
        static let minimumPreviewStartTime: TimeInterval = 7
        static let minimumPlaybackTailTime: TimeInterval = 8
        static let backgroundAssetName = "iPhone 17 - 4"
    }

    @IBOutlet weak var songListStackView: UIStackView?
    @IBOutlet weak var addButton: UIButton?
    @IBOutlet weak var remainingAddLabel: UILabel?
    @IBOutlet weak var remainingDeleteLabel: UILabel?
    private lazy var userSearchButton: UIButton = {
        var configuration = UIButton.Configuration.filled()
        configuration.title = "ユーザー検索"
        let button = UIButton(configuration: configuration)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(didTapUserSearchButton), for: .touchUpInside)
        return button
    }()

    @objc private func didTapUserSearchButton() {
        let searchVC = UserSearchViewController()
        let nav = UINavigationController(rootViewController: searchVC)
        self.present(nav, animated: true)
    }
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumInteritemSpacing = Constants.gridSpacing
        layout.minimumLineSpacing = Constants.gridSpacing

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.isOpaque = false
        collectionView.showsVerticalScrollIndicator = true
        collectionView.alwaysBounceVertical = true
        collectionView.contentInset = .zero
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(MusicStickerCell.self, forCellWithReuseIdentifier: MusicStickerCell.reuseIdentifier)
        return collectionView
    }()

    private let backgroundImageView = UIImageView()
    private let backgroundGradient = CAGradientLayer()
    private var songs: [StickerSong] = []
    private var musicCollectionListener: ListenerRegistration?
    private var listeningMusicCollectionUserID: String?
    private var sentExchangeRequestsListener: ListenerRegistration?
    private var listeningSentExchangeRequestsUserID: String?
    private var processedExchangeRequestIDs = Set<String>()
    private var syncingExchangeRequestIDs = Set<String>()
    private var deleteCount = 0
    private var audioPlayer: AVAudioPlayer?
    private var playbackTask: Task<Void, Never>?
    private var currentlyPlayingSongID: String?
    private var currentlyLoadingSongID: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        configureBackground()
        configureLegacyStoryboardViews()
        configureStatusLabels()
        configureAddButton()
        configureCollectionView()
        startListeningForMusicCollection()
        startListeningForAcceptedExchangeRequests()
        reloadHomeScreen()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startListeningForMusicCollection()
        startListeningForAcceptedExchangeRequests()
        reloadHomeScreen()
    }

    deinit {
        playbackTask?.cancel()
        musicCollectionListener?.remove()
        sentExchangeRequestsListener?.remove()
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if backgroundGradient.superlayer != nil {
            backgroundGradient.frame = view.bounds
        }
        collectionView.collectionViewLayout.invalidateLayout()
    }

    private func configureBackground() {
        if backgroundImageView.superview == nil {
            backgroundImageView.translatesAutoresizingMaskIntoConstraints = false
            backgroundImageView.contentMode = .scaleAspectFill
            backgroundImageView.clipsToBounds = true
            backgroundImageView.isOpaque = false

            view.addSubview(backgroundImageView)
            NSLayoutConstraint.activate([
                backgroundImageView.topAnchor.constraint(equalTo: view.topAnchor),
                backgroundImageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                backgroundImageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                backgroundImageView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
            view.sendSubviewToBack(backgroundImageView)
        }

        if let backgroundImage = UIImage(named: Constants.backgroundAssetName) {
            backgroundImageView.image = backgroundImage
            backgroundGradient.removeFromSuperlayer()
            return
        }

        backgroundImageView.image = nil
        backgroundGradient.colors = [
            UIColor(red: 0.97, green: 0.90, blue: 0.95, alpha: 1.0).cgColor,
            UIColor(red: 0.89, green: 0.77, blue: 0.92, alpha: 1.0).cgColor,
            UIColor(red: 0.76, green: 0.60, blue: 0.84, alpha: 1.0).cgColor
        ]
        backgroundGradient.startPoint = CGPoint(x: 0.0, y: 0.0)
        backgroundGradient.endPoint = CGPoint(x: 0.5, y: 1.0)

        if backgroundGradient.superlayer == nil {
            view.layer.insertSublayer(backgroundGradient, at: 0)
        }
        backgroundGradient.frame = view.bounds
    }

    private func configureLegacyStoryboardViews() {
        songListStackView?.superview?.isHidden = true
    }

    private func configureAddButton() {
        guard let addButton else { return }

        addButton.translatesAutoresizingMaskIntoConstraints = false
        if let superview = addButton.superview {
            if let remainingAddLabel {
                NSLayoutConstraint.activate([
                    addButton.leadingAnchor.constraint(equalTo: superview.safeAreaLayoutGuide.leadingAnchor, constant: 56),
                    addButton.trailingAnchor.constraint(equalTo: superview.safeAreaLayoutGuide.trailingAnchor, constant: -56),
                    addButton.bottomAnchor.constraint(equalTo: remainingAddLabel.topAnchor, constant: -Constants.buttonToStatusSpacing),
                    addButton.heightAnchor.constraint(equalToConstant: Constants.buttonHeight)
                ])
            } else {
                NSLayoutConstraint.activate([
                    addButton.leadingAnchor.constraint(equalTo: superview.safeAreaLayoutGuide.leadingAnchor, constant: 56),
                    addButton.trailingAnchor.constraint(equalTo: superview.safeAreaLayoutGuide.trailingAnchor, constant: -56),
                    addButton.bottomAnchor.constraint(equalTo: superview.safeAreaLayoutGuide.bottomAnchor, constant: -20),
                    addButton.heightAnchor.constraint(equalToConstant: Constants.buttonHeight)
                ])
            }
        }

        if var configuration = addButton.configuration {
            configuration.title = "曲を追加"
            configuration.cornerStyle = .capsule
            configuration.baseBackgroundColor = UIColor(red: 0.79, green: 0.54, blue: 0.70, alpha: 1.0)
            configuration.baseForegroundColor = .white
            addButton.configuration = configuration
        }
    }

    private func configureStatusLabels() {
        guard let remainingAddLabel, let remainingDeleteLabel else { return }

        remainingAddLabel.translatesAutoresizingMaskIntoConstraints = false
        remainingDeleteLabel.translatesAutoresizingMaskIntoConstraints = false

        remainingAddLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        remainingAddLabel.textColor = UIColor(red: 0.15, green: 0.22, blue: 0.39, alpha: 1.0)
        remainingAddLabel.textAlignment = .center

        remainingDeleteLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        remainingDeleteLabel.textColor = UIColor(red: 0.15, green: 0.22, blue: 0.39, alpha: 1.0)
        remainingDeleteLabel.textAlignment = .center

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            remainingAddLabel.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            remainingAddLabel.topAnchor.constraint(equalTo: addButton?.bottomAnchor ?? safeArea.topAnchor, constant: 10),
            remainingAddLabel.leadingAnchor.constraint(greaterThanOrEqualTo: safeArea.leadingAnchor, constant: Constants.sideInset),
            remainingAddLabel.trailingAnchor.constraint(lessThanOrEqualTo: safeArea.trailingAnchor, constant: -Constants.sideInset),

            remainingDeleteLabel.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            remainingDeleteLabel.topAnchor.constraint(equalTo: remainingAddLabel.bottomAnchor, constant: 4),
            remainingDeleteLabel.leadingAnchor.constraint(greaterThanOrEqualTo: safeArea.leadingAnchor, constant: Constants.sideInset),
            remainingDeleteLabel.trailingAnchor.constraint(lessThanOrEqualTo: safeArea.trailingAnchor, constant: -Constants.sideInset),
            remainingDeleteLabel.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor, constant: -10)
        ])
    }

    private func configureCollectionView() {
        if collectionView.superview != nil {
            return
        }

        if let addButton {
            view.insertSubview(collectionView, belowSubview: addButton)
        } else {
            view.addSubview(collectionView)
        }

        let longPressGestureRecognizer = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleStickerLongPress(_:))
        )
        collectionView.addGestureRecognizer(longPressGestureRecognizer)

        let safeArea = view.safeAreaLayoutGuide
        let bottomAnchor = addButton?.topAnchor ?? safeArea.bottomAnchor
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 24),
            collectionView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: Constants.sideInset),
            collectionView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -Constants.sideInset),
            collectionView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Constants.bottomSpacing)
        ])
    }
    private func configureUserSearchButton() {
        guard userSearchButton.superview == nil else { return }
        view.addSubview(userSearchButton)
        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            userSearchButton.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 12),
            userSearchButton.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -Constants.sideInset)
        ])
    }

    @IBAction func addButtonTapped(_ sender: UIButton) {
        guard songs.count < Constants.maxSongs else {
            showAlert(title: "上限に達しました", message: "追加できる曲は5曲までです。")
            return
        }

        Task {
            let status = await requestMusicAuthorizationIfNeeded()
            await MainActor.run {
                switch status {
                case .authorized, .denied, .restricted:
                    self.presentSearchScreen()
                case .notDetermined:
                    break
                @unknown default:
                    self.presentSearchScreen()
                }
            }
        }
    }

    private func requestMusicAuthorizationIfNeeded() async -> MusicAuthorization.Status {
        let currentStatus = MusicAuthorization.currentStatus
        if currentStatus == .notDetermined {
            return await MusicAuthorization.request()
        }
        return currentStatus
    }

    private func presentSearchScreen() {
        stopPlayback()

        let searchViewController = AppleMusicSearchViewController()
        searchViewController.onSongSelected = { [weak self] selectedSong in
            Task { @MainActor [weak self] in
                self?.appendSongIfNeeded(selectedSong)
            }
        }

        let navigationController = UINavigationController(rootViewController: searchViewController)
        navigationController.modalPresentationStyle = .pageSheet
        present(navigationController, animated: true)
    }

    private func appendSongIfNeeded(_ song: StickerSong) {
        guard songs.count < Constants.maxSongs else { return }

        if songs.contains(song) {
            showAlert(title: "すでに追加済みです", message: "同じ曲は1回だけ追加できます。")
            return
        }

        songs.append(song)
        saveSongToFirestore(song)
        Task {
            await PreviewAudioLoader.shared.preload(url: song.previewURL)
        }
        reloadHomeScreen()
    }

    @objc
    private func handleStickerLongPress(_ gestureRecognizer: UILongPressGestureRecognizer) {
        guard gestureRecognizer.state == .began else { return }

        if deleteCount >= Constants.maxDeletes {
            showAlert(title: "削除上限に達しました", message: "削除できる回数は10回までです。")
            return
        }

        let location = gestureRecognizer.location(in: collectionView)
        guard let indexPath = collectionView.indexPathForItem(at: location) else { return }
        presentDeleteConfirmation(for: indexPath)
    }

    private func presentDeleteConfirmation(for indexPath: IndexPath) {
        guard songs.indices.contains(indexPath.item) else { return }

        let alertController = UIAlertController(
            title: "このシールを削除しますか？",
            message: "削除すると元に戻せません。",
            preferredStyle: .alert
        )
        alertController.addAction(UIAlertAction(title: "キャンセル", style: .cancel))
        alertController.addAction(UIAlertAction(title: "削除", style: .destructive) { [weak self] _ in
            self?.deleteSong(at: indexPath)
        })
        present(alertController, animated: true)
    }

    private func deleteSong(at indexPath: IndexPath) {
        guard deleteCount < Constants.maxDeletes else { return }
        guard songs.indices.contains(indexPath.item) else { return }

        let deletedSong = songs[indexPath.item]
        if isSongActive(deletedSong.id) {
            stopPlayback()
        }

        songs.remove(at: indexPath.item)
        deleteSongFromFirestore(deletedSong)
        deleteCount += 1
        reloadHomeScreen()
    }

    private func saveSongToFirestore(_ song: StickerSong) {
        guard let currentUserID = Auth.auth().currentUser?.uid else { return }

        let songData: [String: Any] = [
            "songID": song.id,
            "title": song.title,
            "artistName": song.artistName,
            "artworkURL": song.artworkURL?.absoluteString ?? "",
            "previewURL": song.previewURL?.absoluteString ?? "",
            "updatedAt": FieldValue.serverTimestamp()
        ]

        db.collection("users")
            .document(currentUserID)
            .collection("musicCollection")
            .document(firestoreDocumentID(for: song.id))
            .setData(songData)
    }

    private func deleteSongFromFirestore(_ song: StickerSong) {
        guard let currentUserID = Auth.auth().currentUser?.uid else { return }

        db.collection("users")
            .document(currentUserID)
            .collection("musicCollection")
            .document(firestoreDocumentID(for: song.id))
            .delete()
    }

    private func firestoreDocumentID(for songID: String) -> String {
        songID.replacingOccurrences(of: "/", with: "_")
    }

    private func startListeningForMusicCollection() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            musicCollectionListener?.remove()
            musicCollectionListener = nil
            listeningMusicCollectionUserID = nil
            songs = []
            reloadHomeScreen()
            return
        }

        guard listeningMusicCollectionUserID != currentUserID || musicCollectionListener == nil else {
            return
        }

        musicCollectionListener?.remove()
        listeningMusicCollectionUserID = currentUserID
        musicCollectionListener = db.collection("users")
            .document(currentUserID)
            .collection("musicCollection")
            .addSnapshotListener { [weak self] snapshot, error in
                DispatchQueue.main.async {
                    guard let self,
                          self.listeningMusicCollectionUserID == currentUserID,
                          error == nil else {
                        return
                    }

                    self.songs = (snapshot?.documents ?? []).compactMap { document in
                        let data = document.data()
                        let title = (data["title"] as? String ?? "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !title.isEmpty else { return nil }

                        return StickerSong(
                            id: data["songID"] as? String ?? document.documentID,
                            title: title,
                            artistName: data["artistName"] as? String ?? "",
                            artworkURL: URL(string: data["artworkURL"] as? String ?? ""),
                            previewURL: URL(string: data["previewURL"] as? String ?? "")
                        )
                    }
                    .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                    self.reloadHomeScreen()
                }
            }
    }

    private func startListeningForAcceptedExchangeRequests() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            sentExchangeRequestsListener?.remove()
            sentExchangeRequestsListener = nil
            listeningSentExchangeRequestsUserID = nil
            processedExchangeRequestIDs = []
            syncingExchangeRequestIDs = []
            return
        }

        guard listeningSentExchangeRequestsUserID != currentUserID || sentExchangeRequestsListener == nil else {
            return
        }

        sentExchangeRequestsListener?.remove()
        listeningSentExchangeRequestsUserID = currentUserID
        processedExchangeRequestIDs = Set(
            UserDefaults.standard.stringArray(forKey: processedExchangeRequestIDsKey(for: currentUserID)) ?? []
        )
        syncingExchangeRequestIDs = []

        sentExchangeRequestsListener = db.collection("songExchangeRequests")
            .whereField("fromUserID", isEqualTo: currentUserID)
            .addSnapshotListener { [weak self] snapshot, error in
                DispatchQueue.main.async {
                    guard let self, error == nil else { return }

                    for document in snapshot?.documents ?? [] {
                        self.applyAcceptedExchangeIfNeeded(
                            document: document,
                            currentUserID: currentUserID
                        )
                    }
                }
            }
    }

    private func applyAcceptedExchangeIfNeeded(
        document: QueryDocumentSnapshot,
        currentUserID: String
    ) {
        let data = document.data()
        guard (data["status"] as? String ?? "").lowercased() == "accepted",
              !processedExchangeRequestIDs.contains(document.documentID),
              !syncingExchangeRequestIDs.contains(document.documentID),
              let requestedSongData = data["requestedSong"] as? [String: Any],
              let acceptedSongData = data["acceptedSong"] as? [String: Any],
              let requestedSong = stickerSong(from: requestedSongData),
              let acceptedSong = stickerSong(from: acceptedSongData) else {
            return
        }

        syncingExchangeRequestIDs.insert(document.documentID)

        let musicCollection = db.collection("users")
            .document(currentUserID)
            .collection("musicCollection")
        var requestedSongFirestoreData = firestoreData(for: requestedSong)
        requestedSongFirestoreData["updatedAt"] = FieldValue.serverTimestamp()

        let batch = db.batch()
        batch.setData(
            requestedSongFirestoreData,
            forDocument: musicCollection.document(firestoreDocumentID(for: requestedSong.id))
        )
        if requestedSong.id != acceptedSong.id {
            batch.deleteDocument(
                musicCollection.document(firestoreDocumentID(for: acceptedSong.id))
            )
        }

        batch.commit { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.syncingExchangeRequestIDs.remove(document.documentID)

                guard error == nil else { return }
                self.processedExchangeRequestIDs.insert(document.documentID)
                UserDefaults.standard.set(
                    Array(self.processedExchangeRequestIDs),
                    forKey: self.processedExchangeRequestIDsKey(for: currentUserID)
                )
            }
        }
    }

    private func stickerSong(from data: [String: Any]) -> StickerSong? {
        let songID = (data["songID"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (data["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let artistName = (data["artistName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !songID.isEmpty, !title.isEmpty, !artistName.isEmpty else { return nil }

        return StickerSong(
            id: songID,
            title: title,
            artistName: artistName,
            artworkURL: URL(string: data["artworkURL"] as? String ?? ""),
            previewURL: URL(string: data["previewURL"] as? String ?? "")
        )
    }

    private func firestoreData(for song: StickerSong) -> [String: Any] {
        [
            "songID": song.id,
            "title": song.title,
            "artistName": song.artistName,
            "artworkURL": song.artworkURL?.absoluteString ?? "",
            "previewURL": song.previewURL?.absoluteString ?? ""
        ]
    }

    private func processedExchangeRequestIDsKey(for userID: String) -> String {
        "processedSongExchangeRequestIDs.\(userID)"
    }

    private func reloadHomeScreen() {
        guard isViewLoaded else { return }
        updateStatusLabels()
        updateAddButtonState()
        view.layoutIfNeeded()
        collectionView.reloadData()
        collectionView.layoutIfNeeded()
    }

    private func updateStatusLabels() {
        let remainingAdds = max(0, Constants.maxSongs - songs.count)
        let remainingDeletes = max(0, Constants.maxDeletes - deleteCount)

        remainingAddLabel?.text = "追加できる残り: \(remainingAdds)回"
        remainingDeleteLabel?.text = "削除できる残り: \(remainingDeletes)回"
    }

    private func updateAddButtonState() {
        let canAddMore = songs.count < Constants.maxSongs
        addButton?.isEnabled = canAddMore
        addButton?.alpha = canAddMore ? 1.0 : 0.55
    }

    private func togglePlayback(for song: StickerSong) {
        if currentlyPlayingSongID == song.id || currentlyLoadingSongID == song.id {
            stopPlayback()
            return
        }

        guard let previewURL = song.previewURL else {
            showAlert(title: "再生できません", message: "この曲は試聴用の音源が見つかりませんでした。")
            return
        }

        stopPlayback()
        currentlyLoadingSongID = song.id

        playbackTask = Task { [weak self] in
            guard let self else { return }

            do {
                let data = try await PreviewAudioLoader.shared.data(for: previewURL)
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    self.beginAudioPlayback(with: data, for: song)
                }
            } catch {
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    self.currentlyLoadingSongID = nil
                    self.showAlert(title: "再生できません", message: "試聴音源の読み込みに失敗しました。")
                }
            }
        }
    }

    private func beginAudioPlayback(with data: Data, for song: StickerSong) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)

            let audioPlayer = try AVAudioPlayer(data: data)
            audioPlayer.delegate = self
            audioPlayer.volume = 1.0
            audioPlayer.prepareToPlay()
            audioPlayer.currentTime = preferredPreviewStartTime(for: audioPlayer.duration)
            let didStart = audioPlayer.play()

            guard didStart else {
                currentlyLoadingSongID = nil
                reloadHomeScreen()
                showAlert(title: "再生できません", message: "試聴音源の再生を開始できませんでした。")
                return
            }

            self.audioPlayer = audioPlayer
            currentlyLoadingSongID = nil
            currentlyPlayingSongID = song.id
            reloadHomeScreen()
        } catch {
            currentlyLoadingSongID = nil
            showAlert(title: "再生の準備に失敗しました", message: "音声再生の設定ができませんでした。")
        }
    }

    private func preferredPreviewStartTime(for duration: TimeInterval) -> TimeInterval {
        guard duration > Constants.minimumPlaybackTailTime else { return 0 }

        let ratioBasedStartTime = duration * Constants.preferredPreviewStartRatio
        let latestAllowedStartTime = max(0, duration - Constants.minimumPlaybackTailTime)
        return min(max(Constants.minimumPreviewStartTime, ratioBasedStartTime), latestAllowedStartTime)
    }

    private func stopPlayback() {
        playbackTask?.cancel()
        playbackTask = nil
        audioPlayer?.pause()
        audioPlayer = nil
        currentlyPlayingSongID = nil
        currentlyLoadingSongID = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        reloadHomeScreen()
    }

    private func isSongActive(_ songID: String) -> Bool {
        currentlyPlayingSongID == songID || currentlyLoadingSongID == songID
    }

    private func showAlert(title: String, message: String) {
        let alertController = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alertController.addAction(UIAlertAction(title: "OK", style: .default))
        present(alertController, animated: true)
    }
}

extension ViewController: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        songs.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: MusicStickerCell.reuseIdentifier,
                for: indexPath
            ) as? MusicStickerCell
        else {
            return UICollectionViewCell()
        }

        let song = songs[indexPath.item]
        cell.configure(with: song, isPlaying: song.id == currentlyPlayingSongID)
        return cell
    }
}

extension ViewController: UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard songs.indices.contains(indexPath.item) else { return }
        togglePlayback(for: songs[indexPath.item])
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

extension ViewController: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        stopPlayback()
    }
}

private final class MusicStickerCell: UICollectionViewCell {

    static let reuseIdentifier = "MusicStickerCell"

    private let stickerView = MusicStickerView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureLayout()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureLayout()
    }

    func configure(with song: StickerSong, isPlaying: Bool) {
        stickerView.configure(with: song, isPlaying: isPlaying)
    }

    private func configureLayout() {
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        layer.backgroundColor = UIColor.clear.cgColor
        contentView.backgroundColor = .clear
        contentView.isOpaque = false
        contentView.clipsToBounds = false
        contentView.layer.backgroundColor = UIColor.clear.cgColor
        let clearBackgroundView = UIView()
        clearBackgroundView.backgroundColor = .clear
        backgroundView = clearBackgroundView
        let clearSelectionView = UIView()
        clearSelectionView.backgroundColor = .clear
        selectedBackgroundView = clearSelectionView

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
