//
//  LocalSummarizer.swift
//  LocalMinutes
//
//  Meeting summaries from Apple's on-device model. No API key, no network.
//

import Foundation
import FoundationModels

@MainActor
final class LocalSummarizer {

    private static let instructions = """
    You are a professional meeting summarizer. Extract information accurately from the \
    transcript. Be concise. Never invent anything that is not in the transcript.
    """

    // ponytail: chars/4 estimate against the ~4k on-device context window. Swap for a real
    // token count if long meetings start throwing exceededContextWindowSize.
    private static let chunkCharBudget = 6000

#if DEBUG
    init() {
        let text = (1...50).map { "S1: line \($0) " + String(repeating: "x", count: 200) }.joined(separator: "\n")
        let parts = Self.chunks(of: text)
        let stripped = { (s: String) in s.replacingOccurrences(of: "\n", with: "") }
        assert(parts.count > 1, "a long transcript must split into chunks")
        assert(parts.allSatisfy { $0.count <= Self.chunkCharBudget + 512 }, "chunk blew the budget")
        assert(stripped(parts.joined()) == stripped(text), "chunking dropped transcript text")
        assert(Self.chunks(of: "S1: hi") == ["S1: hi\n"], "short transcript must stay in one chunk")
    }
#endif

    static var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(.deviceNotEligible):
            return "this Mac does not support Apple Intelligence"
        case .unavailable(.appleIntelligenceNotEnabled):
            return "Apple Intelligence is turned off in System Settings"
        case .unavailable(.modelNotReady):
            return "the on-device model is still downloading"
        case .unavailable(let reason):
            return "\(reason)"
        }
    }

    func generateSummary(from transcript: ProcessedTranscript) async throws -> MeetingSummary {
        if let reason = Self.unavailableReason {
            throw LocalSummarizerError.unavailable(reason)
        }

        let lines = transcript.cleanedLines ?? transcript.lines
        let text = lines.map { "\($0.speakerId): \($0.text)" }.joined(separator: "\n")

        print("🍏 Local model: generating meeting summary...")

        let source = try await condense(text)
        let session = LanguageModelSession(instructions: Self.instructions)
        let summary = try await session.respond(
            to: "Summarize this meeting transcript:\n\n\(source)",
            generating: MeetingSummary.self
        ).content

        print("✅ Local model: summary generated")
        return summary
    }

    private func condense(_ text: String, depth: Int = 0) async throws -> String {
        guard text.count > Self.chunkCharBudget else { return text }
        guard depth < 3 else { return String(text.prefix(Self.chunkCharBudget)) }

        let chunks = Self.chunks(of: text)
        var notes: [String] = []
        for (index, chunk) in chunks.enumerated() {
            let session = LanguageModelSession(instructions: Self.instructions)
            let response = try await session.respond(to: """
                Part \(index + 1) of \(chunks.count) of a meeting transcript. List every key \
                point, decision, action item and speaker name in it as short bullets.

                \(chunk)
                """)
            notes.append(response.content)
        }
        return try await condense(notes.joined(separator: "\n"), depth: depth + 1)
    }

    private static func chunks(of text: String) -> [String] {
        var chunks: [String] = []
        var current = ""
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if current.count + line.count > chunkCharBudget, !current.isEmpty {
                chunks.append(current)
                current = ""
            }
            current += line + "\n"
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }
}

enum LocalSummarizerError: LocalizedError {
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason):
            return "On-device summary unavailable: \(reason)"
        }
    }
}
