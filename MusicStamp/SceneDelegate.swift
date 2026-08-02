//
//  SceneDelegate.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/03/28.
//

import UIKit
import FirebaseAuth

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private var authStateHandle: AuthStateDidChangeListenerHandle?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        self.window = window
        window.rootViewController = makeRootViewController(for: Auth.auth().currentUser)
        window.makeKeyAndVisible()

        authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            self?.updateRootViewController(for: user)
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        if let authStateHandle {
            Auth.auth().removeStateDidChangeListener(authStateHandle)
            self.authStateHandle = nil
        }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
    }

    func sceneWillResignActive(_ scene: UIScene) {
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
    }

    private func updateRootViewController(for user: User?) {
        guard let window else { return }

        let shouldShowHome = user != nil
        let isShowingHome = window.rootViewController is UITabBarController

        if shouldShowHome == isShowingHome {
            return
        }

        window.rootViewController = makeRootViewController(for: user)
    }

    private func makeRootViewController(for user: User?) -> UIViewController {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)

        if user != nil {
            if let homeViewController = storyboard.instantiateInitialViewController() {
                return homeViewController
            }
        }

        return storyboard.instantiateViewController(withIdentifier: "MakeUser")
    }
}
