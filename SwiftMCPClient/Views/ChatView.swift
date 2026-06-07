import SwiftUI

struct ChatView: View {
    @ObservedObject var viewModel: ChatViewModel
    @FocusState private var inputFocused: Bool

    // MARK: - Context Bar Color

    private var contextBarColor: Color {
        switch viewModel.contextWindowUsagePercent {
        case 0.8...: return .red
        case 0.5...: return .orange
        default:     return .blue
        }
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {

            // ── Context Window Bar ────────────────────────────────────────
            if viewModel.totalSessionTokens > 0 {
                ContextWindowBar(
                    usagePercent:       viewModel.contextWindowUsagePercent,
                    totalTokens:        viewModel.totalSessionTokens,
                    contextWindowLabel: viewModel.contextWindowLabel,
                    sessionCost:        viewModel.formattedSessionCost,
                    barColor:           contextBarColor
                )
            }

            // ── Message List ──────────────────────────────────────────────
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 16) {
                        if viewModel.messages.isEmpty {
                            WelcomePlaceholder()
                        }
                        ForEach(viewModel.messages) { message in
                            MessageRow(message: message)
                                .id(message.id)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                }
                .onChange(of: viewModel.messages.count) {
                    if let last = viewModel.messages.last {
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            // ── Error Banner ──────────────────────────────────────────────
            if let error = viewModel.errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                    Text(error)
                        .font(.callout)
                    Spacer()
                    Button("Dismiss") { viewModel.errorMessage = nil }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(.yellow.opacity(0.08))
            }

            Divider()

            // ── Input Bar ─────────────────────────────────────────────────
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Message…", text: $viewModel.inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .focused($inputFocused)
                    .lineLimit(1...10)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                    .onSubmit {
                        Task { await viewModel.send() }
                    }

                Button {
                    Task { await viewModel.send() }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(
                            viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? AnyShapeStyle(.secondary)
                            : AnyShapeStyle(.blue)
                        )
                }
                .buttonStyle(.plain)
                .disabled(
                    viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || viewModel.isLoading
                )
                .keyboardShortcut(.return, modifiers: .command)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .navigationTitle("Claude + MCP")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    viewModel.clear()
                } label: {
                    Label("Clear Chat", systemImage: "trash")
                }
                .disabled(viewModel.messages.isEmpty)
            }
            ToolbarItem(placement: .status) {
                if let status = viewModel.serverStatusMessage {
                    HStack(spacing: 5) {
                        Circle().fill(Color.green).frame(width: 6, height: 6)
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    HStack(spacing: 5) {
                        Circle().fill(Color.gray.opacity(0.5)).frame(width: 6, height: 6)
                        Text("\(viewModel.tools.count) tools · no MCP server")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .onAppear { inputFocused = true }
    }
}

// MARK: - Context Window Bar

private struct ContextWindowBar: View {
    let usagePercent: Double
    let totalTokens: Int
    let contextWindowLabel: String
    let sessionCost: String
    let barColor: Color

    private var tokensFormatted: String {
        if totalTokens >= 1_000 {
            return String(format: "%.1fK", Double(totalTokens) / 1_000)
        }
        return "\(totalTokens)"
    }

    var body: some View {
        VStack(spacing: 5) {
            // Label row
            HStack {
                Text("Context")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(tokensFormatted) / \(contextWindowLabel) tokens")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.primary.opacity(0.08))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(barColor)
                        .frame(width: max(4, geo.size.width * usagePercent))
                        .animation(.easeInOut(duration: 0.3), value: usagePercent)
                }
            }
            .frame(height: 4)

            // Cost + warning row
            HStack {
                Text("Session cost: \(sessionCost)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                if usagePercent > 0.8 {
                    Label("High context usage", systemImage: "exclamationmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.03))
    }
}

// MARK: - Welcome Placeholder

struct WelcomePlaceholder: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "cpu")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("SwiftMCP Client")
                .font(.title2)
                .fontWeight(.semibold)
            Text("Chat with Claude and watch tool calls happen in real time.\nConnect an MCP server in the sidebar to give Claude real tools.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 80)
    }
}

// MARK: - Message Row

struct MessageRow: View {
    let message: ChatMessage

    var body: some View {
        switch message.kind {
        case .userText(let text):
            MessageBubble(text: text, isUser: true)

        case .assistantText(let text, let isStreaming):
            MessageBubble(
                text:         text,
                isUser:       false,
                isStreaming:  isStreaming,
                tokenMetrics: message.tokenMetrics
            )

        case .toolCall(let toolUseId, let name, let inputJSON, let isLoading):
            ToolCallCard(toolUseId: toolUseId, name: name, inputJSON: inputJSON, isLoading: isLoading)

        case .toolResult(_, let content):
            ToolResultCard(content: content)

        case .errorMessage(let msg):
            Text(msg)
                .foregroundStyle(.red)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}
