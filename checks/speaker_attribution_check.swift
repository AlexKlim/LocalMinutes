// Checks who-said-what attribution and voice matching without the app.
// Run from the repository root:
//
//   swiftc -o /tmp/speaker_check checks/speaker_attribution_check.swift \
//     LocalMinutes/Models/{TranscriptionSegment,SpeakerSegment,SpeakerLine,DiarizationResult}.swift \
//     LocalMinutes/Services/{SpeakerAttribution,VoiceLibrary}.swift && /tmp/speaker_check

import Foundation

func word(_ text: String, _ start: Double, _ duration: Double = 0.3) -> TranscriptionSegment {
    TranscriptionSegment(text: text, startTime: start, duration: duration, confidence: 1)
}

@main
struct SpeakerAttributionCheck {
    static func main() {
        let other = [word("So", 10.0), word(" the", 10.3), word(" plan", 10.6), word(" works.", 10.9),
                     word(" Agreed.", 11.5), word(" Good ", 11.8)]
        let diarization = DiarizationResult(
            segments: [
                SpeakerSegment(speakerId: "A", startTime: 9.9, endTime: 11.3),
                SpeakerSegment(speakerId: "B", startTime: 11.4, endTime: 12.0)
            ],
            speakerEmbeddings: ["A": [1, 0], "B": [0, 1]]
        )

        let mic = [word("Hello", 5.0), word(" everyone. ", 5.3), word(" the", 10.35)]

        let result = SpeakerAttribution.lines(
            micWords: mic, otherWords: other, diarization: diarization,
            knownNames: ["B": "Kenji"], myName: "Me"
        )
        let lines = result.lines.map { "\($0.speakerId): \($0.text)" }
        precondition(lines == ["Me: Hello everyone.", "SPEAKER_1: So the plan works.", "Kenji: Agreed. Good"], "\(lines)")
        precondition(result.embeddings["SPEAKER_1"] == [1, 0] && result.embeddings["Kenji"] == [0, 1], "\(result.embeddings)")

        let segments = [SpeakerSegment(speakerId: "A", startTime: 0, endTime: 1)]
        precondition(SpeakerAttribution.speaker(of: word("x", 1.5), in: segments) == "A")
        precondition(SpeakerAttribution.speaker(of: word("x", 3.0), in: segments) == nil)

        let library: [String: [Float]] = ["Kenji": [1, 0, 0], "Anna": [0, 1, 0]]
        let names = VoiceLibrary.names(
            for: ["s1": [0.9, 0.1, 0], "s2": [0.8, 0.2, 0], "s3": [0, 0, 1]],
            library: library
        )
        precondition(names == ["s1": "Kenji"], "\(names)")
        precondition(VoiceLibrary.distance([1, 0], [1, 0]) < 0.0001)

        print("speaker attribution check passed")
    }
}
