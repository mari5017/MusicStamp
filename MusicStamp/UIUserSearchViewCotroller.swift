//
//  UserSearchViewController.swift
//  MusicStamp
//

import FirebaseAuth
import FirebaseFirestore
import UIKit

struct SearchedUser: Hashable {
    let userID: String
    let userName: String
}

final class UserSearchViewController: UIViewController {

    var onUserSelected: ((SearchedUser) -> Void)?

    private let db = Firestore.firestore()
    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let emptyStateLabel = UILabel()
    private let loadingIndicator = UIActivityIndicatorView(style: .large)

    private var recommendedUsers: [SearchedUser] = []
    private var searchResults: [SearchedUser] = []
    private var isSearching = false
    private var searchWorkItem: DispatchWorkItem?

    private var displayedUsers: [SearchedUser] {
        isSearching ? searchResults : recommendedUsers
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureLayout()
        loadRecommendedUsers()
    }

    deinit {
        searchWorkItem?.cancel()
    }

    private func configureLayout() {
        view.backgroundColor = UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1.0)
        navigationItem.title = "ユーザー検索"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: self,
            action: #selector(closeTapped)
        )

        searchBar.translatesAutoresizingMaskIntoConstraints = false
        tableView.translatesAutoresizingMaskIntoConstraints = false
        emptyStateLabel.translatesAutoresizingMaskIntoConstraints = false
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false

        searchBar.placeholder = "ユーザー名で検索"
        searchBar.delegate = self
        searchBar.searchBarStyle = .minimal
        searchBar.returnKeyType = .search
        searchBar.autocapitalizationType = .none
        searchBar.autocorrectionType = .no

        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "UserSearchResultCell")
        tableView.keyboardDismissMode = .onDrag

        emptyStateLabel.text = "おすすめユーザーを読み込み中..."
        emptyStateLabel.font = .systemFont(ofSize: 16, weight: .medium)
        emptyStateLabel.textColor = UIColor(red: 0.43, green: 0.42, blue: 0.48, alpha: 1.0)
        emptyStateLabel.textAlignment = .center
        emptyStateLabel.numberOfLines = 0
        emptyStateLabel.isHidden = true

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

    @objc
    private func closeTapped() {
        dismiss(animated: true)
    }

    private func loadRecommendedUsers() {
        loadingIndicator.startAnimating()
        emptyStateLabel.isHidden = true

        let currentUserID = Auth.auth().currentUser?.uid

        db.collection("users")
            .limit(to: 30)
            .getDocuments { [weak self] snapshot, error in
                guard let self else { return }

                DispatchQueue.main.async {
                    self.loadingIndicator.stopAnimating()

                    if let error {
                        self.recommendedUsers = []
                        self.emptyStateLabel.text = "おすすめユーザーの取得に失敗しました。\n\(error.localizedDescription)"
                        self.emptyStateLabel.isHidden = false
                        self.tableView.reloadData()
                        return
                    }

                    let users = (snapshot?.documents ?? []).compactMap { document -> SearchedUser? in
                        if document.documentID == currentUserID {
                            return nil
                        }

                        let userName = document.data()["userName"] as? String ?? "名前未設定"
                        return SearchedUser(userID: document.documentID, userName: userName)
                    }

                    self.recommendedUsers = users
                    self.updateEmptyState()
                    self.tableView.reloadData()
                }
            }
    }

    private func performSearch(with query: String) {
        let userName = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchWorkItem?.cancel()

        guard !userName.isEmpty else {
            isSearching = false
            searchResults = []
            loadingIndicator.stopAnimating()
            updateEmptyState()
            tableView.reloadData()
            return
        }

        isSearching = true
        loadingIndicator.startAnimating()
        emptyStateLabel.isHidden = true

        let workItem = DispatchWorkItem { [weak self] in
            self?.fetchUsers(byUserName: userName)
        }
        searchWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: workItem)
    }

    private func fetchUsers(byUserName userName: String) {
        let currentUserID = Auth.auth().currentUser?.uid
        let end = userName + "\u{f8ff}"

        db.collection("users")
            .whereField("userName", isGreaterThanOrEqualTo: userName)
            .whereField("userName", isLessThanOrEqualTo: end)
            .limit(to: 30)
            .getDocuments { [weak self] snapshot, error in
                guard let self else { return }

                DispatchQueue.main.async {
                    self.loadingIndicator.stopAnimating()

                    if let error {
                        self.searchResults = []
                        self.emptyStateLabel.text = "検索に失敗しました。\n\(error.localizedDescription)"
                        self.emptyStateLabel.isHidden = false
                        self.tableView.reloadData()
                        return
                    }

                    let users = (snapshot?.documents ?? []).compactMap { document -> SearchedUser? in
                        if document.documentID == currentUserID {
                            return nil
                        }

                        let name = document.data()["userName"] as? String ?? "名前未設定"
                        return SearchedUser(userID: document.documentID, userName: name)
                    }

                    self.searchResults = users

                    if users.isEmpty {
                        self.emptyStateLabel.text = "ユーザーが見つかりませんでした"
                        self.emptyStateLabel.isHidden = false
                    } else {
                        self.emptyStateLabel.isHidden = true
                    }

                    self.tableView.reloadData()
                }
            }
    }

    private func updateEmptyState() {
        if isSearching {
            emptyStateLabel.isHidden = !searchResults.isEmpty
            return
        }

        if recommendedUsers.isEmpty {
            emptyStateLabel.text = "おすすめユーザーはまだいません"
            emptyStateLabel.isHidden = false
        } else {
            emptyStateLabel.isHidden = true
        }
    }
}

extension UserSearchViewController: UISearchBarDelegate {

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        performSearch(with: searchText)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        performSearch(with: searchBar.text ?? "")
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        searchBar.text = ""
        searchBar.resignFirstResponder()
        performSearch(with: "")
    }
}

extension UserSearchViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        displayedUsers.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        guard !displayedUsers.isEmpty else { return nil }
        return isSearching ? "検索結果" : "おすすめのユーザー"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "UserSearchResultCell", for: indexPath)
        let user = displayedUsers[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = user.userName
        content.secondaryText = "UserID: \(user.userID)"
        content.textProperties.font = .systemFont(ofSize: 17, weight: .semibold)
        content.secondaryTextProperties.font = .systemFont(ofSize: 13, weight: .regular)
        content.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = content
        cell.backgroundColor = .secondarySystemGroupedBackground
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let user = displayedUsers[indexPath.row]
        let profileViewController = UIProfileViewController(user: user)

        if let navigationController {
            navigationController.pushViewController(profileViewController, animated: true)
        } else {
            let modalNavigationController = UINavigationController(rootViewController: profileViewController)
            present(modalNavigationController, animated: true)
        }
    }
}
