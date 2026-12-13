//
//  JiteraBoostConfig.swift
//  LocalMinutes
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

    private static let serverURLKey = "JiteraBoostServerURL"
    static let defaultServerURL = "https://ai.jitera.app/v1"

    // OpenAI-compatible base URL, without the /chat/completions suffix
    static var serverURL: String {
        get { UserDefaults.standard.string(forKey: serverURLKey) ?? defaultServerURL }
        set { UserDefaults.standard.set(newValue, forKey: serverURLKey) }
    }

    static var chatCompletionsURL: URL {
        let base = normalizedServerURL(serverURL) ?? defaultServerURL
        return URL(string: base + "/chat/completions")!
    }

    // Returns nil for anything that is not an http(s) URL with a host. Empty input means default.
    static func normalizedServerURL(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return defaultServerURL }
        while value.hasSuffix("/") { value.removeLast() }
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host != nil else { return nil }
        return value
    }

    static var isConfigured: Bool {
        !localOnly && !apiKey.isEmpty
    }

    static func clearAPIKey() {
        UserDefaults.standard.removeObject(forKey: userDefaultsKey)
    }
}
