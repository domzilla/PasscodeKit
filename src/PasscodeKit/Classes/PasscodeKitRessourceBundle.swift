//
//  PasscodeKitRessourceBundle.swift
//  PasscodeKit
//
//  Created by Dominic Rodemer on 21.10.24.
//

import Foundation

extension Bundle {
    /// PasscodeKit's resource bundle, or `Bundle.main` if the framework bundle can't be found.
    public static var PasscodeKitRessourceBundle: Bundle = .init(identifier: "net.domzilla.PasscodeKit") ?? Bundle.main
}
