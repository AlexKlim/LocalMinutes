//
//  TranscriptView.swift
//  LocalMinutes
//
//  Created by Alex K on 11/14/25.
//

import SwiftUI

struct TranscriptView: View {
    let lines: [SpeakerLine]
    let speakerCount: Int    
    let onRename: ((String, String) -> Void)?

    init(transcript: ProcessedTranscript, onRename: ((String, String) -> Void)? = nil) {
        self.lines = transcript.lines
        self.speakerCount = transcript.speakerCount
        self.onRename = onRename
    }

    init(lines: [SpeakerLine], speakerCount: Int, onRename: ((String, String) -> Void)? = nil) {
        self.lines = lines
        self.speakerCount = speakerCount
        self.onRename = onRename
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.1))
                        .frame(width: 32, height: 32)

                    Image(systemName: "person.2.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.accentColor)
                }

                Text("\(speakerCount) speaker\(speakerCount == 1 ? "" : "s") detected")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 16) {
                ForEach(lines) { line in
                    TranscriptLineView(line: line, onRename: onRename.map { rename in
                        { newName in rename(line.speakerId, newName) }
                    })
                }
            }
        }
    }
}
