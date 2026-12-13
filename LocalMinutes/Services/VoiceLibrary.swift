//
//  VoiceLibrary.swift
//  LocalMinutes
//
//  Voices the user has named, kept on this Mac so a known voice gets its name
//  back in later meetings
//

import Foundation

enum VoiceLibrary {
    private static let voicesKey = "voiceLibrary"
    private static let myNameKey = "voiceLibraryMyName"

    static let maxDistance: Float = 0.5

    static var myName: String {
        get { UserDefaults.standard.string(forKey: myNameKey) ?? "Me" }
        set { UserDefaults.standard.set(newValue, forKey: myNameKey) }
    }

    static var voices: [String: [Float]] {
        get {
            guard let data = UserDefaults.standard.data(forKey: voicesKey) else { return [:] }
            return (try? JSONDecoder().decode([String: [Float]].self, from: data)) ?? [:]
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: voicesKey)
        }
    }

    static func remember(_ name: String, embedding: [Float]) {
        var library = voices
        if let known = library[name], known.count == embedding.count {
            library[name] = zip(known, embedding).map { ($0 + $1) / 2 }
        } else {
            library[name] = embedding
        }
        voices = library
    }

    static func names(for speakers: [String: [Float]], library: [String: [Float]] = voices) -> [String: String] {
        let pairs = speakers.flatMap { speaker in
            library.map { (speaker: speaker.key, name: $0.key, distance: distance(speaker.value, $0.value)) }
        }

        var result: [String: String] = [:]
        for pair in pairs.filter({ $0.distance < maxDistance }).sorted(by: { $0.distance < $1.distance })
        where result[pair.speaker] == nil && !result.values.contains(pair.name) {
            result[pair.speaker] = pair.name
        }
        return result
    }

    static func distance(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 2 }
        var dot: Float = 0, normA: Float = 0, normB: Float = 0
        for index in a.indices {
            dot += a[index] * b[index]
            normA += a[index] * a[index]
            normB += b[index] * b[index]
        }
        return 1 - dot / max((normA * normB).squareRoot(), .ulpOfOne)
    }
}
