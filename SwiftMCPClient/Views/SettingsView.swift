import SwiftUI

struct SettingsView: View {
    @State private var apiKey = ""
    @State private var showKey = false
    @State private var didSave = false

    @AppStorage("selectedModel") private var selectedModelId = ClaudeModel.default.id

    private let keychain = KeychainHelper.shared

    private var selectedModel: ClaudeModel { ClaudeModel.find(selectedModelId) }

    var body: some View {
        Form {
            Section {
                HStack {
                    Group {
                        if showKey {
                            TextField("sk-ant-…", text: $apiKey)
                        } else {
                            SecureField("sk-ant-…", text: $apiKey)
                        }
                    }
                    .font(.system(.body, design: .monospaced))

                    Button {
                        showKey.toggle()
                    } label: {
                        Image(systemName: showKey ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                HStack {
                    Button("Save Key") {
                        keychain.saveAPIKey(apiKey)
                        withAnimation { didSave = true }
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            withAnimation { didSave = false }
                        }
                    }
                    .disabled(apiKey.isEmpty)

                    if didSave {
                        Label("Saved", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.callout)
                            .transition(.opacity.combined(with: .scale))
                    }

                    Spacer()

                    Button("Clear", role: .destructive) {
                        keychain.deleteAPIKey()
                        apiKey = ""
                    }
                    .disabled(!keychain.hasAPIKey)
                }
            } header: {
                Text("Anthropic API Key")
            } footer: {
                Text("Stored securely in the macOS Keychain. Get a key at console.anthropic.com.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Model", selection: $selectedModelId) {
                    ForEach(ClaudeModel.all) { model in
                        Text(model.displayName).tag(model.id)
                    }
                }
                .pickerStyle(.menu)

                LabeledContent("Context Window", value: selectedModel.contextWindowLabel + " tokens")
                LabeledContent("Input price",    value: String(format: "$%.2f / 1M tokens", selectedModel.inputPricePerMToken))
                LabeledContent("Output price",   value: String(format: "$%.2f / 1M tokens", selectedModel.outputPricePerMToken))
                LabeledContent("Max Tokens",     value: "4,096")
                LabeledContent("MCP Protocol",   value: "2024-11-05")
            } header: {
                Text("Model")
            } footer: {
                Text("Changes take effect on the next message you send. Pricing shown is per 1 million tokens.")
                    .foregroundStyle(.secondary)
            }

            Section("About") {
                LabeledContent("Version", value: "1.0 (Phase 1)")
                LabeledContent("Phase 2", value: "MCP server integration")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, alignment: .top)
        .onAppear {
            apiKey = keychain.getAPIKey() ?? ""
        }
    }
}
