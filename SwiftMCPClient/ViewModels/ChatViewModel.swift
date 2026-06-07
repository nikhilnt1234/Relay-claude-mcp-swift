import Foundation
import SwiftUI

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var serverStatusMessage: String?

    var tools: [Tool] = Tool.testTools
    var connectedServer: MCPServer?

    private var apiMessages: [[String: Any]] = []

    /// Max characters returned from a single tool call.
    /// Prevents huge directory listings from exploding context / UI.
    private let maxToolResultLength = 8_000

    // MARK: - Selected Model (reads UserDefaults so it stays in sync with Settings)

    var selectedModel: ClaudeModel {
        ClaudeModel.find(UserDefaults.standard.string(forKey: "selectedModel") ?? ClaudeModel.default.id)
    }

    // MARK: - Session Analytics

    var totalSessionTokens: Int {
        messages.compactMap { $0.tokenMetrics?.totalTokens }.reduce(0, +)
    }

    var totalSessionCost: Double {
        messages.compactMap { $0.tokenMetrics?.estimatedCost }.reduce(0, +)
    }

    /// 0.0 – 1.0 fraction of the selected model's context window used this session.
    var contextWindowUsagePercent: Double {
        min(1.0, Double(totalSessionTokens) / Double(selectedModel.contextWindow))
    }

    /// Human-readable label for the selected model's context window, e.g. "1M" or "200K".
    var contextWindowLabel: String { selectedModel.contextWindowLabel }

    var formattedSessionCost: String {
        if totalSessionCost == 0     { return "$0.0000" }
        if totalSessionCost < 0.0001 { return "<$0.0001" }
        return String(format: "$%.4f", totalSessionCost)
    }

    // MARK: - Public

    func send() async {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isLoading else { return }
        inputText = ""
        errorMessage = nil

        messages.append(ChatMessage(kind: .userText(text)))
        apiMessages.append(["role": "user", "content": text])

        isLoading = true
        await runAgentLoop()
        isLoading = false
    }

    func clear() {
        messages    = []
        apiMessages = []
        errorMessage = nil
    }

    // MARK: - Agent Loop

    private func runAgentLoop() async {
        var continueLoop = true

        while continueLoop {
            continueLoop = false

            let streamId = UUID()
            messages.append(ChatMessage(id: streamId, kind: .assistantText("", isStreaming: true)))

            struct BlockInfo {
                var toolId: String
                var toolName: String
                var inputAccumulator: String = ""
            }
            var blockMap:     [Int: BlockInfo]                             = [:]
            var pendingTools: [(id: String, name: String, inputJSON: String)] = []
            var textAccum    = ""
            var stopReason   = "end_turn"
            var inputTokens  = 0
            var outputTokens = 0

            do {
                let stream = await ClaudeService.shared.stream(
                    messages: apiMessages,
                    tools:    tools
                )

                for try await event in stream {
                    switch event {

                    case .messageStart(let inTok):
                        inputTokens = inTok

                    case .contentBlockStart(let index, let type, let toolId, let toolName):
                        if type == "tool_use", let tid = toolId, let tname = toolName {
                            blockMap[index] = BlockInfo(toolId: tid, toolName: tname)
                        }

                    case .contentBlockDelta(let index, let deltaType, let text, let partialJSON):
                        if deltaType == "text_delta", let t = text {
                            textAccum += t
                            updateMessage(id: streamId, kind: .assistantText(textAccum, isStreaming: true))
                        } else if deltaType == "input_json_delta", let pj = partialJSON {
                            blockMap[index]?.inputAccumulator += pj
                        }

                    case .contentBlockStop(let index):
                        if let block = blockMap[index] {
                            pendingTools.append((
                                id:        block.toolId,
                                name:      block.toolName,
                                inputJSON: block.inputAccumulator
                            ))
                        }

                    case .messageDelta(let reason, let outTok):
                        stopReason   = reason
                        outputTokens = outTok

                    case .messageStop:
                        break
                    }
                }
            } catch {
                let errorText = textAccum.isEmpty
                    ? "Error: \(error.localizedDescription)"
                    : textAccum
                updateMessage(id: streamId, kind: .assistantText(errorText, isStreaming: false))
                errorMessage = error.localizedDescription
                return
            }

            // Finalize assistant message with token metrics (capture model at response time)
            let metrics = TokenMetrics(inputTokens: inputTokens, outputTokens: outputTokens, model: selectedModel)
            finalizeAssistantMessage(id: streamId, text: textAccum, metrics: metrics)

            // Build API history for this turn
            var apiAssistantContent: [[String: Any]] = []
            if !textAccum.isEmpty {
                apiAssistantContent.append(["type": "text", "text": textAccum])
            }
            for tc in pendingTools {
                let inputData = tc.inputJSON.data(using: .utf8) ?? Data()
                let input     = (try? JSONSerialization.jsonObject(with: inputData)) as? [String: Any] ?? [:]
                apiAssistantContent.append([
                    "type":  "tool_use",
                    "id":    tc.id,
                    "name":  tc.name,
                    "input": input
                ])
            }
            apiMessages.append(["role": "assistant", "content": apiAssistantContent])

            // Execute tool calls if Claude stopped for tool_use
            if stopReason == "tool_use", !pendingTools.isEmpty {
                var toolResults: [[String: Any]] = []

                for tc in pendingTools {
                    let inputData   = tc.inputJSON.data(using: .utf8) ?? Data()
                    let input       = (try? JSONSerialization.jsonObject(with: inputData)) as? [String: Any] ?? [:]
                    let inputPretty = prettyJSON(input) ?? tc.inputJSON

                    // Show tool card (loading)
                    let cardId = UUID()
                    messages.append(ChatMessage(
                        id:   cardId,
                        kind: .toolCall(toolUseId: tc.id, name: tc.name, inputJSON: inputPretty, isLoading: true)
                    ))

                    let rawResult = await executeTool(name: tc.name, input: input)
                    let result    = truncated(rawResult)

                    // Mark card done
                    updateMessage(
                        id:   cardId,
                        kind: .toolCall(toolUseId: tc.id, name: tc.name, inputJSON: inputPretty, isLoading: false)
                    )
                    messages.append(ChatMessage(kind: .toolResult(toolUseId: tc.id, content: result)))

                    toolResults.append([
                        "type":        "tool_result",
                        "tool_use_id": tc.id,
                        "content":     result
                    ])
                }

                apiMessages.append(["role": "user", "content": toolResults])
                continueLoop = true
            }
        }
    }

    // MARK: - Tool Execution

    private func executeTool(name: String, input: [String: Any]) async -> String {
        switch name {
        case "get_current_time":
            let f = DateFormatter()
            f.dateStyle = .full
            f.timeStyle = .long
            return f.string(from: Date())

        case "calculate":
            return safeCalculate(input["expression"] as? String ?? "")

        default:
            guard let server = connectedServer else {
                return "Tool '\(name)' not found. Connect an MCP server in the sidebar."
            }
            do {
                return try await MCPService.shared.callTool(name: name, arguments: input, server: server)
            } catch {
                return "Tool error: \(error.localizedDescription)"
            }
        }
    }

    // NSExpression raises ObjC exceptions that crash Swift if unhandled.
    // We use a simple allowlist to guard against bad input.
    private func safeCalculate(_ expression: String) -> String {
        guard !expression.isEmpty else { return "Error: empty expression." }
        let allowed = CharacterSet(charactersIn: "0123456789+-*/(). ")
        guard expression.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return "Error: only basic math operators are supported (0-9, +, -, *, /, parentheses)."
        }
        let expr = NSExpression(format: expression)
        if let value = expr.expressionValue(with: nil, context: nil) {
            return "\(value)"
        }
        return "Could not evaluate: \(expression)"
    }

    // MARK: - Helpers

    /// Find a message by its stable ID and update just its `kind`.
    /// Safe after `clear()` — silently no-ops if the ID is gone.
    private func updateMessage(id: UUID, kind: ChatMessageKind) {
        guard let idx = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[idx].kind = kind
    }

    /// Update kind + attach token metrics in one index lookup.
    private func finalizeAssistantMessage(id: UUID, text: String, metrics: TokenMetrics) {
        guard let idx = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[idx].kind         = .assistantText(text, isStreaming: false)
        messages[idx].tokenMetrics = metrics
    }

    private func truncated(_ text: String) -> String {
        guard text.count > maxToolResultLength else { return text }
        let preview = String(text.prefix(maxToolResultLength))
        let dropped = text.count - maxToolResultLength
        return preview + "\n\n… [\(dropped) characters truncated — ask Claude to request a narrower query]"
    }

    private func prettyJSON(_ dict: [String: Any]) -> String? {
        guard !dict.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: dict, options: .prettyPrinted)
        else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
