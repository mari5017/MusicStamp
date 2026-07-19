//
//  MakeUseViewController.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/06/07.
//

import Foundation
import UIKit
import Firebase
//import FirebaseStorage
import FirebaseAuth



class MakeUserViewController: KeyboardAvoidingViewController {
    
    //    @IBOutlet weak var userProfileButton: UIButton!
    @IBOutlet weak var emailTextField: UITextField!
    @IBOutlet weak var userNameTextField: UITextField!
    @IBOutlet weak var passwordTextField: UITextField!
    
    override var keyboardAvoidingTextFields: [UITextField] {
        [emailTextField, userNameTextField, passwordTextField]
    }
    
    //    let storageRef = Storage.storage().reference(forURL: "Storageのurl")
    
    
    override func viewDidLoad() {
        super.viewDidLoad()
        passwordTextField.isSecureTextEntry = true
    }
    
    //    @IBAction func tappedProfileButton(_ sender: Any) {
    //        //中のコードはコピペする
    //        let imagePickerController = UIImagePickerController()
    //        imagePickerController.delegate = self
    //        imagePickerController.allowsEditing = true
    //
    //        self.present(imagePickerController, animated: true, completion: nil)
    //    }
    
    
    func createUser(emailText: String, passwordText: String) {

        Auth.auth().createUser(withEmail: emailText, password: passwordText) { authResult, error in

            // エラーチェック
            if let error = error {
                print("登録失敗: \(error.localizedDescription)")
                return
            }

            // ユーザー作成成功
            guard let user = authResult?.user else {
                return
            }

            print("登録成功！UID: \(user.uid)")

            let addData: [String: Any] = [
                "userName": self.userNameTextField.text ?? ""
            ]

            let db = Firestore.firestore()
            db.collection("users")
                .document(user.uid)
                .setData(addData) { error in

                    if let error = error {
                        print("Firestore保存失敗: \(error)")
                        return
                    }

                    print("Firestore保存成功")

                    // メインスレッドで画面遷移
                    DispatchQueue.main.async {
                        self.performSegue(withIdentifier: "toHome", sender: nil)
                    }
                }
        }
    }
    
    @IBAction func tappedSignUpButton(_ sender: Any) {
        if emailTextField.text != nil && passwordTextField.text != nil{
            createUser(emailText: emailTextField.text!, passwordText: passwordTextField.text!)
        }
    }
    
    @IBAction func toLoginButton(_ sender: Any) {
        self.performSegue(withIdentifier: "toLogin", sender: nil)
    }
}

//コピペとx codeのrefactor機能をうまく活用すべし！
extension MakeUserViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate{
    
    //    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
    //        //サイズなどを変えた際に受け取るイメージ
    //        if let image = info[.editedImage] as? UIImage{
    //            userProfileButton.setImage(image.withRenderingMode(.alwaysOriginal), for: .normal)
    //            //大きさが何も変わっていない
    //        }else if let originalImage = info[.originalImage] as? UIImage{
    //            userProfileButton.setImage(originalImage.withRenderingMode(.alwaysOriginal), for: .normal)
    //        }
    //
    //        userProfileButton.setTitle("", for: .normal)
    //        userProfileButton.imageView?.contentMode = .scaleAspectFill
    //        userProfileButton.contentHorizontalAlignment = .fill
    //        userProfileButton.contentVerticalAlignment = .fill
    //        userProfileButton.clipsToBounds = true
    //        dismiss(animated: true, completion: nil)
    //    }
    
//    func transition(){
//        //Main.storyBoardを取得
//        let storyboard = UIStoryboard(name: "Main", bundle: nil)
//        ////tabBarControllerに遷移
//        let tabView = storyboard.instantiateViewController(withIdentifier: "tab") as! UITabBarController
//        tabView.modalPresentationStyle = .fullScreen
//        //タブを指定する。
//        tabView.selectedIndex = 0
//        self.present(tabView, animated: true, completion: nil)
//    }
}
