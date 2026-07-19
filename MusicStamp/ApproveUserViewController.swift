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
import FirebaseStorage
//import FirebaseStorageUI

class ApproveUserViewController: KeyboardAvoidingViewController {

    let storageRef = Storage.storage().reference(forURL: "URLをコピー")
    
    let auth = Auth.auth()
    
    @IBOutlet weak var emailTextField: UITextField!
    @IBOutlet weak var passwordTextField: UITextField!

//    override var keyboardAvoidingTextFields: [UITextField] {
//        [emailTextField, passwordTextField]
//    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        passwordTextField.isSecureTextEntry = true
    }
    
    @IBAction func tappedLoginButton(_ sender: Any) {
        signInUser(emailText: emailTextField.text!, passwordText: passwordTextField.text!)
    }
    
    func signInUser(emailText: String, passwordText: String){
        auth.signIn(withEmail: emailText, password: passwordText) { AuthDataResult, Error in
            if let err = Error{
                print("error:\(err) ")
            }
            
//            self.transition()
        }
    }
    
    //SignUpからコピーする
//    func transition(){
//        let storyboard = UIStoryboard(name: "Main", bundle: nil)
//        let tabView = storyboard.instantiateViewController(withIdentifier: "tab") as! UITabBarController
//        tabView.selectedIndex = 0
//        tabView.modalPresentationStyle = .fullScreen
//        self.present(tabView, animated: true, completion: nil)
//    }
}
