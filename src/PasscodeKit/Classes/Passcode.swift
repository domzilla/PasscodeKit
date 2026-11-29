//
//  Passcode.swift
//  PasscodeKit
//
//  Created by Dominic Rodemer on 22.10.24.
//

import CryptoKit
import LocalAuthentication
import UIKit

/// Receives callbacks about changes to a ``Passcode`` and the outcome of authentication attempts.
///
/// All methods are optional and called on the main thread, just before the matching notification is posted.
@objc
public protocol PasscodeDelegate {
    /// Called after a new passcode has been created and stored.
    @objc
    optional func passcodeCreated(_ passcode: Passcode)

    /// Called after an existing passcode has been changed.
    @objc
    optional func passcodeChanged(_ passcode: Passcode)

    /// Called after the passcode has been removed from storage.
    @objc
    optional func passcodeRemoved(_ passcode: Passcode)

    /// Called after a successful authentication against the stored passcode or via biometrics.
    @objc
    optional func passcodeAuthenticated(_ passcode: Passcode)

    /// Called after a failed authentication attempt.
    @objc
    optional func passcodeAuthenticationFaliure(_ passcode: Passcode)
}

enum PasscodeOption: String {
    case fourDigits

    case sixDigits

    case alphanumerical

    init(rawValue: String?) {
        switch rawValue {
        case PasscodeOption.fourDigits.rawValue:
            self = .fourDigits
        case PasscodeOption.sixDigits.rawValue:
            self = .sixDigits
        default:
            self = .alphanumerical
        }
    }

    var length: Int {
        switch self {
        case .fourDigits:
            4
        case .sixDigits:
            6
        default:
            Int.max
        }
    }
}

/// Called with `true` when the user authenticates, or `false` when they cancel. Failed attempts don't call it.
public typealias AuthenticationHandler = (Bool) -> Void

/// Creates, changes, removes and verifies an in-app passcode identified by a key.
///
/// The passcode is stored as a hash in `UserDefaults`. Biometric unlock is one app-wide setting shared by all
/// passcodes.
@objc
public class Passcode: NSObject {
    /// Posted on the main thread after a passcode is created. The `object` is the `Passcode`.
    @objc public static let PasscodeCreatedNotification = NSNotification.Name("PKPasscodeCreatedNotification")

    /// Posted on the main thread after a passcode is changed. The `object` is the `Passcode`.
    @objc public static let PasscodeChangedNotification = NSNotification.Name("PKPasscodeChangedNotification")

    /// Posted on the main thread after a passcode is removed. The `object` is the `Passcode`.
    @objc public static let PasscodeRemovedNotification = NSNotification.Name("PKPasscodeRemovedNotification")

    /// Posted on the main thread after a successful authentication by passcode or biometrics.
    /// The `object` is the `Passcode`.
    @objc public static let PasscodeAuthenticatedNotification = NSNotification
        .Name("PKPasscodeAuthenticatedNotification")

    /// Posted on the main thread after a failed authentication attempt. The `object` is the `Passcode`.
    @objc public static let PasscodeAuthenticationFaliureNotification = NSNotification
        .Name("PKPasscodeAuthenticationFaliureNotification")

    /// Hashes passcodes with MD5 instead of SHA256, to match hashes stored by older versions. Defaults to `false`.
    ///
    /// Set it before any passcode operation.
    @objc public static var legacyMD5Support: Bool = false

    let key: String

    private let userDefaultsKey: String

    private static let hashKey = "hash"

    private static let optionKey = "option"

    var option: PasscodeOption {
        if let dict = UserDefaults.standard.object(forKey: self.userDefaultsKey) as? [String: String] {
            return PasscodeOption(rawValue: dict[Passcode.optionKey])
        }

        return .fourDigits
    }

    /// The object notified about passcode changes and authentication results.
    @objc public weak var delegate: PasscodeDelegate?

    /// Creates a passcode identified by `key`. Instances with the same key share one stored passcode.
    @objc
    public init(key: String) {
        self.key = key
        self.userDefaultsKey = Passcode.userDefaultsKey(self.key)

        super.init()
    }

    /// Covers `viewController`'s view with a lock screen until the user authenticates.
    ///
    /// Does nothing if no passcode is set.
    @objc
    public func lock(_ viewController: UIViewController) {
        if self.isPasscodeSet() {
            let lockViewController = LockViewController(passcode: self)
            viewController.addChild(lockViewController)
            viewController.view.addSubview(lockViewController.view)
            lockViewController.didMove(toParent: viewController)
        }
    }

    /// Presents a modal passcode prompt that also offers biometrics if enabled, and can be cancelled.
    ///
    /// Does nothing, and never calls `handler`, if no passcode is set.
    ///
    /// - Parameter handler: Called with `true` on success or `false` if the user cancels.
    @objc
    public func authenticate(
        presentOn viewController: UIViewController,
        animated: Bool,
        handler: @escaping AuthenticationHandler
    ) {
        if self.isPasscodeSet() {
            let authenticateViewController = AuthenticateViewController(passcode: self, authenticationHandler: handler)
            let navigationController = UINavigationController(rootViewController: authenticateViewController)
            viewController.present(navigationController, animated: animated)
        }
    }

