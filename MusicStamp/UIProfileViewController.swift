//
//  UIProfileViewController.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/08/22.
//

import FirebaseAuth
import FirebaseFirestore
import UIKit

final class UIProfileViewController: UIViewController {
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        guard segue.identifier == "ShowFriendSongDetail",
              let indexPath = sender as? IndexPath else {
            return
        }

        let item = friendMusicCollectionItems[indexPath.item]

        guard let detailVC = segue.destination as? FriendSongDetailViewController else {
            return
        }

        detailVC.friendName = item.friendName
        detailVC.ownerUserID = item.friendID
        detailVC.song = item.song
    }
    enum Mode {
        case profile
        case incomingFriendRequest(requestID: String)
        case friendRequestsInbox
    }

    private struct IncomingFriendRequest: Hashable {
        let requestID: String
        let fromUserID: String
        let fromUserName: String
        let notificationBody: String
        let createdAt: Date
    }

    private struct FriendMusicCollectionItem: Hashable {
        let friendID: String
        let friendName: String
        let song: StickerSong
    }

    private enum InboxContent {
        case friendMusic
        case friendRequests
    }

    private enum FriendRequestState: Equatable {
        case loading
        case canSend
        case sending
        case pendingSent
        case pendingReceived
        case accepted
        case currentUser
    }

    private enum IncomingRequestDecisionState: Equatable {
        case loading
        case canReview
        case processingAccept
        case processingDecline
        case accepted
        case declined
        case invalid
    }

    private let user: SearchedUser
    private let mode: Mode
    private let db = Firestore.firestore()

    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let contentStackView = UIStackView()
    private let profileCardView = UIView()
    private let nameLabel = UILabel()
    private let idLabel = UILabel()
    private let bioTitleLabel = UILabel()
    private let bioLabel = UILabel()
    private let requestStatusLabel = UILabel()
    private let buttonStackView = UIStackView()
    private let primaryActionButton = UIButton(type: .system)
    private let secondaryActionButton = UIButton(type: .system)

    @IBOutlet private weak var friendMusicBackgroundImageView: UIImageView!
    @IBOutlet private weak var friendMusicCollectionView: UICollectionView!
    @IBOutlet private weak var friendRequestsTableView: UITableView!
    @IBOutlet private weak var inboxEmptyStateLabel: UILabel!
    @IBOutlet private weak var inboxLoadingIndicator: UIActivityIndicatorView!
    @IBOutlet private weak var inboxContentButton: UIButton!

    private var friendRequestState: FriendRequestState = .loading
    private var incomingDecisionState: IncomingRequestDecisionState = .loading
    private var incomingFriendRequests: [IncomingFriendRequest] = []
    private var friendMusicCollectionItems: [FriendMusicCollectionItem] = []
    private var friendRequestsListener: ListenerRegistration?
    private var isShowingFriendRequestsInbox = false
    private var inboxContent: InboxContent = .friendMusic

    init(user: SearchedUser, mode: Mode = .profile) {
        self.user = user
        self.mode = mode
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        // Storyboard の ♡ ボタン用画面は、受信リクエスト一覧モードで生成する。
        self.user = SearchedUser(userID: "", userName: "")
        self.mode = .friendRequestsInbox
        super.init(coder: coder)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureNavigation()

        switch mode {
        case .profile:
            configureLayout()
            applyProfile(userName: user.userName, bio: "プロフィールを読み込み中...")
            loadProfile()
            apply(friendRequestState: .loading)
            loadFriendRequestState()
        case .incomingFriendRequest(_):
            configureLayout()
            applyProfile(userName: user.userName, bio: "リクエスト情報を読み込み中...")
            apply(incomingDecisionState: .loading)
            loadIncomingFriendRequestState()
        case .friendRequestsInbox:
            configureFriendRequestsInboxLayout()
            isShowingFriendRequestsInbox = true
            startListeningForIncomingFriendRequests()
            loadFriendMusicCollections()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        configureNavigation()

        if case .friendRequestsInbox = mode,
           isShowingFriendRequestsInbox {
            loadFriendMusicCollections()
        }
    }

    deinit {
        friendRequestsListener?.remove()
    }

    private func configureLayout() {
        view.backgroundColor = UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1.0)

        [
            scrollView,
            contentView,
            contentStackView,
            profileCardView,
            nameLabel,
            idLabel,
            bioTitleLabel,
            bioLabel,
            requestStatusLabel,
            buttonStackView,
            primaryActionButton,
            secondaryActionButton
        ].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }

        contentStackView.axis = .vertical
        contentStackView.spacing = 20

        profileCardView.backgroundColor = .secondarySystemBackground
        profileCardView.layer.cornerRadius = 22
        profileCardView.layer.cornerCurve = .continuous

        nameLabel.font = .systemFont(ofSize: 28, weight: .bold)
        nameLabel.textColor = UIColor(red: 0.15, green: 0.22, blue: 0.39, alpha: 1.0)
        nameLabel.numberOfLines = 0

        idLabel.font = .systemFont(ofSize: 13, weight: .medium)
        idLabel.textColor = .secondaryLabel
        idLabel.numberOfLines = 0

        bioTitleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        bioTitleLabel.textColor = UIColor(red: 0.21, green: 0.28, blue: 0.43, alpha: 1.0)
        bioTitleLabel.text = "プロフィール"

        bioLabel.font = .systemFont(ofSize: 16, weight: .regular)
        bioLabel.textColor = .label
        bioLabel.numberOfLines = 0

        requestStatusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        requestStatusLabel.textColor = .secondaryLabel
        requestStatusLabel.numberOfLines = 0
        requestStatusLabel.textAlignment = .center

        buttonStackView.axis = .horizontal
        buttonStackView.spacing = 12
        buttonStackView.distribution = .fillEqually

        configurePrimaryButton(title: "友達リクエストを送る", color: UIColor(red: 0.79, green: 0.54, blue: 0.70, alpha: 1.0))
        primaryActionButton.addTarget(self, action: #selector(primaryActionButtonTapped), for: .touchUpInside)

        var secondaryConfiguration = UIButton.Configuration.tinted()
        secondaryConfiguration.cornerStyle = .capsule
        secondaryConfiguration.title = "拒否する"
        secondaryConfiguration.baseBackgroundColor = UIColor(red: 0.94, green: 0.84, blue: 0.84, alpha: 1.0)
        secondaryConfiguration.baseForegroundColor = UIColor(red: 0.63, green: 0.18, blue: 0.24, alpha: 1.0)
        secondaryConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20)
        secondaryActionButton.configuration = secondaryConfiguration
        secondaryActionButton.addTarget(self, action: #selector(secondaryActionButtonTapped), for: .touchUpInside)

        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(contentStackView)
        contentStackView.addArrangedSubview(profileCardView)
        contentStackView.addArrangedSubview(requestStatusLabel)
        contentStackView.addArrangedSubview(buttonStackView)

        buttonStackView.addArrangedSubview(primaryActionButton)
        buttonStackView.addArrangedSubview(secondaryActionButton)

        profileCardView.addSubview(nameLabel)
        profileCardView.addSubview(idLabel)
        profileCardView.addSubview(bioTitleLabel)
        profileCardView.addSubview(bioLabel)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: safeArea.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),

            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            contentStackView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
            contentStackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            contentStackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            contentStackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24),

            nameLabel.topAnchor.constraint(equalTo: profileCardView.topAnchor, constant: 24),
            nameLabel.leadingAnchor.constraint(equalTo: profileCardView.leadingAnchor, constant: 20),
            nameLabel.trailingAnchor.constraint(equalTo: profileCardView.trailingAnchor, constant: -20),

            idLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 8),
            idLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            idLabel.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),

            bioTitleLabel.topAnchor.constraint(equalTo: idLabel.bottomAnchor, constant: 24),
            bioTitleLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            bioTitleLabel.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),

            bioLabel.topAnchor.constraint(equalTo: bioTitleLabel.bottomAnchor, constant: 12),
            bioLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            bioLabel.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),
            bioLabel.bottomAnchor.constraint(equalTo: profileCardView.bottomAnchor, constant: -24),

            primaryActionButton.heightAnchor.constraint(equalToConstant: 52),
            secondaryActionButton.heightAnchor.constraint(equalToConstant: 52)
        ])
    }

    private func configureNavigation() {
        switch mode {
        case .profile:
            navigationItem.title = "ユーザープロフィール"
        case .incomingFriendRequest(_):
            navigationItem.title = "友達リクエスト"
        case .friendRequestsInbox:
            navigationItem.title = "通知"
        }

        if let navigationController,
           navigationController.presentingViewController != nil,
           navigationController.viewControllers.first === self {
            navigationItem.leftBarButtonItem = UIBarButtonItem(
                barButtonSystemItem: .close,
                target: self,
                action: #selector(closeTapped)
            )
        } else {
            navigationItem.leftBarButtonItem = nil
        }
    }

    @objc
    private func closeTapped() {
        dismiss(animated: true)
    }

    @IBAction
    private func didTapFriendRequestsButton(_ sender: UIButton) {
        guard case .friendRequestsInbox = mode else { return }

        if !isShowingFriendRequestsInbox {
            isShowingFriendRequestsInbox = true
            configureFriendRequestsInboxLayout()
            startListeningForIncomingFriendRequests()
            loadFriendMusicCollections()
        }

        inboxContent = .friendRequests
        updateInboxContentVisibility()
        reloadFriendRequestsInbox()
    }

    @IBAction
    private func didTapSongExchangeRequestsButton(_ sender: UIButton) {
        guard case .friendRequestsInbox = mode else { return }

        let exchangeRequestsViewController = SongExchangeRequestsViewController()
        let navigationController = UINavigationController(rootViewController: exchangeRequestsViewController)
        navigationController.modalPresentationStyle = .pageSheet
        present(navigationController, animated: true)
    }

    @IBAction
    private func didTapInboxContentButton(_ sender: UIButton) {
        inboxContent = inboxContent == .friendMusic ? .friendRequests : .friendMusic
        updateInboxContentVisibility()
        reloadFriendRequestsInbox()
    }

    private func configureFriendRequestsInboxLayout() {
        friendMusicCollectionView.dataSource = self
        friendMusicCollectionView.delegate = self
        friendMusicCollectionView.register(
            FriendMusicStickerCell.self,
            forCellWithReuseIdentifier: FriendMusicStickerCell.reuseIdentifier
        )

        friendRequestsTableView.backgroundColor = .clear
        friendRequestsTableView.dataSource = self
        friendRequestsTableView.delegate = self
        friendRequestsTableView.register(UITableViewCell.self, forCellReuseIdentifier: "IncomingFriendRequestCell")

        inboxEmptyStateLabel.isHidden = true
        inboxLoadingIndicator.hidesWhenStopped = true

        updateInboxContentVisibility()
    }

    private func updateInboxContentVisibility() {
        let isShowingFriendMusic = inboxContent == .friendMusic
        friendMusicBackgroundImageView.isHidden = !isShowingFriendMusic
        friendMusicCollectionView.isHidden = !isShowingFriendMusic
        friendRequestsTableView.isHidden = isShowingFriendMusic
        inboxContentButton.isHidden = isShowingFriendMusic

        var configuration = inboxContentButton.configuration ?? UIButton.Configuration.tinted()
        switch inboxContent {
        case .friendMusic:
            configuration.title = "届いたリクエスト (\(incomingFriendRequests.count))"
            configuration.image = UIImage(systemName: "bell")
        case .friendRequests:
            configuration.title = "音楽シールに戻る"
            configuration.image = UIImage(systemName: "music.note.list")
        }
        inboxContentButton.configuration = configuration
    }

    private func startListeningForIncomingFriendRequests() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            incomingFriendRequests = []
            friendMusicCollectionItems = []
            reloadFriendRequestsInbox()
            updateFriendRequestsBadge(count: 0)
            showInboxEmptyState(message: "ログインすると友達リクエストを確認できます。")
            return
        }

        inboxLoadingIndicator.startAnimating()
        inboxEmptyStateLabel.isHidden = true
        friendRequestsListener?.remove()
        friendRequestsListener = db.collection("friendRequests")
            .whereField("toUserID", isEqualTo: currentUserID)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self else { return }

                DispatchQueue.main.async {
                    self.inboxLoadingIndicator.stopAnimating()

                    if let error {
                        self.incomingFriendRequests = []
                        self.reloadFriendRequestsInbox()
                        self.updateFriendRequestsBadge(count: 0)
                        if self.friendMusicCollectionItems.isEmpty {
                            self.showInboxEmptyState(message: "リクエストの取得に失敗しました。\n\(error.localizedDescription)")
                        }
                        return
                    }

                    let requests = (snapshot?.documents ?? [])
                        .compactMap { document -> IncomingFriendRequest? in
                            let data = document.data()
                            let status = (data["status"] as? String ?? "").lowercased()
                            guard status == "pending" else { return nil }

                            let fromUserID = data["fromUserID"] as? String ?? ""
                            guard !fromUserID.isEmpty else { return nil }

                            let name = (data["fromUserName"] as? String ?? "")
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            let fromUserName = name.isEmpty ? "名前未設定" : name
                            let notificationBody = data["notificationBody"] as? String
                                ?? "\(fromUserName) さんから友達リクエストが届いています。"
                            let createdAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? .distantPast

                            return IncomingFriendRequest(
                                requestID: document.documentID,
                                fromUserID: fromUserID,
                                fromUserName: fromUserName,
                                notificationBody: notificationBody,
                                createdAt: createdAt
                            )
                        }
                        .sorted { $0.createdAt > $1.createdAt }

                    self.incomingFriendRequests = requests
                    self.reloadFriendRequestsInbox()
                    self.updateFriendRequestsBadge(count: requests.count)
                }
            }
    }

    private func loadFriendMusicCollections() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            friendMusicCollectionItems = []
            reloadFriendRequestsInbox()
            return
        }

        let friendRequestGroup = DispatchGroup()
        var friendNamesByID: [String: String] = [:]
        let friendQueries = [
            db.collection("friendRequests").whereField("fromUserID", isEqualTo: currentUserID),
            db.collection("friendRequests").whereField("toUserID", isEqualTo: currentUserID)
        ]

        for query in friendQueries {
            friendRequestGroup.enter()
            query.getDocuments { snapshot, _ in
                DispatchQueue.main.async {
                    defer { friendRequestGroup.leave() }

                    for document in snapshot?.documents ?? [] {
                        let data = document.data()
                        guard (data["status"] as? String ?? "").lowercased() == "accepted" else {
                            continue
                        }

                        let fromUserID = data["fromUserID"] as? String ?? ""
                        let toUserID = data["toUserID"] as? String ?? ""
                        let isCurrentUserSender = fromUserID == currentUserID
                        let friendID = isCurrentUserSender ? toUserID : fromUserID
                        let friendNameKey = isCurrentUserSender ? "toUserName" : "fromUserName"
                        let name = (data[friendNameKey] as? String ?? "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)

                        guard !friendID.isEmpty, friendID != currentUserID else { continue }
                        friendNamesByID[friendID] = name.isEmpty ? "名前未設定" : name
                    }
                }
            }
        }

        friendRequestGroup.notify(queue: .main) { [weak self] in
            self?.loadMusicCollectionItems(for: friendNamesByID)
        }
    }

    private func loadMusicCollectionItems(for friendNamesByID: [String: String]) {
        guard !friendNamesByID.isEmpty else {
            friendMusicCollectionItems = []
            reloadFriendRequestsInbox()
            return
        }

        let musicCollectionGroup = DispatchGroup()
        var collectionItems: [FriendMusicCollectionItem] = []

        for (friendID, friendName) in friendNamesByID {
            musicCollectionGroup.enter()
            db.collection("users")
                .document(friendID)
                .collection("musicCollection")
                .getDocuments { snapshot, _ in
                    DispatchQueue.main.async {
                        defer { musicCollectionGroup.leave() }

                        let songs = (snapshot?.documents ?? []).compactMap { document -> FriendMusicCollectionItem? in
                            let data = document.data()
                            let title = (data["title"] as? String ?? "")
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            let artistName = (data["artistName"] as? String ?? "")
                                .trimmingCharacters(in: .whitespacesAndNewlines)

                            guard !title.isEmpty else { return nil }
                            let songID = (data["songID"] as? String ?? document.documentID)
                            let artworkURL = URL(string: data["artworkURL"] as? String ?? "")
                            let previewURL = URL(string: data["previewURL"] as? String ?? "")
                            return FriendMusicCollectionItem(
                                friendID: friendID,
                                friendName: friendName,
                                song: StickerSong(
                                    id: songID,
                                    title: title,
                                    artistName: artistName,
                                    artworkURL: artworkURL,
                                    previewURL: previewURL
                                )
                            )
                        }

                        collectionItems.append(contentsOf: songs)
                    }
                }
        }

        musicCollectionGroup.notify(queue: .main) { [weak self] in
            guard let self, self.isShowingFriendRequestsInbox else { return }

            self.friendMusicCollectionItems = collectionItems.sorted {
                if $0.friendName == $1.friendName {
                    return $0.song.title.localizedStandardCompare($1.song.title) == .orderedAscending
                }
                return $0.friendName.localizedStandardCompare($1.friendName) == .orderedAscending
            }
            self.reloadFriendRequestsInbox()
        }
    }

    private func reloadFriendRequestsInbox() {
        friendMusicCollectionView.reloadData()
        friendRequestsTableView.reloadData()
        updateInboxContentVisibility()

        switch inboxContent {
        case .friendMusic where friendMusicCollectionItems.isEmpty:
            showInboxEmptyState(message: "友達が追加した音楽シールはまだありません。")
        case .friendRequests where incomingFriendRequests.isEmpty:
            showInboxEmptyState(message: "まだ友達リクエストは届いていません。")
        default:
            inboxEmptyStateLabel.isHidden = true
        }
    }

    private func showInboxEmptyState(message: String) {
        inboxEmptyStateLabel.text = message
        inboxEmptyStateLabel.isHidden = false
    }

    private func updateFriendRequestsBadge(count: Int) {
        tabBarItem.badgeValue = count > 0 ? "\(count)" : nil
    }

    private func loadProfile() {
        db.collection("users")
            .document(user.userID)
            .getDocument { [weak self] snapshot, _ in
                guard let self else { return }

                let data = snapshot?.data() ?? [:]
                let userName = data["userName"] as? String ?? self.user.userName
                let bio = self.profileText(from: data)

                DispatchQueue.main.async {
                    self.applyProfile(userName: userName, bio: bio)
                }
            }
    }

    private func applyProfile(userName: String, bio: String) {
        nameLabel.text = userName
        idLabel.text = "User ID: \(user.userID)"
        bioLabel.text = bio
    }

    private func loadFriendRequestState() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            apply(friendRequestState: .currentUser)
            return
        }

        if currentUserID == user.userID {
            apply(friendRequestState: .currentUser)
            return
        }

        apply(friendRequestState: .loading)

        let outgoingRequestID = "\(currentUserID)_\(user.userID)"
        let incomingRequestID = "\(user.userID)_\(currentUserID)"

        db.collection("friendRequests")
            .document(outgoingRequestID)
            .getDocument { [weak self] snapshot, error in
                guard let self else { return }

                if let state = self.resolveOutgoingState(from: snapshot, error: error) {
                    DispatchQueue.main.async {
                        self.apply(friendRequestState: state)
                    }
                    return
                }

                self.db.collection("friendRequests")
                    .document(incomingRequestID)
                    .getDocument { [weak self] incomingSnapshot, incomingError in
                        guard let self else { return }

                        let state = self.resolveIncomingState(from: incomingSnapshot, error: incomingError)
                        DispatchQueue.main.async {
                            self.apply(friendRequestState: state)
                        }
                    }
            }
    }

    private func loadIncomingFriendRequestState() {
        guard case let .incomingFriendRequest(requestID) = mode,
              let currentUserID = Auth.auth().currentUser?.uid else {
            apply(incomingDecisionState: .invalid)
            return
        }

        apply(incomingDecisionState: .loading)

        db.collection("friendRequests")
            .document(requestID)
            .getDocument { [weak self] snapshot, error in
                guard let self else { return }

                guard error == nil,
                      let data = snapshot?.data(),
                      let toUserID = data["toUserID"] as? String,
                      toUserID == currentUserID else {
                    DispatchQueue.main.async {
                        self.apply(incomingDecisionState: .invalid)
                    }
                    return
                }

                let status = (data["status"] as? String ?? "").lowercased()
                let sharedUserName = data["fromUserName"] as? String ?? self.user.userName
                let sharedProfileText = self.profileText(from: data)
                let nextState: IncomingRequestDecisionState

                switch status {
                case "pending":
                    nextState = .canReview
                case "accepted":
                    nextState = .accepted
                case "declined":
                    nextState = .declined
                default:
                    nextState = .invalid
                }

                DispatchQueue.main.async {
                    self.applyProfile(userName: sharedUserName, bio: sharedProfileText)
                    self.apply(incomingDecisionState: nextState)
                }

                let hasSharedProfileText = !(data["fromUserProfileText"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty
                if !hasSharedProfileText {
                    self.loadProfile()
                }
            }
    }

    private func resolveOutgoingState(from snapshot: DocumentSnapshot?, error: Error?) -> FriendRequestState? {
        guard error == nil, let data = snapshot?.data() else {
            return nil
        }

        switch (data["status"] as? String ?? "").lowercased() {
        case "pending":
            return .pendingSent
        case "accepted":
            return .accepted
        default:
            return nil
        }
    }

    private func resolveIncomingState(from snapshot: DocumentSnapshot?, error: Error?) -> FriendRequestState {
        guard error == nil, let data = snapshot?.data() else {
            return .canSend
        }

        switch (data["status"] as? String ?? "").lowercased() {
        case "pending":
            return .pendingReceived
        case "accepted":
            return .accepted
        default:
            return .canSend
        }
    }

    private func apply(friendRequestState: FriendRequestState) {
        self.friendRequestState = friendRequestState
        secondaryActionButton.isHidden = true
        secondaryActionButton.isEnabled = false

        switch friendRequestState {
        case .loading:
            configurePrimaryButton(title: "状態を確認中...", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "友達リクエストの状態を確認しています。"
        case .canSend:
            configurePrimaryButton(title: "友達リクエストを送る", color: UIColor(red: 0.79, green: 0.54, blue: 0.70, alpha: 1.0))
            primaryActionButton.isEnabled = true
            requestStatusLabel.text = "プロフィールを確認してから友達リクエストを送れます。"
        case .sending:
            configurePrimaryButton(title: "送信中...", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "友達リクエストを送っています。"
        case .pendingSent:
            configurePrimaryButton(title: "リクエスト送信済み", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "相手の承認待ちです。"
        case .pendingReceived:
            configurePrimaryButton(title: "通知タブで確認できます", color: .systemOrange)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "このユーザーからあなたに友達リクエストが届いています。通知タブから承認または拒否できます。"
        case .accepted:
            configurePrimaryButton(title: "すでに友達です", color: .systemGreen)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "このユーザーとはすでに友達です。"
        case .currentUser:
            configurePrimaryButton(title: "あなたのプロフィールです", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "自分自身には友達リクエストを送れません。"
        }
    }

    private func apply(incomingDecisionState: IncomingRequestDecisionState) {
        self.incomingDecisionState = incomingDecisionState

        switch incomingDecisionState {
        case .loading:
            secondaryActionButton.isHidden = true
            secondaryActionButton.isEnabled = false
            configurePrimaryButton(title: "状態を確認中...", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "友達リクエストの内容を確認しています。"
        case .canReview:
            secondaryActionButton.isHidden = false
            secondaryActionButton.isEnabled = true
            configurePrimaryButton(title: "承認する", color: .systemGreen)
            primaryActionButton.isEnabled = true
            requestStatusLabel.text = "このユーザーから友達リクエストが届いています。プロフィールを見て承認するか判断してください。"
        case .processingAccept:
            secondaryActionButton.isHidden = true
            secondaryActionButton.isEnabled = false
            configurePrimaryButton(title: "承認中...", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "友達リクエストを承認しています。"
        case .processingDecline:
            secondaryActionButton.isHidden = true
            secondaryActionButton.isEnabled = false
            configurePrimaryButton(title: "拒否中...", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "友達リクエストを拒否しています。"
        case .accepted:
            secondaryActionButton.isHidden = true
            secondaryActionButton.isEnabled = false
            configurePrimaryButton(title: "承認済み", color: .systemGreen)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "この友達リクエストを承認しました。"
        case .declined:
            secondaryActionButton.isHidden = true
            secondaryActionButton.isEnabled = false
            configurePrimaryButton(title: "拒否しました", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "この友達リクエストを拒否しました。"
        case .invalid:
            secondaryActionButton.isHidden = true
            secondaryActionButton.isEnabled = false
            configurePrimaryButton(title: "確認できません", color: .systemGray)
            primaryActionButton.isEnabled = false
            requestStatusLabel.text = "この友達リクエストは確認できません。"
        }
    }

    private func configurePrimaryButton(title: String, color: UIColor) {
        var configuration = primaryActionButton.configuration ?? UIButton.Configuration.filled()
        configuration.cornerStyle = .capsule
        configuration.title = title
        configuration.baseBackgroundColor = color
        configuration.baseForegroundColor = .white
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20)
        primaryActionButton.configuration = configuration
    }

    @objc
    private func primaryActionButtonTapped() {
        switch mode {
        case .profile:
            guard friendRequestState == .canSend else { return }
            sendFriendRequest()
        case .incomingFriendRequest(_):
            guard incomingDecisionState == .canReview else { return }
            acceptIncomingFriendRequest()
        case .friendRequestsInbox:
            return
        }
    }

    @objc
    private func secondaryActionButtonTapped() {
        guard case .incomingFriendRequest(_) = mode,
              incomingDecisionState == .canReview else {
            return
        }

        declineIncomingFriendRequest()
    }

    private func sendFriendRequest() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            return
        }

        apply(friendRequestState: .sending)

        fetchCurrentUserSummary(currentUserID: currentUserID) { [weak self] currentUserName, currentUserProfileText in
            guard let self else { return }

            let senderName = currentUserName.isEmpty ? "名前未設定" : currentUserName
            let requestID = "\(currentUserID)_\(self.user.userID)"
            let requestData: [String: Any] = [
                "fromUserID": currentUserID,
                "fromUserName": senderName,
                "fromUserProfileText": currentUserProfileText,
                "toUserID": self.user.userID,
                "toUserName": self.user.userName,
                "notificationTitle": "友達リクエスト",
                "notificationBody": "\(senderName) さんから友達リクエストが届いています。",
                "status": "pending",
                "createdAt": FieldValue.serverTimestamp(),
                "updatedAt": FieldValue.serverTimestamp()
            ]

            self.db.collection("friendRequests")
                .document(requestID)
                .setData(requestData) { [weak self] error in
                    guard let self else { return }

                    DispatchQueue.main.async {
                        if let error {
                            self.apply(friendRequestState: .canSend)
                            self.showAlert(
                                title: "送信できませんでした",
                                message: "友達リクエストの送信に失敗しました。\n\(error.localizedDescription)"
                            )
                            return
                        }

                        self.apply(friendRequestState: .pendingSent)
                        self.showAlert(
                            title: "送信しました",
                            message: "\(self.user.userName) さんに友達リクエストを送りました。"
                        )
                    }
                }
        }
    }

    private func acceptIncomingFriendRequest() {
        guard case let .incomingFriendRequest(requestID) = mode else { return }
        updateIncomingFriendRequestStatus(
            requestID: requestID,
            status: "accepted",
            processingState: .processingAccept,
            completionState: .accepted,
            successTitle: "承認しました",
            successMessage: "\(user.userName) さんを友達として承認しました。"
        )
    }

    private func declineIncomingFriendRequest() {
        guard case let .incomingFriendRequest(requestID) = mode else { return }
        updateIncomingFriendRequestStatus(
            requestID: requestID,
            status: "declined",
            processingState: .processingDecline,
            completionState: .declined,
            successTitle: "拒否しました",
            successMessage: "\(user.userName) さんの友達リクエストを拒否しました。"
        )
    }

    private func updateIncomingFriendRequestStatus(
        requestID: String,
        status: String,
        processingState: IncomingRequestDecisionState,
        completionState: IncomingRequestDecisionState,
        successTitle: String,
        successMessage: String
    ) {
        apply(incomingDecisionState: processingState)

        db.collection("friendRequests")
            .document(requestID)
            .setData([
                "status": status,
                "updatedAt": FieldValue.serverTimestamp(),
                "respondedAt": FieldValue.serverTimestamp()
            ], merge: true) { [weak self] error in
                guard let self else { return }

                DispatchQueue.main.async {
                    if let error {
                        self.apply(incomingDecisionState: .canReview)
                        self.showAlert(
                            title: "更新できませんでした",
                            message: "友達リクエストの更新に失敗しました。\n\(error.localizedDescription)"
                        )
                        return
                    }

                    self.apply(incomingDecisionState: completionState)
                    self.showAlert(title: successTitle, message: successMessage)
                }
            }
    }

    private func fetchCurrentUserSummary(
        currentUserID: String,
        completion: @escaping (String, String) -> Void
    ) {
        db.collection("users")
            .document(currentUserID)
            .getDocument { [weak self] snapshot, _ in
                guard let self else {
                    completion("", "")
                    return
                }

                let data = snapshot?.data() ?? [:]
                let userName = data["userName"] as? String ?? ""
                let profileText = self.profileText(from: data)
                completion(userName, profileText)
            }
    }

    private func profileText(from data: [String: Any]) -> String {
        let candidates = [
            data["fromUserProfileText"] as? String,
            data["profileText"] as? String,
            data["bio"] as? String,
            data["introduction"] as? String,
            data["selfIntroduction"] as? String
        ]

        if let text = candidates.compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) }).first,
           !text.isEmpty {
            return text
        }

        return "まだプロフィールは設定されていません。"
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

extension UIProfileViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        incomingFriendRequests.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        incomingFriendRequests.isEmpty ? nil : "届いたリクエスト"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: "IncomingFriendRequestCell",
            for: indexPath
        )
        let request = incomingFriendRequests[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = request.fromUserName
        content.secondaryText = request.notificationBody
        content.textProperties.font = .systemFont(ofSize: 17, weight: .semibold)
        content.secondaryTextProperties.font = .systemFont(ofSize: 13, weight: .regular)
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.numberOfLines = 2
        cell.contentConfiguration = content
        cell.backgroundColor = .secondarySystemGroupedBackground
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        let request = incomingFriendRequests[indexPath.row]
        let sender = SearchedUser(userID: request.fromUserID, userName: request.fromUserName)
        let profileViewController = UIProfileViewController(
            user: sender,
            mode: .incomingFriendRequest(requestID: request.requestID)
        )
        let navigationController = UINavigationController(rootViewController: profileViewController)
        present(navigationController, animated: true)
    }
}

extension UIProfileViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        friendMusicCollectionItems.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: FriendMusicStickerCell.reuseIdentifier,
            for: indexPath
        ) as? FriendMusicStickerCell else {
            return UICollectionViewCell()
        }

        let item = friendMusicCollectionItems[indexPath.item]
        cell.configure(friendName: item.friendName, song: item.song)
        return cell
    }
    func collectionView(
        _ collectionView: UICollectionView,
        didSelectItemAt indexPath: IndexPath
    ) {
        performSegue(
            withIdentifier: "ShowFriendSongDetail",
            sender: indexPath
        )
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let horizontalPadding = collectionView.contentInset.left + collectionView.contentInset.right
        let totalSpacing: CGFloat = 24
        let itemWidth = floor((collectionView.bounds.width - horizontalPadding - totalSpacing) / 3)
        return CGSize(width: itemWidth, height: itemWidth * 1.78)
    }
}

