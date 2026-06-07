import SwiftUI
import SwiftData

struct AddServerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name          = ""
    @State private var transportType = TransportType.stdio
    @State private var command       = ""
    @State private var argsText      = ""
    @State private var serverURL     = ""
    @State private var showValidation = false

    private var isValid: Bool {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        if transportType == .stdio {
            return !command.trimmingCharacters(in: .whitespaces).isEmpty
        } else {
            return !serverURL.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    var body: some View {
        VStack(spacing: 0) {

            // ── Header ────────────────────────────────────────────────────
            HStack {
                Text("Add MCP Server")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Divider()

            // ── Form ──────────────────────────────────────────────────────
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {

                    // Name + transport
                    Group {
                        LabeledField(label: "Name") {
                            TextField("e.g. Filesystem", text: $name)
                                .textFieldStyle(.roundedBorder)
                        }
                        validationNote(showValidation && name.isEmpty, "Name is required")

                        LabeledField(label: "Transport") {
                            Picker("", selection: $transportType) {
                                ForEach(TransportType.allCases, id: \.self) {
                                    Text($0.displayName).tag($0)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                    }

                    Divider()

                    // stdio fields
                    if transportType == .stdio {
                        Group {
                            LabeledField(label: "Executable") {
                                TextField("npx", text: $command)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(.body, design: .monospaced))
                            }
                            validationNote(showValidation && command.isEmpty, "Executable is required")

                            LabeledField(label: "Arguments") {
                                TextField(
                                    "-y @modelcontextprotocol/server-filesystem /tmp",
                                    text: $argsText
                                )
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                            }

                            HStack(spacing: 6) {
                                Image(systemName: "info.circle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("Example: executable = **npx** · arguments = **-y @modelcontextprotocol/server-filesystem /Users/you/Desktop**")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                    // SSE fields
                    } else {
                        Group {
                            LabeledField(label: "SSE URL") {
                                TextField("http://localhost:3000/sse", text: $serverURL)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(.body, design: .monospaced))
                            }
                            validationNote(showValidation && serverURL.isEmpty, "URL is required")
                        }
                    }
                }
                .padding(20)
            }

            Divider()

            // ── Add button ────────────────────────────────────────────────
            HStack {
                Spacer()
                Button(action: addServer) {
                    Text("Add Server")
                        .frame(minWidth: 90)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: [])
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Actions

    private func addServer() {
        showValidation = true
        guard isValid else { return }

        let args = argsText
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)

        let server = MCPServer(
            name:          name.trimmingCharacters(in: .whitespaces),
            transportType: transportType,
            command:       command.trimmingCharacters(in: .whitespaces),
            args:          args,
            serverURL:     serverURL.trimmingCharacters(in: .whitespaces)
        )
        context.insert(server)
        try? context.save()
        dismiss()
    }

    // MARK: - Helpers

    @ViewBuilder
    private func validationNote(_ show: Bool, _ message: String) -> some View {
        if show {
            Label(message, systemImage: "exclamationmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.red)
                .transition(.opacity)
        }
    }
}

// Simple two-column label + field layout
struct LabeledField<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.callout)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
            content
        }
    }
}
