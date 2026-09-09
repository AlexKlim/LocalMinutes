//
//  JiteraBoostConfig.swift
//  Jiterka
//
//  Configuration for JiteraBoost AI service
//

import Foundation

enum JiteraBoostConfig {
    private static let userDefaultsKey = "JiteraBoostAPIKey"
    static let localOnlyKey = "JiteraBoostLocalOnly"

    static var localOnly: Bool {
        get { UserDefaults.standard.bool(forKey: localOnlyKey) }
        set { UserDefaults.standard.set(newValue, forKey: localOnlyKey) }
    }

    static var apiKey: String {
        get {
            UserDefaults.standard.string(forKey: userDefaultsKey) ?? ""
        }
        set {
            UserDefaults.standard.set(newValue, forKey: userDefaultsKey)
        }
    }

    static var isConfigured: Bool {
        !localOnly && !apiKey.isEmpty
    }

    static func clearAPIKey() {
        UserDefaults.standard.removeObject(forKey: userDefaultsKey)
    }
}
