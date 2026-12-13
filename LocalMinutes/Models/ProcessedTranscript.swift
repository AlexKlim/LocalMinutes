//
//  ProcessedTranscript.swift
//  LocalMinutes
//
//  Created by Alex K on 11/14/25.
//

import Foundation

struct ProcessedTranscript: Codable {
    var lines: [SpeakerLine]
    let fullText: String
    var speakerCount: Int
    let processedAt: Date

    var cleanedLines: [SpeakerLine]?
    var cleanedFullText: String?
    var cleanupError: String?

    var speakerEmbeddings: [String: [Float]]?

    init(lines: [SpeakerLine], fullText: String, speakerCount: Int, cleanedLines: [SpeakerLine]? = nil, cleanedFullText: String? = nil, cleanupError: String? = nil, speakerEmbeddings: [String: [Float]]? = nil) {
        self.lines = lines
        self.fullText = fullText
        self.speakerCount = speakerCount
        self.processedAt = Date()
        self.cleanedLines = cleanedLines
        self.cleanedFullText = cleanedFullText
        self.cleanupError = cleanupError
        self.speakerEmbeddings = speakerEmbeddings
    }

    mutating func renameSpeaker(_ oldName: String, to newName: String) {
        func renamed(_ lines: [SpeakerLine]) -> [SpeakerLine] {
            lines.map { line in
                var line = line
                if line.speakerId == oldName { line.speakerId = newName }
                return line
            }
        }
        lines = renamed(lines)
        cleanedLines = cleanedLines.map(renamed)
        speakerCount = Set(lines.map(\.speakerId)).count
        if let embedding = speakerEmbeddings?.removeValue(forKey: oldName) {
            speakerEmbeddings?[newName] = embedding
        }
    }

    var isEmpty: Bool {
        lines.isEmpty
    }

    var hasCleanedTranscript: Bool {
        cleanedLines != nil && !(cleanedLines?.isEmpty ?? true)
    }
}
