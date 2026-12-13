//
//  JiteraModels.swift
//  LocalMinutes
//
//  Models for JiteraBoost AI service
//

import Foundation
import FoundationModels

// MARK: - Common Models

struct JiteraMessage: Codable {
    let role: String
    let content: String
}

struct JiteraResponse: Codable {
    let choices: [Choice]?
    let error: String?

    struct Choice: Codable {
        let message: JiteraMessage
    }
}

enum JiteraBoostError: LocalizedError {
    case invalidResponse
    case apiError(Int, String)
    case noResult

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from JiteraBoost API"
        case .apiError(let code, let message):
            return "JiteraBoost API error (\(code)): \(message)"
        case .noResult:
            return "No result returned from JiteraBoost API"
        }
    }
}

// MARK: - Transcript Models

struct CleanedTranscript: Codable {
    let lines: [CleanedLine]
}

struct CleanedLine: Codable {
    let speaker: String
    let text: String
}

// MARK: - Summary Models

@Generable
struct MeetingSummary: Codable {
    @Guide(description: "Brief overview of the meeting, 2-3 sentences")
    let overview: String
    let participants: [String]
    let keyPoints: [String]
    let actionItems: [ActionItem]
    let decisions: [String]
    let topics: [String]
    let nextSteps: [String]
}

@Generable
struct ActionItem: Codable {
    @Guide(description: "Who the task was assigned to, if the transcript says")
    let speaker: String?
    let task: String
    @Guide(description: "high, medium or low")
    let priority: String?
}

// MARK: - Summary Formatting

extension MeetingSummary {
    var markdown: String {
        var md = "# Meeting Summary\n\n"

        md += "## Overview\n\n"
        md += overview + "\n\n"

        if !participants.isEmpty {
            md += "## Participants\n\n"
            for participant in participants {
                md += "- \(participant)\n"
            }
            md += "\n"
        }

        if !keyPoints.isEmpty {
            md += "## Key Points\n\n"
            for point in keyPoints {
                md += "- \(point)\n"
            }
            md += "\n"
        }

        if !actionItems.isEmpty {
            md += "## Action Items\n\n"
            for item in actionItems {
                var line = "- [ ] "
                if let speaker = item.speaker {
                    line += "**\(speaker)**: "
                }
                line += item.task
                if let priority = item.priority {
                    line += " _[\(priority)]_"
                }
                md += line + "\n"
            }
            md += "\n"
        }

        if !decisions.isEmpty {
            md += "## Decisions Made\n\n"
            for decision in decisions {
                md += "- \(decision)\n"
            }
            md += "\n"
        }

        if !topics.isEmpty {
            md += "## Topics Discussed\n\n"
            for topic in topics {
                md += "- \(topic)\n"
            }
            md += "\n"
        }

        if !nextSteps.isEmpty {
            md += "## Next Steps\n\n"
            for step in nextSteps {
                md += "- \(step)\n"
            }
            md += "\n"
        }

        return md
    }
}

// MARK: - Pyannote Diarization Models

struct PyannoteDiarizationResponse: Codable {
    let segments: [PyannoteSegment]
    let numSpeakers: Int
    let error: String?

    enum CodingKeys: String, CodingKey {
        case segments
        case numSpeakers = "num_speakers"
        case error
    }
}

struct PyannoteSegment: Codable {
    let speaker: String
    let start: Double
    let end: Double
}
