//
//  ScreenCaptureAudioManager.swift
//  LocalMinutes
//
//  ScreenCaptureKit-based audio recording with microphone
//

import Foundation
@preconcurrency import ScreenCaptureKit
import AVFoundation
import Combine

@MainActor
class ScreenCaptureAudioManager: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var recordingDuration: TimeInterval = 0
    @Published var errorMessage: String?
    @Published var lastRecordingURL: URL?

    private var stream: SCStream?
    private var systemAssetWriter: AVAssetWriter?
    private var systemAssetWriterInput: AVAssetWriterInput?
    private var microphoneAssetWriter: AVAssetWriter?
    private var microphoneAssetWriterInput: AVAssetWriterInput?
    private var currentFileURL: URL?
    private var systemAudioURL: URL?
    private var microphoneAudioURL: URL?
    private var recordingStartTime: Date?
    private var timer: Timer?
    private var systemStartTime: CMTime?
    private var microphoneStartTime: CMTime?

    func getRecordingsDirectoryPath() -> String? {
        return try? getRecordingsDirectory().path
    }

    func startRecording() async {
        guard !isRecording else { return }

        do {
            let recordingsURL = try getRecordingsDirectory()
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let dateString = dateFormatter.string(from: Date())
            let fileName = "Meeting_\(dateString).m4a"
            let fileURL = recordingsURL.appendingPathComponent(fileName)
            let systemFileName = "Meeting_\(dateString)_system.caf"
            let micFileName = "Meeting_\(dateString)_mic.caf"
            let systemURL = recordingsURL.appendingPathComponent(systemFileName)
            let micURL = recordingsURL.appendingPathComponent(micFileName)
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)

            guard let display = content.displays.first else {
                throw NSError(domain: "ScreenCaptureAudioManager", code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "No display found"])
            }

            let filter = SCContentFilter(display: display, excludingWindows: [])

            let streamConfig = SCStreamConfiguration()
            streamConfig.capturesAudio = true
            streamConfig.captureMicrophone = true
            streamConfig.sampleRate = 48000
            streamConfig.channelCount = 2
            streamConfig.queueDepth = 8
            streamConfig.width = 100
            streamConfig.height = 100
            streamConfig.minimumFrameInterval = CMTime(value: 1, timescale: 1)

            stream = SCStream(filter: filter, configuration: streamConfig, delegate: self)
            guard let stream = stream else {
                throw NSError(domain: "ScreenCaptureAudioManager", code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "Failed to create stream"])
            }

            let audioQueue = DispatchQueue(label: "com.jitera.localminutes.audio", qos: .userInitiated)
            try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: audioQueue)

            let micQueue = DispatchQueue(label: "com.jitera.localminutes.microphone", qos: .userInitiated)
            try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: micQueue)

            let videoQueue = DispatchQueue(label: "com.jitera.localminutes.video", qos: .userInitiated)
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: videoQueue)

            currentFileURL = fileURL
            systemAudioURL = systemURL
            microphoneAudioURL = micURL

            if FileManager.default.fileExists(atPath: systemURL.path) {
                try FileManager.default.removeItem(at: systemURL)
            }
            if FileManager.default.fileExists(atPath: micURL.path) {
                try FileManager.default.removeItem(at: micURL)
            }

            systemAssetWriter = try AVAssetWriter(outputURL: systemURL, fileType: .caf)
            microphoneAssetWriter = try AVAssetWriter(outputURL: micURL, fileType: .caf)

            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 48000.0,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]

            systemAssetWriterInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            systemAssetWriterInput?.expectsMediaDataInRealTime = true

            let micAudioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 48000.0,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]

            microphoneAssetWriterInput = AVAssetWriterInput(mediaType: .audio, outputSettings: micAudioSettings)
            microphoneAssetWriterInput?.expectsMediaDataInRealTime = true

            if let input = systemAssetWriterInput, systemAssetWriter?.canAdd(input) == true {
                systemAssetWriter?.add(input)
            }
            if let input = microphoneAssetWriterInput, microphoneAssetWriter?.canAdd(input) == true {
                microphoneAssetWriter?.add(input)
            }

            systemAssetWriter?.startWriting()
            microphoneAssetWriter?.startWriting()

            systemStartTime = nil
            microphoneStartTime = nil

            try await stream.startCapture()

            isRecording = true
            recordingStartTime = Date()
            startTimer()
            errorMessage = nil

        } catch {
            errorMessage = "Failed to start recording: \(error.localizedDescription)"
            cleanup()
        }
    }

    func stopRecording() async {
        guard isRecording else { return }

        if let stream = stream {
            try? await stream.stopCapture()
        }

        systemAssetWriterInput?.markAsFinished()
        microphoneAssetWriterInput?.markAsFinished()

        await systemAssetWriter?.finishWriting()
        await microphoneAssetWriter?.finishWriting()

        systemAssetWriter = nil
        systemAssetWriterInput = nil
        microphoneAssetWriter = nil
        microphoneAssetWriterInput = nil
        stream = nil
        isRecording = false

        stopTimer()
        recordingDuration = 0

        guard let systemURL = systemAudioURL,
              let micURL = microphoneAudioURL,
              let outputURL = currentFileURL else { return }

        let channels = [
            (url: systemURL, start: systemStartTime, name: "system"),
            (url: micURL, start: microphoneStartTime, name: "mic")
        ]
        let reference = channels.compactMap(\.start).min() ?? .zero
        let inputs = channels.compactMap { channel in
            channel.start.map { ChannelInput(url: channel.url, offset: $0 - reference, name: channel.name) }
        }

        do {
            try await exportM4A(inputs, to: outputURL)
            for input in inputs {
                try await exportM4A([input], to: outputURL.channelFile(input.name))
            }

            try? FileManager.default.removeItem(at: systemURL)
            try? FileManager.default.removeItem(at: micURL)

            lastRecordingURL = outputURL
        } catch {
            errorMessage = "Failed to merge audio: \(error.localizedDescription)"
            lastRecordingURL = systemURL
        }
    }

    private func getRecordingsDirectory() throws -> URL {
        let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "LocalMinutes"
        let appDirectory = appSupportURL.appendingPathComponent(appName)
        let recordingsPath = appDirectory.appendingPathComponent("Recordings")

        if !FileManager.default.fileExists(atPath: recordingsPath.path) {
            try FileManager.default.createDirectory(at: recordingsPath, withIntermediateDirectories: true)
        }

        return recordingsPath
    }

    private struct ChannelInput {
        let url: URL
        let offset: CMTime
        let name: String
    }

    private func exportM4A(_ inputs: [ChannelInput], to outputURL: URL) async throws {
        guard !inputs.isEmpty else {
            throw NSError(domain: "ScreenCaptureAudioManager", code: -1,
                         userInfo: [NSLocalizedDescriptionKey: "No audio was captured"])
        }

        let composition = AVMutableComposition()

        for input in inputs {
            let asset = AVURLAsset(url: input.url)
            guard let sourceTrack = try await asset.loadTracks(withMediaType: .audio).first,
                  let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw NSError(domain: "ScreenCaptureAudioManager", code: -1,
                             userInfo: [NSLocalizedDescriptionKey: "No audio track in \(input.url.lastPathComponent)"])
            }
            let duration = try await asset.load(.duration)
            try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceTrack, at: input.offset)
        }

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "ScreenCaptureAudioManager", code: -1,
                         userInfo: [NSLocalizedDescriptionKey: "Failed to create export session"])
        }

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        try await exportSession.export(to: outputURL, as: .m4a)
    }

    private func cleanup() {
        stream = nil
        systemAssetWriter = nil
        systemAssetWriterInput = nil
        microphoneAssetWriter = nil
        microphoneAssetWriterInput = nil
        systemStartTime = nil
        microphoneStartTime = nil
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, let startTime = self.recordingStartTime else { return }
                self.recordingDuration = Date().timeIntervalSince(startTime)
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        recordingStartTime = nil
    }
}

