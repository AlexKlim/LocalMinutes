//
//  SpeakerAttribution.swift
//  LocalMinutes
//
//  Decides who said each word and groups the words into lines
//

import Foundation

enum SpeakerAttribution {
    static let unknownSpeaker = "SPEAKER_0"

    static func lines(
        micWords: [TranscriptionSegment],
        otherWords: [TranscriptionSegment],
        diarization: DiarizationResult,
        knownNames: [String: String],
        myName: String
    ) -> (lines: [SpeakerLine], embeddings: [String: [Float]]) {
        var labels: [String: String] = [:]
        var embeddings: [String: [Float]] = [:]
        var nextNumber = 1

        func label(for speakerId: String?) -> String {
            guard let speakerId else { return unknownSpeaker }
            if let existing = labels[speakerId] { return existing }

            let newLabel: String
            if let name = knownNames[speakerId] {
                newLabel = name
            } else {
                newLabel = "SPEAKER_\(nextNumber)"
                nextNumber += 1
            }
            labels[speakerId] = newLabel
            embeddings[newLabel] = diarization.speakerEmbeddings[speakerId]
            return newLabel
        }

        var tagged = dropBleed(micWords, heardIn: otherWords).map { (word: $0, speaker: myName) }
        tagged += otherWords.map { (word: $0, speaker: label(for: speaker(of: $0, in: diarization.segments))) }
        tagged.sort { $0.word.startTime < $1.word.startTime }

        var lines: [SpeakerLine] = []
        for (word, speaker) in tagged {
            if let last = lines.last, last.speakerId == speaker {
                lines[lines.count - 1].text += word.text
                lines[lines.count - 1].endTime = word.endTime
            } else {
                lines.append(SpeakerLine(speakerId: speaker, text: word.text, startTime: word.startTime, endTime: word.endTime))
            }
        }

        for index in lines.indices {
            lines[index].text = lines[index].text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        lines.removeAll { $0.text.isEmpty }

        return (lines, embeddings)
    }

    static func speaker(of word: TranscriptionSegment, in segments: [SpeakerSegment]) -> String? {
        func overlap(_ segment: SpeakerSegment) -> TimeInterval {
            min(word.endTime, segment.endTime) - max(word.startTime, segment.startTime)
        }
        guard let best = segments.max(by: { overlap($0) < overlap($1) }), overlap(best) > -1.0 else {
            return nil
        }
        return best.speakerId
    }

    static func dropBleed(_ micWords: [TranscriptionSegment], heardIn otherWords: [TranscriptionSegment]) -> [TranscriptionSegment] {
        func normalized(_ text: String) -> String {
            text.lowercased().filter { $0.isLetter || $0.isNumber }
        }

        var heard: [Int: Set<String>] = [:]
        for word in otherWords {
            heard[Int(word.startTime), default: []].insert(normalized(word.text))
        }

        return micWords.filter { word in
            let key = normalized(word.text)
            let second = Int(word.startTime)
            return key.isEmpty || !(second - 1...second + 1).contains { heard[$0]?.contains(key) == true }
        }
    }
}