private final class FriendMusicStickerCell: UICollectionViewCell {

    static let reuseIdentifier = "FriendMusicStickerCell"

    private let ownerLabel = UILabel()
    private let stickerView = MusicStickerView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureLayout()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureLayout()
    }

    func configure(friendName: String, song: StickerSong) {
        ownerLabel.text = friendName
        stickerView.configure(with: song, isPlaying: false)
    }

    private func configureLayout() {
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        contentView.clipsToBounds = false

        ownerLabel.translatesAutoresizingMaskIntoConstraints = false
        ownerLabel.font = .systemFont(ofSize: 11, weight: .bold)
        ownerLabel.textColor = UIColor(red: 0.18, green: 0.19, blue: 0.29, alpha: 1.0)
        ownerLabel.textAlignment = .center
        ownerLabel.lineBreakMode = .byTruncatingTail

        contentView.addSubview(ownerLabel)
        contentView.addSubview(stickerView)

        NSLayoutConstraint.activate([
            ownerLabel.topAnchor.constraint(equalTo: contentView.topAnchor),
            ownerLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            ownerLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            ownerLabel.heightAnchor.constraint(equalToConstant: 16),

            stickerView.topAnchor.constraint(equalTo: ownerLabel.bottomAnchor, constant: 2),
            stickerView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stickerView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stickerView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }
}
