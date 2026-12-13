//
//  FriendSongDetailViewController.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/11/01.
//

import FirebaseAuth
import FirebaseFirestore
import UIKit

final class FriendSongDetailViewController: UIViewController {

    @IBOutlet private weak var stickerView: MusicStickerView!
    @IBOutlet private weak var chooseOwnSongsButton: UIButton!
    @IBOutlet private weak var exchangeRequestButton: UIButton!

    private let db = Firestore.firestore()
    var friendName = ""
    var ownerUserID = ""
    var song: StickerSong?
    private var selectedOwnSongs: [StickerSong] = []
    private var isSendingExchangeRequest = false
    private var hasSentExchangeRequest = false

    override func viewDidLoad() {
        super.viewDidLoad()

        configureChooseOwnSongsButton()
        configureExchangeRequestButton()

        if let song {
            stickerView.configure(with: song, isPlaying: false)
        }
    }

    @IBAction private func didTapChooseOwnSongsButton(_ sender: UIButton) {
        let selectionViewController = OwnMusicSelectionViewController()
        selectionViewController.initiallySelectedSongIDs = selectedOwnSongs.map(\.id)
        selectionViewController.onSongsSelected = { [weak self] songs in
            self?.selectedOwnSongs = songs
            self?.configureChooseOwnSongsButton()
            self?.configureExchangeRequestButton()
        }

        let navigationController = UINavigationController(rootViewController: selectionViewController)
        navigationController.modalPresentationStyle = .pageSheet
        present(navigationController, animated: true)
    }

    private func configureChooseOwnSongsButton() {
        var configuration = chooseOwnSongsButton.configuration ?? .tinted()
        configuration.title = selectedOwnSongs.isEmpty
            ? "自分の曲を3曲選ぶ"
            : "選択済み: \(selectedOwnSongs.count)曲"
        configuration.cornerStyle = .capsule
        chooseOwnSongsButton.configuration = configuration
    }

    private func configureExchangeRequestButton() {
        var configuration = exchangeRequestButton.configuration ?? .filled()
        configuration.title = hasSentExchangeRequest
            ? "交換申請を送信済み"
            : "この曲と交換を申請する"
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = .systemPink
        configuration.baseForegroundColor = .white
        exchangeRequestButton.configuration = configuration

        let canSend = selectedOwnSongs.count == 3
            && !ownerUserID.isEmpty
            && song != nil
            && !isSendingExchangeRequest
            && !hasSentExchangeRequest
        exchangeRequestButton.isEnabled = canSend
        exchangeRequestButton.alpha = canSend || hasSentExchangeRequest ? 1.0 : 0.55
    }

    @IBAction private func didTapExchangeRequestButton(_ sender: UIButton) {
        guard selectedOwnSongs.count == 3 else {
            showAlert(title: "3曲選択してください", message: "交換を申請するには、自分のコレクションから3曲選ぶ必要があります。")
            return
        }

        let alert = UIAlertController(
            title: "交換を申請しますか？",
            message: "選んだ3曲を \(friendName) さんに共有して、表示中の曲との交換を申請します。相手が承認するまではコレクションの曲は変わりません。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "キャンセル", style: .cancel))
        alert.addAction(UIAlertAction(title: "申請する", style: .default) { [weak self] _ in
            self?.sendExchangeRequest()
        })
        present(alert, animated: true)
    }

    private func sendExchangeRequest() {
        guard let currentUserID = Auth.auth().currentUser?.uid,
              currentUserID != ownerUserID,
              let requestedSong = song,
              selectedOwnSongs.count == 3 else {
            showAlert(title: "申請できません", message: "交換に必要な情報が不足しています。")
            return
        }

        isSendingExchangeRequest = true
        configureExchangeRequestButton()

        db.collection("users").document(currentUserID).getDocument { [weak self] snapshot, error in
            DispatchQueue.main.async {
                guard let self else { return }

                if let error {
                    self.finishSendingExchangeRequest(error: error)
                    return
                }

                let senderName = ((snapshot?.data()?["userName"] as? String) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let displayName = senderName.isEmpty ? "名前未設定" : senderName
                let requestID = self.exchangeRequestID(
                    fromUserID: currentUserID,
                    toUserID: self.ownerUserID,
                    requestedSongID: requestedSong.id
                )
                let requestData: [String: Any] = [
                    "fromUserID": currentUserID,
                    "fromUserName": displayName,
                    "toUserID": self.ownerUserID,
                    "toUserName": self.friendName,
                    "requestedSong": self.songData(for: requestedSong),
                    "offeredSongs": self.selectedOwnSongs.map(self.songData(for:)),
                    "notificationTitle": "音楽交換リクエスト",
                    "notificationBody": "\(displayName) さんから音楽交換リクエストが届いています。",
                    "status": "pending",
                    "createdAt": FieldValue.serverTimestamp(),
                    "updatedAt": FieldValue.serverTimestamp()
                ]

                self.db.collection("songExchangeRequests")
                    .document(requestID)
                    .setData(requestData) { [weak self] error in
                        DispatchQueue.main.async {
                            self?.finishSendingExchangeRequest(error: error)
                        }
                    }
            }
        }
    }

    private func finishSendingExchangeRequest(error: Error?) {
        isSendingExchangeRequest = false

        if let error {
            configureExchangeRequestButton()
            showAlert(title: "送信できませんでした", message: "交換申請の送信に失敗しました。\n\(error.localizedDescription)")
            return
        }

        hasSentExchangeRequest = true
        configureExchangeRequestButton()
        showAlert(title: "交換申請を送りました", message: "\(friendName) さんが承認または拒否するまでお待ちください。")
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

    private func exchangeRequestID(
        fromUserID: String,
        toUserID: String,
        requestedSongID: String
    ) -> String {
        let safeSongID = requestedSongID.replacingOccurrences(of: "/", with: "_")
        return "\(fromUserID)_\(toUserID)_\(safeSongID)"
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
