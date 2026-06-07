import Foundation

// MARK: - Claude Model Catalog

struct ClaudeModel: Identifiable, Hashable {
    let id: String
    let displayName: String
    /// Context window in tokens.
    let contextWindow: Int
    /// Price in USD per 1 million input tokens.
    let inputPricePerMToken: Double
    /// Price in USD per 1 million output tokens.
    let outputPricePerMToken: Double

    /// Human-readable context window size, e.g. "1M" or "200K".
    var contextWindowLabel: String {
        contextWindow >= 1_000_000 ? "1M" : "200K"
    }

    // ── Supported models (ordered newest → oldest) ───────────────────────────
    static let all: [ClaudeModel] = [
        ClaudeModel(id: "claude-opus-4-8",   displayName: "Claude Opus 4.8",   contextWindow: 1_000_000, inputPricePerMToken: 5.00, outputPricePerMToken: 25.00),
        ClaudeModel(id: "claude-opus-4-7",   displayName: "Claude Opus 4.7",   contextWindow: 1_000_000, inputPricePerMToken: 5.00, outputPricePerMToken: 25.00),
        ClaudeModel(id: "claude-opus-4-6",   displayName: "Claude Opus 4.6",   contextWindow: 1_000_000, inputPricePerMToken: 5.00, outputPricePerMToken: 25.00),
        ClaudeModel(id: "claude-sonnet-4-6", displayName: "Claude Sonnet 4.6", contextWindow: 1_000_000, inputPricePerMToken: 3.00, outputPricePerMToken: 15.00),
        ClaudeModel(id: "claude-haiku-4-5",  displayName: "Claude Haiku 4.5",  contextWindow: 200_000,   inputPricePerMToken: 1.00, outputPricePerMToken:  5.00),
    ]

    static let `default` = all.first(where: { $0.id == "claude-sonnet-4-6" })!

    /// Look up a model by ID, falling back to the default if not found.
    static func find(_ id: String) -> ClaudeModel {
        all.first(where: { $0.id == id }) ?? .default
    }
}

// MARK: - Token Metrics

struct TokenMetrics {
    let inputTokens: Int
    let outputTokens: Int
    /// Per-token pricing stored at creation time so cost is always accurate
    /// even if the user later changes the selected model in Settings.
    let inputPricePerMToken: Double
    let outputPricePerMToken: Double

    init(inputTokens: Int, outputTokens: Int, model: ClaudeModel = .default) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.inputPricePerMToken = model.inputPricePerMToken
        self.outputPricePerMToken = model.outputPricePerMToken
    }

    var totalTokens: Int { inputTokens + outputTokens }

    var estimatedCost: Double {
        Double(inputTokens)  * inputPricePerMToken  / 1_000_000
        + Double(outputTokens) * outputPricePerMToken / 1_000_000
    }

    var formattedCost: String {
        if estimatedCost == 0      { return "$0.0000" }
        if estimatedCost < 0.0001  { return "<$0.0001" }
        return String(format: "$%.4f", estimatedCost)
    }
}

// MARK: - Message Kind

enum ChatMessageKind {
    case userText(String)
    case assistantText(String, isStreaming: Bool)
    case toolCall(toolUseId: String, name: String, inputJSON: String, isLoading: Bool)
    case toolResult(toolUseId: String, content: String)
    case errorMessage(String)
}

// MARK: - ChatMessage

struct ChatMessage: Identifiable {
    let id: UUID
    var kind: ChatMessageKind
    let createdAt: Date
    /// Populated after each complete Claude API response — nil for user/tool messages.
    var tokenMetrics: TokenMetrics?

    init(id: UUID = UUID(), kind: ChatMessageKind, tokenMetrics: TokenMetrics? = nil) {
        self.id = id
        self.kind = kind
        self.createdAt = Date()
        self.tokenMetrics = tokenMetrics
    }
}
