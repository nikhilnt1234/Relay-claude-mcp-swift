import SwiftUI

// MARK: - Tool Call Card

struct ToolCallCard: View {
    let toolUseId: String
    let name: String
    let inputJSON: String
    let isLoading: Bool

    @State private var isExpanded = true

    private var hasInput: Bool {
        !inputJSON.isEmpty && inputJSON != "{}" && inputJSON != "null"
    }

    /// Rough estimate: 1 token ≈ 4 bytes of UTF-8.
    private var estimatedInputTokens: Int {
        max(1, inputJSON.utf8.count / 4)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // ── Header ────────────────────────────────────────────────────
            Button {
                guard hasInput else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "function")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.orange)

                    Text(name)
                        .font(.system(.callout, design: .monospaced, weight: .semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.65)
                            .tint(.orange)
                    } else {
                        // Token estimate badge
                        Text("~\(estimatedInputTokens) tok")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.12))
                            .clipShape(Capsule())

                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.caption)
                    }

                    if hasInput {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .buttonStyle(.plain)

            // ── Input JSON ────────────────────────────────────────────────
            if isExpanded && hasInput {
                Divider()
                    .opacity(0.5)
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(inputJSON)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
            }
        }
        .background(Color.orange.opacity(0.06))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .frame(maxWidth: 540, alignment: .leading)
    }
}

// MARK: - Tool Result Card

struct ToolResultCard: View {
    let content: String

    @State private var isExpanded = true

    /// Rough estimate: 1 token ≈ 4 bytes of UTF-8.
    private var estimatedTokens: Int {
        max(1, content.utf8.count / 4)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // ── Header ────────────────────────────────────────────────────
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.system(size: 11))
                        .foregroundStyle(.green)
                    Text("Result")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    // Token estimate badge
                    Text("~\(estimatedTokens) tok")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.10))
                        .clipShape(Capsule())

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .opacity(0.5)
                Text(content)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.primary.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.green.opacity(0.05))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.green.opacity(0.2), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .frame(maxWidth: 540, alignment: .leading)
    }
}
