//
//  TranscriptionManager.swift
//  LocalMinutes
//
//  Apple Speech Framework for transcription
//

import Foundation
import Combine
import Speech
import AVFoundation

@MainActor
class TranscriptionManager: ObservableObject {
    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    @available(macOS 26.0, *)
    func transcribe(audioURL: URL, language: String? = nil) async throws -> TranscriptionResult {

        // TODO: uses device language. Need to adjust to use AI(?) recognize the main language
        // or add switcher - language selection
        let locale: Locale
        if let language = language {
            let candidateLocale = Locale(identifier: language)
            let bcp47 = candidateLocale.identifier(.bcp47)
            locale = Locale(components: Locale.Components(identifier: bcp47))
        } else {
            locale = Locale.current
        }

        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: [.audioTimeRange]
        )

        try await ensureModel(transcriber: transcriber, locale: locale)

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let audioFile = try AVAudioFile(forReading: audioURL)

        var fullText = ""
        var segments: [TranscriptionSegment] = []

        let resultsTask = Task {
            for try await result in transcriber.results {
                if result.isFinal {
                    let text = String(result.text.characters)
                    fullText += text + " "
                    segments += words(from: result)
                }
            }
        }

        let _ = try await analyzer.analyzeSequence(from: audioFile)
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await resultsTask.value

        return TranscriptionResult(
            fullText: fullText.trimmingCharacters(in: .whitespaces),
            segments: segments
        )
    }

    @available(macOS 26.0, *)
    private func words(from result: SpeechTranscriber.Result) -> [TranscriptionSegment] {
        var words: [TranscriptionSegment] = []
        var leading = ""

        for run in result.text.runs {
            let text = String(result.text[run.range].characters)

            if let timeRange = run.audioTimeRange {
                words.append(TranscriptionSegment(
                    text: leading + text,
                    startTime: CMTimeGetSeconds(timeRange.start),
                    duration: CMTimeGetSeconds(timeRange.duration),
                    confidence: 1.0
                ))
                leading = ""
            } else if !words.isEmpty {
                words[words.count - 1].text += text
            } else {
                leading += text
            }
        }

        if !words.isEmpty {
            words[words.count - 1].text += " "
        }
        return words
    }

    // MARK: - Language Model Management

    @available(macOS 26.0, *)
    private func ensureModel(transcriber: SpeechTranscriber, locale: Locale) async throws {
        let supportedLocales = await SpeechTranscriber.supportedLocales
        let localeBcp47 = locale.identifier(.bcp47)
        let isSupported = supportedLocales.map { $0.identifier(.bcp47) }.contains(localeBcp47)

        guard isSupported else {
            print("⚠️ Locale \(localeBcp47) is not supported")
            print("💡 All supported locales:")
            for locale in supportedLocales {
                print("   - \(locale.identifier(.bcp47))")
            }
            throw TranscriptionError.languageNotSupported(locale.identifier)
        }

        if await isInstalled(locale: locale) {
            print("✅ Language model for \(localeBcp47) is already installed")
            return
        }

        try await downloadIfNeeded(for: transcriber)
    }

    @available(macOS 26.0, *)
    private func isInstalled(locale: Locale) async -> Bool {
        let installed = await SpeechTranscriber.installedLocales
        let localeBcp47 = locale.identifier(.bcp47)
        return installed.map { $0.identifier(.bcp47) }.contains(localeBcp47)
    }

    @available(macOS 26.0, *)
    private func downloadIfNeeded(for module: SpeechTranscriber) async throws {
        if let downloader = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await downloader.downloadAndInstall()
        }
    }
}
