//
//  SettingsView.swift
//  LocalMinutes
//
//  Settings view for API configuration
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var apiKey: String = JiteraBoostConfig.apiKey
    @State private var serverURL: String = JiteraBoostConfig.serverURL
    @State private var showApiKey: Bool = false

    private var normalizedServerURL: String? { JiteraBoostConfig.normalizedServerURL(serverURL) }
    private var hasChanges: Bool {
        apiKey != JiteraBoostConfig.apiKey || normalizedServerURL != JiteraBoostConfig.serverURL
    }
    @AppStorage(JiteraBoostConfig.localOnlyKey) private var localOnly: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings")
                    .font(.title2)
                    .fontWeight(.semibold)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Close")
            }
            .padding(20)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        Toggle(isOn: $localOnly) {
                            HStack(spacing: 8) {
                                Image(systemName: "laptopcomputer")
                                    .font(.system(size: 18))
                                Text("Run everything on this Mac")
                                    .font(.headline)
                            }
                        }
                        .toggleStyle(.switch)

                        Text("Transcription and summaries stay on this Mac using Apple Intelligence. No API key, no network, and no document sync to Jitera.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if localOnly, let reason = LocalSummarizer.unavailableReason {
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 12))
                                Text("Summaries will fail: \(reason)")
                                    .font(.caption)
                            }
                            .foregroundStyle(.orange)
                        }
                    }
                    .padding(20)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(12)

                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 8) {
                            Image("JiteraLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 24, height: 24)

                            Text("JiteraBoost API")
                                .font(.headline)
                        }

                        Text("Connect your Jitera project to enable AI-powered transcription cleanup, summarization, and document sync.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Server URL")
                                .font(.subheadline)
                                .fontWeight(.medium)

                            TextField(JiteraBoostConfig.defaultServerURL, text: $serverURL)
                                .textFieldStyle(.plain)
                                .padding(10)
                                .background(Color(NSColor.textBackgroundColor))
                                .cornerRadius(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                                )

                            HStack(spacing: 4) {
                                Image(systemName: normalizedServerURL == nil ? "exclamationmark.triangle.fill" : "info.circle.fill")
                                    .font(.system(size: 12))
                                Text(normalizedServerURL == nil
                                     ? "Enter a valid http(s) URL"
                                     : "Any OpenAI-compatible base URL. Requests go to <URL>/chat/completions. Leave empty for Jitera.")
                                    .font(.caption)
                            }
                            .foregroundStyle(normalizedServerURL == nil ? .orange : .secondary)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("API Key")
                                .font(.subheadline)
                                .fontWeight(.medium)

                            HStack {
                                if showApiKey {
                                    TextField("Enter your JiteraBoost API key", text: $apiKey)
                                        .textFieldStyle(.plain)
                                } else {
                                    SecureField("Enter your JiteraBoost API key", text: $apiKey)
                                        .textFieldStyle(.plain)
                                }

                                Button {
                                    showApiKey.toggle()
                                } label: {
                                    Image(systemName: showApiKey ? "eye.slash" : "eye")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(showApiKey ? "Hide API key" : "Show API key")
                            }
                            .padding(10)
                            .background(Color(NSColor.textBackgroundColor))
                            .cornerRadius(6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                            )

                            if apiKey.isEmpty {
                                HStack(spacing: 4) {
                                    Image(systemName: "info.circle.fill")
                                        .font(.system(size: 12))
                                    Text("Get your API key from your Jitera project settings")
                                        .font(.caption)
                                }
                                .foregroundStyle(.blue)
                            }
                        }

                        HStack(spacing: 8) {
                            Circle()
                                .fill(apiKey.isEmpty ? Color.gray : Color.green)
                                .frame(width: 8, height: 8)

                            Text(apiKey.isEmpty ? "Not configured" : "Connected")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        HStack {
                            Spacer()

                            Button {
                                saveApiKey()
                            } label: {
                                Text("Save")
                                    .frame(width: 100)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!hasChanges || normalizedServerURL == nil)

                            if hasChanges {
                                Button("Cancel") {
                                    apiKey = JiteraBoostConfig.apiKey
                                    serverURL = JiteraBoostConfig.serverURL
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding(20)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(12)
                    .disabled(localOnly)
                    .opacity(localOnly ? 0.4 : 1)
                }
                .padding(20)
            }
        }
        .frame(width: 600, height: 560)
    }

    private func saveApiKey() {
        guard let normalizedServerURL else { return }
        JiteraBoostConfig.apiKey = apiKey
        JiteraBoostConfig.serverURL = normalizedServerURL
        dismiss()
    }
}
