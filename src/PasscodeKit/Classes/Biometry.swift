//
//  Biometry.swift
//  PasscodeKit
//
//  Created by Dominic Rodemer on 04.11.24.
//

import LocalAuthentication
import UIKit

/// The device's biometry type (Face ID, Touch ID or Optic ID), with a display name and SF Symbol name for UI.
@objc
public class Biometry: NSObject {
    /// The shared instance. Its values are detected once, on first access.
    @objc public static let shared = Biometry()

    /// The device's biometry type, or `.none` without biometric hardware. Doesn't tell whether biometrics are
    /// enrolled or permitted.
    @objc public var type: LABiometryType = .none

    /// `"Face ID"`, `"Touch ID"` or `"Optic ID"`, or `nil` if ``type`` is `.none`.
    @objc public var name: String?

    /// The SF Symbol name for ``type`` (`"faceid"`, `"touchid"` or `"opticid"`), or `nil` if ``type`` is `.none`.
    @objc public var imageName: String?

    override init() {
        super.init()

        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        if let error {
            debugPrint(error)
        }

        self.type = context.biometryType

        if self.type == .opticID {
            self.name = "Optic ID"
            self.imageName = "opticid"
        } else if self.type == .faceID {
            self.name = "Face ID"
            self.imageName = "faceid"
        } else if self.type == .touchID {
            self.name = "Touch ID"
            self.imageName = "touchid"
        }
    }

    /// Presents an alert that the app lacks biometric access, with a button that opens the app's Settings.
    ///
    /// Does nothing unless `error` is an `LAError` with code `.biometryNotAvailable`.
    ///
    /// - Parameter error: The error from a biometric authentication attempt.
    /// - Parameter appName: The app name shown in the alert message.
    @objc
    public static func presentErrorAlert(
        on viewController: UIViewController,
        with error: Error,
        appName: String
    ) {
        if let error = error as? LAError, error.code == .biometryNotAvailable {
            let alertController = UIAlertController(
                title: error.localizedDescription,
                message: String(
                    format: NSLocalizedString(
                        "%@ doesn’t have access to biometric authentication.",
                        bundle: Bundle.PasscodeKitRessourceBundle,
                        comment: "Message that the app doesn't have access rights to biometric authentication. Placeholder is app name."
                    ),
                    appName
                ),
                preferredStyle: .alert
            )
            alertController.addAction(UIAlertAction(
                title: NSLocalizedString(
                    "Cancel",
                    bundle: Bundle
                        .PasscodeKitRessourceBundle,
                    comment: "Title for 'Cancel' Button"
                ),
                style: .cancel
            ))
            alertController.addAction(UIAlertAction(
                title: NSLocalizedString(
                    "Settings",
                    bundle: Bundle
                        .PasscodeKitRessourceBundle,
                    comment: "Title for 'Settings' Button"
                ),
                style: .default,
                handler: { _ in
                    UIApplication.shared.open(
                        URL(string: UIApplication.openSettingsURLString)!,
                        options: [:],
                        completionHandler: nil
                    )
                }
            ))
            viewController.present(alertController, animated: true)
        }
    }
}
