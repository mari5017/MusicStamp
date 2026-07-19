//
//  KeyboardAvoidingViewController.swift
//  MusicStamp
//
//  Created by Codex on 2026/06/07.
//

import UIKit

class KeyboardAvoidingViewController: UIViewController {

    var keyboardAvoidingTextFields: [UITextField] {
        []
    }

    var keyboardSpacing: CGFloat {
        20
    }

    private weak var activeTextField: UITextField?
    private var currentKeyboardFrame: CGRect = .zero

    override func viewDidLoad() {
        super.viewDidLoad()
        configureTextFields()
        configureKeyboardDismissGesture()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        registerForKeyboardNotifications()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        unregisterForKeyboardNotifications()
        applyKeyboardOffset(0, duration: 0.2, options: [.beginFromCurrentState, .curveEaseOut])
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureTextFields() {
        for (index, textField) in keyboardAvoidingTextFields.enumerated() {
            textField.delegate = self
            textField.returnKeyType = index == keyboardAvoidingTextFields.count - 1 ? .done : .next
            textField.enablesReturnKeyAutomatically = true
            textField.addTarget(self, action: #selector(handleEditingDidBegin(_:)), for: .editingDidBegin)
        }
    }

    private func configureKeyboardDismissGesture() {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)
    }

    private func registerForKeyboardNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleKeyboardWillChangeFrame(_:)),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleKeyboardWillHide(_:)),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
    }

    private func unregisterForKeyboardNotifications() {
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    @objc private func handleEditingDidBegin(_ textField: UITextField) {
        activeTextField = textField

        guard currentKeyboardFrame != .zero else {
            return
        }

        applyKeyboardOffset(
            requiredKeyboardOffset(),
            duration: 0.25,
            options: [.beginFromCurrentState, .curveEaseOut]
        )
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func handleKeyboardWillChangeFrame(_ notification: Notification) {
        guard let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
            return
        }

        currentKeyboardFrame = keyboardFrame
        applyKeyboardOffset(
            requiredKeyboardOffset(),
            duration: keyboardAnimationDuration(from: notification),
            options: keyboardAnimationOptions(from: notification)
        )
    }

    @objc private func handleKeyboardWillHide(_ notification: Notification) {
        currentKeyboardFrame = .zero
        applyKeyboardOffset(
            0,
            duration: keyboardAnimationDuration(from: notification),
            options: keyboardAnimationOptions(from: notification)
        )
    }

    private func requiredKeyboardOffset() -> CGFloat {
        guard let activeTextField else {
            return 0
        }

        let keyboardFrameInView = view.convert(currentKeyboardFrame, from: nil)
        let textFieldFrameInView = activeTextField.convert(activeTextField.bounds, to: view)
        let overlap = textFieldFrameInView.maxY + keyboardSpacing - keyboardFrameInView.minY

        return max(0, overlap)
    }

    private func applyKeyboardOffset(
        _ offset: CGFloat,
        duration: TimeInterval,
        options: UIView.AnimationOptions
    ) {
        UIView.animate(withDuration: duration, delay: 0, options: options) {
            self.view.transform = CGAffineTransform(translationX: 0, y: -offset)
        }
    }

    private func keyboardAnimationDuration(from notification: Notification) -> TimeInterval {
        notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval ?? 0.25
    }

    private func keyboardAnimationOptions(from notification: Notification) -> UIView.AnimationOptions {
        let curve = notification.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt ?? 7
        return [UIView.AnimationOptions(rawValue: curve << 16), .beginFromCurrentState]
    }
}

extension KeyboardAvoidingViewController: UITextFieldDelegate {

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard let currentIndex = keyboardAvoidingTextFields.firstIndex(of: textField) else {
            textField.resignFirstResponder()
            return true
        }

        let nextIndex = currentIndex + 1

        if keyboardAvoidingTextFields.indices.contains(nextIndex) {
            keyboardAvoidingTextFields[nextIndex].becomeFirstResponder()
        } else {
            textField.resignFirstResponder()
        }

        return true
    }
}
