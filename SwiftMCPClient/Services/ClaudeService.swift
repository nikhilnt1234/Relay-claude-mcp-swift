import Foundation

actor ClaudeService {
    static let shared = ClaudeService()

    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    /// Read at call time so Settings changes take effect on the next message.
    private var selectedModel: String {
        UserDefaults.standard.string(forKey: "selectedModel") ?? "claude-sonnet-4-6"
    }

    private init() {}

    // MARK: - Stream Events

    enum StreamEvent {
        /// First event in every API response — carries the *input* token count.
        case messageStart(inputTokens: Int)
        case contentBlockStart(index: Int, type: String, toolId: String?, toolName: String?)
        case contentBlockDelta(index: Int, deltaType: String, text: String?, partialJSON: String?)
        case contentBlockStop(index: Int)
        /// Carries stop reason + the *output* token count for this turn.
        case messageDelta(stopReason: String, outputTokens: Int)
        case messageStop
    }

    // MARK: - Errors

    enum ClaudeError: LocalizedError {
        case missingAPIKey
        case httpError(Int, String?)
        case emptyResponse

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                return "No API key — add it in Settings (⌘,)."
            case .httpError(let code, let detail):
                switch code {
                case 401:
                    return "Invalid API key (401). Open Settings (⌘,) and re-enter your key from console.anthropic.com."
                case 429:
                    return "Rate limited (429). Either you hit the per-minute limit (wait 60 s) or your account has no credits — check console.anthropic.com/settings/billing."
                case 500, 529:
                    return "Anthropic API is down (\(code)). Try again in a moment."
                default:
                    if let d = detail, !d.isEmpty {
                        return "API error \(code): \(d)"
                    }
                    return "API error \(code). Check your key in Settings (⌘,)."
                }
            case .emptyResponse:
                return "Empty response from API."
            }
        }
    }

    // MARK: - Streaming

    func stream(
        messages: [[String: Any]],
        tools: [Tool]
    ) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    guard let apiKey = KeychainHelper.shared.getAPIKey(), !apiKey.isEmpty else {
                        continuation.finish(throwing: ClaudeError.missingAPIKey)
                        return
                    }

                    var body: [String: Any] = [
                        "model":      self.selectedModel,
                        "max_tokens": 4096,
                        "stream":     true,
                        "messages":   messages
                    ]
                    if !tools.isEmpty {
                        body["tools"] = tools.map { $0.apiRepresentation }
                    }

                    var req = URLRequest(url: self.endpoint)
                    req.httpMethod = "POST"
                    req.setValue(apiKey,            forHTTPHeaderField: "x-api-key")
                    req.setValue("2023-06-01",       forHTTPHeaderField: "anthropic-version")
                    req.setValue("application/json", forHTTPHeaderField: "content-type")
                    req.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: req)

                    if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                        var errorBody = ""
                        for try await line in bytes.lines { errorBody += line }
                        if let data = errorBody.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let errObj = json["error"] as? [String: Any],
                           let msg = errObj["message"] as? String {
                            errorBody = msg
                        }
                        print("⚠️ Claude API \(http.statusCode): \(errorBody)")
                        continuation.finish(throwing: ClaudeError.httpError(http.statusCode, errorBody.isEmpty ? nil : errorBody))
                        return
                    }

                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let payload = String(line.dropFirst(6))
                        guard payload != "[DONE]" else { break }

                        guard
                            let data = payload.data(using: .utf8),
                            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                            let type = json["type"] as? String
                        else { continue }

                        switch type {

                        // ── message_start: contains input_tokens ────────────────────────
                        case "message_start":
                            let msg      = json["message"] as? [String: Any] ?? [:]
                            let usage    = msg["usage"]    as? [String: Any] ?? [:]
                            let inTokens = usage["input_tokens"] as? Int ?? 0
                            continuation.yield(.messageStart(inputTokens: inTokens))

                        // ── content blocks ──────────────────────────────────────────────
                        case "content_block_start":
                            let index  = json["index"] as? Int ?? 0
                            let block  = json["content_block"] as? [String: Any] ?? [:]
                            let bType  = block["type"]  as? String
                            let toolId = block["id"]    as? String
                            let tName  = block["name"]  as? String
                            continuation.yield(.contentBlockStart(
                                index: index, type: bType ?? "", toolId: toolId, toolName: tName
                            ))

                        case "content_block_delta":
                            let index   = json["index"] as? Int ?? 0
                            let delta   = json["delta"] as? [String: Any] ?? [:]
                            let dType   = delta["type"] as? String ?? ""
                            let text    = delta["text"] as? String
                            let partial = delta["partial_json"] as? String
                            continuation.yield(.contentBlockDelta(
                                index: index, deltaType: dType, text: text, partialJSON: partial
                            ))

                        case "content_block_stop":
                            let index = json["index"] as? Int ?? 0
                            continuation.yield(.contentBlockStop(index: index))

                        // ── message_delta: stop reason + output_tokens ──────────────────
                        case "message_delta":
                            let delta      = json["delta"] as? [String: Any] ?? [:]
                            let stopReason = delta["stop_reason"] as? String ?? "end_turn"
                            let usage      = json["usage"] as? [String: Any] ?? [:]
                            let outTokens  = usage["output_tokens"] as? Int ?? 0
                            continuation.yield(.messageDelta(stopReason: stopReason, outputTokens: outTokens))

                        case "message_stop":
                            continuation.yield(.messageStop)

                        default:
                            break
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}