// MARK: - SCStreamDelegate

extension ScreenCaptureAudioManager: SCStreamDelegate {
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            self.errorMessage = "Stream error: \(error.localizedDescription)"
            self.isRecording = false
            self.stopTimer()
        }
    }
}

// MARK: - SCStreamOutput

extension ScreenCaptureAudioManager: SCStreamOutput {
    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard outputType == .audio || outputType == .microphone else { return }

        let isSystemAudio = (outputType == .audio)
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        
        Task { @MainActor in
            guard self.isRecording else { return }

            let writerInput = isSystemAudio ? self.systemAssetWriterInput : self.microphoneAssetWriterInput
            let writer = isSystemAudio ? self.systemAssetWriter : self.microphoneAssetWriter
            let startTime = isSystemAudio ? self.systemStartTime : self.microphoneStartTime

            guard let input = writerInput, let assetWriter = writer else { return }

            if startTime == nil {
                assetWriter.startSession(atSourceTime: presentationTime)

                if isSystemAudio {
                    self.systemStartTime = presentationTime
                } else {
                    self.microphoneStartTime = presentationTime
                }
            }

            if input.isReadyForMoreMediaData {
                input.append(sampleBuffer)
            }
        }
    }
}

extension URL {
    func channelFile(_ channel: String) -> URL {
        deletingLastPathComponent()
            .appendingPathComponent("\(deletingPathExtension().lastPathComponent)_\(channel).m4a")
    }
}
