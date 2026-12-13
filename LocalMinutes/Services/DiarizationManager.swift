//
//  DiarizationManager.swift
//  LocalMinutes
//
//  FluidAudio for speaker diarization
//

import Foundation
import Combine
import FluidAudio

enum DiarizationMode {
    case fluidAudio
    case fluidAudioWithFallback
    case pythonServer
    case pyannoteCloud
}

@MainActor
class DiarizationManager: ObservableObject {
    private var diarizerManager: OfflineDiarizerManager?

    // Diarization runs on the device by default, so the audio never leaves the
    // machine. .pythonServer uses the local pyannote server in
    // PyannoteDiarization/, and .pyannoteCloud calls the hosted pyannote.ai API
    // if you want to compare the results.
    private let mode: DiarizationMode = .fluidAudioWithFallback

    init() {}

    func prepareModels() async throws {
        do {
            let config = OfflineDiarizerConfig()
            let manager = OfflineDiarizerManager(config: config)
            try await manager.prepareModels()
            self.diarizerManager = manager
        } catch {
            throw DiarizationError.modelPreparationFailed(error)
        }
    }

    func diarize(audioURL: URL) async throws -> DiarizationResult {
        switch mode {
        case .pythonServer:
            print("🐍 Using local Python server...")
            return try await diarizePython(audioURL: audioURL)

        case .pyannoteCloud:
            print("☁️ Using pyannote.ai cloud API...")
            return try await diarizePyannoteCloud(audioURL: audioURL)

        case .fluidAudio:
            print("📱 Using FluidAudio (local CoreML)...")
            return try await diarizeFluidAudio(audioURL: audioURL, useFallback: false)

        case .fluidAudioWithFallback:
            print("📱 Using FluidAudio with Python fallback...")
            return try await diarizeFluidAudio(audioURL: audioURL, useFallback: true)
        }
    }

    private func diarizeFluidAudio(audioURL: URL, useFallback: Bool) async throws -> DiarizationResult {
        do {
            if diarizerManager == nil {
                try await prepareModels()
            }
            guard let manager = diarizerManager else {
                throw DiarizationError.managerNotInitialized
            }

            let result = try await manager.process(audioURL)
            print("🎯 FluidAudio: \(result.segments.count) segments, \(Set(result.segments.map { $0.speakerId }).count) speakers")

            let segments = result.segments.map { segment in
                SpeakerSegment(
                    speakerId: segment.speakerId,
                    startTime: TimeInterval(segment.startTimeSeconds),
                    endTime: TimeInterval(segment.endTimeSeconds)
                )
            }
            return DiarizationResult(segments: segments, speakerEmbeddings: result.speakerDatabase ?? [:])
        } catch {
            guard useFallback else { throw DiarizationError.processingFailed(error) }
            print("⚠️ FluidAudio failed, trying the local pyannote server: \(error.localizedDescription)")
            return try await diarizePython(audioURL: audioURL)
        }
    }

    private func diarizePython(audioURL: URL) async throws -> DiarizationResult {
        let service = PyannoteDiarizationService.shared

        guard await service.isServerAvailable() else {
            print("  ❌ Python server is not available")
            throw PyannoteDiarizationError.serverNotAvailable
        }

        let pythonResult = try await service.diarize(audioPath: audioURL.path)

        print("  ✅ Diarization completed!")
        print("  Number of speakers: \(pythonResult.numSpeakers)")
        print("  Total segments: \(pythonResult.segments.count)")

        var speakerCounts: [String: Int] = [:]
        var speakerDurations: [String: TimeInterval] = [:]
        for segment in pythonResult.segments {
            speakerCounts[segment.speaker, default: 0] += 1
            speakerDurations[segment.speaker, default: 0] += TimeInterval(segment.end - segment.start)
        }

        let segments = pythonResult.segments.map { segment in
            SpeakerSegment(
                speakerId: segment.speaker,
                startTime: TimeInterval(segment.start),
                endTime: TimeInterval(segment.end)
            )
        }

        return DiarizationResult(segments: segments)
    }

    private func diarizePyannoteCloud(audioURL: URL) async throws -> DiarizationResult {
        let service = PyannoteCloudService.shared

        guard service.isConfigured else {
            print("  ❌ Pyannote.ai API key not configured")
            throw PyannoteCloudError.apiKeyNotConfigured
        }

        let result = try await service.diarize(audioURL: audioURL)

        print("  ✅ Cloud diarization completed!")
        print("  Number of speakers: \(result.numSpeakers)")
        print("  Total segments: \(result.segments.count)")

        let segments = result.segments.map { segment in
            SpeakerSegment(
                speakerId: segment.speaker,
                startTime: TimeInterval(segment.start),
                endTime: TimeInterval(segment.end)
            )
        }

        return DiarizationResult(segments: segments)
    }
}
