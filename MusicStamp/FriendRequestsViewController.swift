//
//  FriendRequestsViewController.swift
//  MusicStamp
//
//  Created by Codex on 2026/08/22.
//

import FirebaseAuth
import FirebaseFirestore
import UIKit

final class FriendRequestsViewController: UIViewController {

    private struct FriendRequestNotification: Hashable {
        let requestID: String
        let fromUserID: String
        let fromUserName: String
        let fromUserProfileText: String
        let notificationBody: String
        let createdAt: Date
    }

    private let db = Firestore.firestore()
    private var friendRequestListener: ListenerRegistration?

    private let titleLabel = UILabel()
    private let descriptionLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let emptyStateLabel = UILabel()
    private let loadingIndicator = UIActivityIndicatorView(style: .large)

    private var friendRequests: [FriendRequestNotification] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.subviews.forEach { $0.removeFromSuperview() }
        configureLayout()
        startListeningForFriendRequests()
    }

    deinit {
        friendRequestListener?.remove()
    }

    private func configureLayout() {
        view.backgroundColor = UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1.0)

        [titleLabel, descriptionLabel, tableView, emptyStateLabel, loadingIndicator].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
        }

        titleLabel.font = .systemFont(ofSize: 30, weight: .bold)
        titleLabel.textColor = UIColor(red: 0.15, green: 0.22, blue: 0.39, alpha: 1.0)
        titleLabel.text = "通知"

        descriptionLabel.font = .systemFont(ofSize: 15, weight: .medium)
        descriptionLabel.textColor = .secondaryLabel
        descriptionLabel.text = "届いた友達リクエストを確認できます。"
        descriptionLabel.numberOfLines = 0

        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "FriendRequestCell")

        emptyStateLabel.font = .systemFont(ofSize: 16, weight: .medium)
        emptyStateLabel.textColor = UIColor(red: 0.43, green: 0.42, blue: 0.48, alpha: 1.0)
        emptyStateLabel.textAlignment = .center
        emptyStateLabel.numberOfLines = 0
        emptyStateLabel.isHidden = true

        loadingIndicator.hidesWhenStopped = true

        view.addSubview(titleLabel)
        view.addSubview(descriptionLabel)
        view.addSubview(tableView)
        view.addSubview(emptyStateLabel)
        view.addSubview(loadingIndicator)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -20),

            descriptionLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            descriptionLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            descriptionLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            tableView.topAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),

            emptyStateLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyStateLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyStateLabel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 32),
            emptyStateLabel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -32),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func startListeningForFriendRequests() {
        guard let currentUserID = Auth.auth().currentUser?.uid else {
            friendRequests = []
            tableView.reloadData()
            updateBadge(count: 0)
            showEmptyState(message: "ログインすると友達リクエスト通知を確認できます。")
            return
        }

        loadingIndicator.startAnimating()
        emptyStateLabel.isHidden = true
        friendRequestListener?.remove()
        friendRequestListener = db.collection("friendRequests")
            .whereField("toUserID", isEqualTo: currentUserID)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self else { return }

                DispatchQueue.main.async {
                    self.loadingIndicator.stopAnimating()

                    if let error {
                        self.friendRequests = []
                        self.tableView.reloadData()
                        self.updateBadge(count: 0)
                        self.showEmptyState(message: "通知の取得に失敗しました。\n\(error.localizedDescription)")
                        return
                    }

                    let requests = (snapshot?.documents ?? [])
                        .compactMap { [weak self] document -> FriendRequestNotification? in
                            guard let self else { return nil }

                            let data = document.data()
                            let status = (data["status"] as? String ?? "").lowercased()
                            guard status == "pending" else { return nil }

                            let fromUserID = data["fromUserID"] as? String ?? ""
                            guard !fromUserID.isEmpty else { return nil }

                            let fromUserName = {
                                let name = (data["fromUserName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                return name.isEmpty ? "名前未設定" : name
                            }()

                            let profileText = self.profileText(from: data)
                            let notificationBody = data["notificationBody"] as? String
                                ?? "\(fromUserName) さんから友達リクエストが届いています。"
                            let createdAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? .distantPast

                            return FriendRequestNotification(
                                requestID: document.documentID,
                                fromUserID: fromUserID,
                                fromUserName: fromUserName,
                                fromUserProfileText: profileText,
                                notificationBody: notificationBody,
                                createdAt: createdAt
                            )
                        }
                        .sorted { $0.createdAt > $1.createdAt }

                    self.friendRequests = requests
                    self.tableView.reloadData()
                    self.updateBadge(count: requests.count)

                    if requests.isEmpty {
                        self.showEmptyState(message: "まだ友達リクエストは届いていません。")
                    } else {
                        self.emptyStateLabel.isHidden = true
                    }
                }
            }
    }

    private func showEmptyState(message: String) {
        emptyStateLabel.text = message
        emptyStateLabel.isHidden = false
    }

    private func updateBadge(count: Int) {
        tabBarItem.badgeValue = count > 0 ? "\(count)" : nil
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
}

extension FriendRequestsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        friendRequests.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        friendRequests.isEmpty ? nil : "友達リクエスト"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "FriendRequestCell", for: indexPath)
        let request = friendRequests[indexPath.row]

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

        let request = friendRequests[indexPath.row]
        let user = SearchedUser(userID: request.fromUserID, userName: request.fromUserName)
        let profileViewController = UIProfileViewController(
            user: user,
            mode: .incomingFriendRequest(requestID: request.requestID)
        )
        let navigationController = UINavigationController(rootViewController: profileViewController)
        present(navigationController, animated: true)
    }
}
