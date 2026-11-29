//
//  AppPasscode.swift
//  PasscodeKit
//
//  Created by Dominic Rodemer on 22.10.24.
//

import UIKit

/// A ``Passcode`` that locks the whole app at launch and whenever it enters the background or returns to the
/// foreground, and unlocks it once the user authenticates.
///
/// - Important: Call ``applicationDidFinishLaunching()`` from `application(_:didFinishLaunchingWithOptions:)`.
@objc
public class AppPasscode: Passcode {
    /// The shared app passcode. Use it for all app-level locking and authentication.
    @objc public static let shared = AppPasscode()

    private static let key = "AppPasscode.Key"

    private var rootViewController: [String: UIViewController] = [:]

    private var locked: Bool = false

    /// Creates an app passcode. Prefer ``shared``: instances share the stored passcode but not the locked state.
    @objc
    public init() {
        super.init(key: AppPasscode.key)
    }

    /// Same as ``init()``. `key` is ignored.
    @objc
    // swiftformat:disable:next unusedArguments
    override public init(key: String) {
        super.init(key: AppPasscode.key)
    }

    /// Starts auto-locking ``shared`` on background and foreground transitions, locks the app now and shows the
    /// biometric prompt if enabled.
    ///
    /// Call it once from `application(_:didFinishLaunchingWithOptions:)`. Without it, the app never locks itself.
    @objc
    public static func applicationDidFinishLaunching() {
        NotificationCenter.default.addObserver(
            AppPasscode.shared,
            selector: #selector(applicationWillEnterForegroundNotification(_:)),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            AppPasscode.shared,
            selector: #selector(applicationDidEnterBackgroundNotification(_:)),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )

        AppPasscode.shared.lock()

        if Passcode.isBiometricsEnabled() {
            Task {
                do {
                    _ = try await AppPasscode.shared.authenticate(nil)
                } catch {
                    debugPrint(error)
                }
            }
        }
    }

    /// Replaces a window's root view controller with a lock screen until the user authenticates.
    ///
    /// Does nothing if the app is already locked or no passcode is set.
    ///
    /// - Note: Only one window is locked: the first one found with a root view controller.
    @objc
    public func lock() {
        if self.locked {
            return
        }

        if self.isPasscodeSet() {
            for scene in UIApplication.shared.connectedScenes {
                if let windowScene = scene as? UIWindowScene {
                    let lockViewController = LockViewController(passcode: self)
                    for window in windowScene.windows {
                        if let viewController = window.rootViewController {
                            self.rootViewController[windowScene.session.persistentIdentifier] = viewController
                            window.rootViewController = lockViewController
                            self.locked = true
                            return
                        }
                    }
                }
            }
        }
    }

    /// Same as ``lock()``. `viewController` is ignored.
    @objc
    // swiftformat:disable:next unusedArguments
    override public func lock(_ viewController: UIViewController) {
        self.lock()
    }

    /// Authenticates like ``Passcode/authenticate(_:)`` and unlocks the app on success.
    ///
    /// If the app isn't locked, returns `true` without checking `code` or notifying anyone.
    ///
    /// - Returns: `true` if authentication succeeded or the app wasn't locked.
    /// - Throws: An `LAError` if biometrics are unavailable, fail or are cancelled.
    @objc
    override public func authenticate(_ code: String?) async throws -> Bool {
        if !self.locked {
            return true
        }

        let authenticated = try await super.authenticate(code)

        await MainActor.run {
            if authenticated {
                for scene in UIApplication.shared.connectedScenes {
                    if let windowScene = scene as? UIWindowScene {
                        for window in windowScene.windows {
                            if window.rootViewController is LockViewController {
                                if
                                    let viewController = self
                                        .rootViewController[windowScene.session.persistentIdentifier]
                                {
                                    window.rootViewController = viewController
                                    self.rootViewController
                                        .removeValue(forKey: windowScene.session.persistentIdentifier)
                                    break
                                }
                            }
                        }
                    }
                }
                self.locked = false
            }
        }

        return authenticated
    }
}

// MARK: - UIApplication Notifications

extension AppPasscode {
    @objc
    private func applicationWillEnterForegroundNotification(_: Notification) {
        self.lock()

        if Passcode.isBiometricsEnabled() {
            Task {
                do {
                    _ = try await self.authenticate(nil)
                } catch {
                    debugPrint(error)
                }
            }
        }
    }

    @objc
    private func applicationDidEnterBackgroundNotification(_: Notification) {
        self.lock()
    }
}
