import SwiftUI

struct MessageBubble: View {
    let text: String
    let isUser: Bool
    var isStreaming: Bool = false
    var tokenMetrics: TokenMetrics? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            if isUser { Spacer(minLength: 80) }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {

                // ── Bubble ────────────────────────────────────────────────
                Group {
                    if text.isEmpty && isStreaming {
                        // Blinking cursor while waiting for first token
                        Text("▋")
                            .opacity(0.6)
                    } else {
                        Text(text)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(isUser ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
                .foregroundStyle(isUser ? .white : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                // ── Streaming indicator ────────────────────────────────────
                if isStreaming && !text.isEmpty {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.55)
                        Text("Generating…")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                // ── Token metrics — assistant messages only, after streaming ──
                if !isUser, !isStreaming, let m = tokenMetrics {
                    HStack(spacing: 10) {
                        Label("\(m.inputTokens) in", systemImage: "arrow.down.circle")
                        Label("\(m.outputTokens) out", systemImage: "arrow.up.circle")
                        Text(m.formattedCost)
                            .monospacedDigit()
                    }
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 1)
                }
            }

            if !isUser { Spacer(minLength: 80) }
        }
    }
}
