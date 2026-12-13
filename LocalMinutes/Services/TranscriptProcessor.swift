//
//  TranscriptProcessor.swift
//  LocalMinutes
//
//  Combines transcription and diarization results
//

import Foundation
import Combine

@MainActor
class TranscriptProcessor: ObservableObject {
    private let transcriptionManager = TranscriptionManager()
    private let diarizationManager = DiarizationManager()
    private let localSummarizer = LocalSummarizer()

    private var transcriptCleaner: JiteraTranscriptCleaner? {
        JiteraBoostConfig.isConfigured ? JiteraTranscriptCleaner(apiKey: JiteraBoostConfig.apiKey) : nil
    }
    private var summarizer: JiteraSummarizer? {
        JiteraBoostConfig.isConfigured ? JiteraSummarizer(apiKey: JiteraBoostConfig.apiKey) : nil
    }
    private var documentSync: JiteraDocumentSync? {
        JiteraBoostConfig.isConfigured ? JiteraDocumentSync(apiKey: JiteraBoostConfig.apiKey) : nil
    }

    @available(macOS 26.0, *)
    func processAudio(url: URL) async throws -> ProcessedTranscript {
        let authorized = await transcriptionManager.requestAuthorization()
        guard authorized else {
            throw TranscriptionError.authorizationDenied
        }

        let mergedTranscript = try await transcribeWithSpeakers(url: url)

        guard let cleaner = transcriptCleaner else { return mergedTranscript }

        var transcript = mergedTranscript
        do {
            let cleanedLines = try await cleaner.cleanupTranscription(mergedTranscript.lines)
            transcript.cleanedLines = cleanedLines
            transcript.cleanedFullText = cleanedLines.map { $0.text }.joined(separator: " ")
        } catch {
            transcript.cleanupError = error.localizedDescription
        }
        return transcript
    }

    func generateSummary(for transcript: ProcessedTranscript) async throws -> String {
        if let summarizer {
            do {
                return try await summarizer.generateSummary(from: transcript).markdown
            } catch {
                print("⚠️ JiteraBoost summary failed, falling back on-device: \(error.localizedDescription)")
            }
        }

        do {
            return try await localSummarizer.generateSummary(from: transcript).markdown
        } catch {
            print("❌ Failed to generate summary: \(error.localizedDescription)")
            throw error
        }
    }

    func syncToJitera(
        name: String,
        date: Date,
        summary: String,
        transcript: ProcessedTranscript,
        onProgress: ((String) -> Void)? = nil
    ) async throws -> JiteraDocumentSync.SyncResult {
        guard let documentSync = documentSync else {
            throw TranscriptionError.processingFailed
        }

        let transcriptToSync = transcript.cleanedLines ?? transcript.lines

        do {
            let result = try await documentSync.syncRecording(
                name: name,
                date: date,
                summary: summary,
                cleanedTranscript: transcriptToSync,
                onProgress: onProgress
            )
            return result
        } catch {
            throw error
        }
    }
    
    @available(macOS 26.0, *)
    private func transcribeWithSpeakers(url: URL) async throws -> ProcessedTranscript {
        let micURL = url.channelFile("mic")
        let systemURL = url.channelFile("system")
        let hasTracks = FileManager.default.fileExists(atPath: micURL.path)
            && FileManager.default.fileExists(atPath: systemURL.path)

        let othersURL = hasTracks ? systemURL : url
        async let diarizationTask = diarizationManager.diarize(audioURL: othersURL)

        let micWords = hasTracks ? try await transcriptionManager.transcribe(audioURL: micURL).segments : []
        let otherWords = try await transcriptionManager.transcribe(audioURL: othersURL).segments
        let diarization = try await diarizationTask

        let result = SpeakerAttribution.lines(
            micWords: micWords,
            otherWords: otherWords,
            diarization: diarization,
            knownNames: VoiceLibrary.names(for: diarization.speakerEmbeddings),
            myName: VoiceLibrary.myName
        )
        print("🔍 \(micWords.count) mic words, \(otherWords.count) other words, \(diarization.speakerCount) diarized speakers -> \(result.lines.count) lines")

        return ProcessedTranscript(
            lines: result.lines,
            fullText: result.lines.map(\.text).joined(separator: " "),
            speakerCount: Set(result.lines.map(\.speakerId)).count,
            speakerEmbeddings: result.embeddings
        )
    }
}
