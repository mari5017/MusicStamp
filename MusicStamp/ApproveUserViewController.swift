//
//  ApproveUserViewController.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/06/07.
//

import UIKit
import Firebase
import FirebaseFirestore
import FirebaseAuth

class ApproveUserViewController: KeyboardAvoidingViewController {

    let auth = Auth.auth()
    
    @IBOutlet weak var emailTextField: UITextField!
    @IBOutlet weak var passwordTextField: UITextField!

    override var keyboardAvoidingTextFields: [UITextField] {
        [emailTextField, passwordTextField]
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        passwordTextField.isSecureTextEntry = true
    }
    
    @IBAction func tappedLoginButton(_ sender: Any) {
        let email = emailTextField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let password = passwordTextField.text ?? ""

        guard !email.isEmpty, !password.isEmpty else {
            showAuthAlert(message: "メールアドレスとパスワードを入力してください。")
            return
        }
        signInUser(emailText: email, passwordText: password)
    }
    
    func signInUser(emailText: String, passwordText: String) {
        auth.signIn(withEmail: emailText, password: passwordText) { [weak self] _, error in
            guard let self else { return }

            if let error {
                print("error:\(error)")
                DispatchQueue.main.async {
                    self.showAuthAlert(message: self.loginErrorMessage(from: error))
                }
                return
            }

            DispatchQueue.main.async {
                let makeUserVC = self.presentingViewController as? MakeUserViewController
                self.dismiss(animated: true) {
                    makeUserVC?.goToHome()
                }
            }
        }
    }

    private func loginErrorMessage(from error: Error) -> String {
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain,
              let code = AuthErrorCode(rawValue: nsError.code) else {
            return "ログインに失敗しました。しばらくしてから再度お試しください。"
        }

        switch code {
        case .invalidCredential, .wrongPassword, .userNotFound, .invalidEmail:
            return "メールアドレスまたはパスワードが正しくありません。"
        case .networkError:
            return "ネットワークエラーが発生しました。接続を確認してください。"
        case .tooManyRequests:
            return "試行回数が多すぎます。しばらくしてから再度お試しください。"
        default:
            return "ログインに失敗しました。（\(nsError.code)）"
        }
    }

    private func showAuthAlert(message: String) {
        let alert = UIAlertController(title: "ログインエラー", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