    /// Presents a modal flow where the user picks a format (4 digits, 6 digits or alphanumeric), then enters and
    /// confirms a new passcode.
    ///
    /// Replaces any existing passcode. On success, behaves like ``create(_:)``.
    @objc
    public func create(presentOn viewController: UIViewController, animated: Bool) {
        let createPasscodeViewController = CreatePasscodeViewController(passcode: self)
        let navigationController = UINavigationController(rootViewController: createPasscodeViewController)
        viewController.present(navigationController, animated: animated)
    }

    /// Stores `code` as the passcode, replacing any existing one.
    ///
    /// A 4- or 6-digit numeric code gets the matching digit entry UI; any other code is treated as alphanumeric.
    /// Then calls ``PasscodeDelegate/passcodeCreated(_:)`` and posts ``PasscodeCreatedNotification`` on the main
    /// thread.
    @objc
    public func create(_ code: String) {
        let dict = [
            Passcode.hashKey: self.hash(code),
            Passcode.optionKey: self.option(for: code).rawValue,
        ]
        UserDefaults.standard.setValue(dict, forKey: self.userDefaultsKey)
        UserDefaults.standard.synchronize()
        DispatchQueue.main.async {
            self.delegate?.passcodeCreated?(self)
            NotificationCenter.default.post(name: Passcode.PasscodeCreatedNotification, object: self)
        }
    }

    /// Presents a modal prompt for the current passcode, then removes it like ``remove()``.
    ///
    /// Does nothing if no passcode is set.
    @objc
    public func remove(presentOn viewController: UIViewController, animated: Bool) {
        if self.isPasscodeSet() {
            let removePasscodeViewController = RemovePasscodeViewController(passcode: self)
            let navigationController = UINavigationController(rootViewController: removePasscodeViewController)
            viewController.present(navigationController, animated: animated)
        }
    }

    /// Removes the passcode, then calls ``PasscodeDelegate/passcodeRemoved(_:)`` and posts
    /// ``PasscodeRemovedNotification`` on the main thread.
    ///
    /// Does nothing if no passcode is set.
    @objc
    public func remove() {
        if self.isPasscodeSet() {
            UserDefaults.standard.removeObject(forKey: self.userDefaultsKey)
            UserDefaults.standard.synchronize()
            DispatchQueue.main.async {
                self.delegate?.passcodeRemoved?(self)
                NotificationCenter.default.post(name: Passcode.PasscodeRemovedNotification, object: self)
            }
        }
    }

    /// Presents a modal flow that checks the current passcode, then has the user enter and confirm a new one.
    ///
    /// On success, behaves like ``change(_:)``. Does nothing if no passcode is set.
    @objc
    public func change(presentOn viewController: UIViewController, animated: Bool) {
        if self.isPasscodeSet() {
            let changePasscodeViewController = ChangePasscodeViewController(passcode: self)
            let navigationController = UINavigationController(rootViewController: changePasscodeViewController)
            viewController.present(navigationController, animated: animated)
        }
    }

    /// Replaces the passcode with `code`, then calls ``PasscodeDelegate/passcodeChanged(_:)`` and posts
    /// ``PasscodeChangedNotification`` on the main thread.
    ///
    /// The format is inferred from `code` as in ``create(_:)``. Does nothing if no passcode is set.
    @objc
    public func change(_ code: String) {
        if self.isPasscodeSet() {
            let dict = [
                Passcode.hashKey: self.hash(code),
                Passcode.optionKey: self.option(for: code).rawValue,
            ]
            UserDefaults.standard.setValue(dict, forKey: self.userDefaultsKey)
            UserDefaults.standard.synchronize()
            DispatchQueue.main.async {
                self.delegate?.passcodeChanged?(self)
                NotificationCenter.default.post(name: Passcode.PasscodeChangedNotification, object: self)
            }
        }
    }

    /// Verifies `code` against the stored passcode, or shows the biometric prompt if `code` is `nil`.
    ///
    /// Reports the result to the delegate and through ``PasscodeAuthenticatedNotification`` or
    /// ``PasscodeAuthenticationFaliureNotification`` on the main thread. A `nil` code with biometrics disabled fails.
    ///
    /// - Returns: `true` if authentication succeeded.
    /// - Throws: An `LAError` if biometrics are unavailable, fail or are cancelled. No failure is reported then.
    @objc
    public func authenticate(_ code: String?) async throws -> Bool {
        var authenticated = false

        if let code {
            if let dict = UserDefaults.standard.object(forKey: self.userDefaultsKey) as? [String: String] {
                let storedHash = dict[Passcode.hashKey]
                let hash = self.hash(code)
                authenticated = (hash == storedHash)
            }
        } else if Passcode.isBiometricsEnabled() {
            let context = LAContext()
            var error: NSError?
            let biometricsAvailable = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            if let error {
                throw error
            }

            if biometricsAvailable {
                authenticated = try await context.evaluatePolicy(
                    .deviceOwnerAuthenticationWithBiometrics,
                    localizedReason: NSLocalizedString(
                        "Verify your identity",
                        bundle: Bundle.PasscodeKitRessourceBundle,
                        comment: "Biometric authentication prompt reason"
                    )
                )
            }
        }

        if authenticated {
            await MainActor.run {
                self.delegate?.passcodeAuthenticated?(self)
                NotificationCenter.default.post(name: Passcode.PasscodeAuthenticatedNotification, object: self)
            }
        } else {
            await MainActor.run {
                self.delegate?.passcodeAuthenticationFaliure?(self)
                NotificationCenter.default.post(name: Passcode.PasscodeAuthenticationFaliureNotification, object: self)
            }
        }

        return authenticated
    }

    /// Returns whether a passcode is stored for this key.
    @objc
    public func isPasscodeSet() -> Bool {
        UserDefaults.standard.object(forKey: self.userDefaultsKey) != nil
    }

    /// Returns whether biometrics (Face ID, Touch ID or Optic ID) are available, enrolled and permitted for this app.
    @objc
    public static func canEnableBiometrics() -> Bool {
        let context = LAContext()
        var error: NSError?
        let canEnableBiometrics = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        if let error {
            debugPrint(error)
        }

        return canEnableBiometrics
    }

    /// Turns biometric unlock on or off for all passcodes in the app.
    ///
    /// Enabling shows the biometric prompt and turns it on only if that succeeds. Disabling never prompts.
    ///
    /// - Returns: `true` if biometrics were enabled.
    /// - Throws: An `LAError` if biometrics are unavailable, fail or are cancelled.
    @objc
    public static func enableBiometrics(_ enable: Bool) async throws -> Bool {
        if enable {
            let context = LAContext()
            var error: NSError?
            let canEnableBiometrics = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            if let error {
                throw error
            }

            if canEnableBiometrics {
                let enabled = try await context.evaluatePolicy(
                    .deviceOwnerAuthenticationWithBiometrics,
                    localizedReason: NSLocalizedString(
                        "Enable biometric authentication",
                        bundle: Bundle.PasscodeKitRessourceBundle,
                        comment: "Biometric enrollment prompt reason"
                    )
                )
                UserDefaults.standard.setValue(enabled, forKey: "net.domzilla.PasscodeKit.enableBiometrics")
                UserDefaults.standard.synchronize()
                return enabled
            }
        } else {
            UserDefaults.standard.setValue(false, forKey: "net.domzilla.PasscodeKit.enableBiometrics")
            UserDefaults.standard.synchronize()
        }

        return false
    }

    /// Returns whether biometric unlock is turned on. See ``enableBiometrics(_:)``.
    @objc
    public static func isBiometricsEnabled() -> Bool {
        UserDefaults.standard.bool(forKey: "net.domzilla.PasscodeKit.enableBiometrics")
    }
}

// MARK: - Hash Import

@objc
extension Passcode {
    /// Stores a precomputed passcode hash for the passcode with `key`, replacing any existing one.
    ///
    /// The passcode is treated as alphanumeric. The delegate and observers aren't notified.
    ///
    /// - Parameter hash: The lowercase hex SHA256 digest of the UTF-8 passcode, or MD5 if ``legacyMD5Support`` is on.
    /// - Parameter key: The key passed to ``init(key:)``.
    public static func setHash(_ hash: String, forKey key: String) {
        let dict = [
            Passcode.hashKey: hash,
            Passcode.optionKey: PasscodeOption.alphanumerical.rawValue,
        ]
        let userDefaultsKey = Passcode.userDefaultsKey(key)
        UserDefaults.standard.setValue(dict, forKey: userDefaultsKey)
        UserDefaults.standard.synchronize()
    }
}

// MARK: - Private Helpers

extension Passcode {
    private func hash(_ string: String) -> String {
        let data = Data(string.utf8)
        let digest: any Digest = Passcode.legacyMD5Support ? Insecure.MD5.hash(data: data) : SHA256.hash(data: data)
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }

    private func option(for code: String) -> PasscodeOption {
        let digitCharacters = CharacterSet(charactersIn: "0123456789")
        let isNumeric = CharacterSet(charactersIn: code).isSubset(of: digitCharacters)

        if isNumeric {
            if code.count == 4 {
                return .fourDigits
            }
            if code.count == 6 {
                return .sixDigits
            }
        }

        return .alphanumerical
    }

    fileprivate static func userDefaultsKey(_ key: String) -> String {
        "net.domzilla.PasscodeKit." + key
    }
}
