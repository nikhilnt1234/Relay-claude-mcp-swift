import Foundation

actor MCPService {
    static let shared = MCPService()
    private init() {}

    private var transports: [UUID: StdioTransport] = [:]

    // MARK: - Connect

    func connect(server: MCPServer) async throws -> [Tool] {
        // Tear down any stale connection (nonisolated, no await needed)
        transports[server.id]?.stop()
        transports.removeValue(forKey: server.id)

        let transport = StdioTransport(command: server.command, args: server.args)
        try await transport.start()   // actor-isolated on StdioTransport, must await
        transports[server.id] = transport

        // MCP initialize handshake
        let initParams: [String: Any] = [
            "protocolVersion": "2024-11-05",
            "capabilities":    [:] as [String: Any],
            "clientInfo":      ["name": "SwiftMCPClient", "version": "1.0.0"]
        ]
        _ = try await transport.send(method: "initialize", params: initParams)

        // Notify server init is complete — this is a notification (no id, no response)
        try? await transport.notify(method: "notifications/initialized")

        // Fetch tool list
        let result = try await transport.send(method: "tools/list")
        return parseTools(from: result)
    }

    // MARK: - Disconnect

    func disconnect(server: MCPServer) {
        // stop() is nonisolated on StdioTransport — safe to call synchronously
        transports[server.id]?.stop()
        transports.removeValue(forKey: server.id)
    }

    // MARK: - Tool call

    func callTool(name: String, arguments: [String: Any], server: MCPServer) async throws -> String {
        guard let transport = transports[server.id] else {
            throw MCPError.notConnected
        }

        let params: [String: Any] = ["name": name, "arguments": arguments]
        let result = try await transport.send(method: "tools/call", params: params)

        // MCP result: { content: [{ type: "text", text: "..." }] }
        if let content = result["content"] as? [[String: Any]] {
            return content
                .compactMap { ($0["type"] as? String) == "text" ? $0["text"] as? String : nil }
                .joined(separator: "\n")
        }
        // Fallback: raw JSON
        if let data = try? JSONSerialization.data(withJSONObject: result, options: .prettyPrinted) {
            return String(data: data, encoding: .utf8) ?? "(empty)"
        }
        return "(empty result)"
    }

    // MARK: - Status

    func isConnected(server: MCPServer) -> Bool {
        // A transport exists in the dict iff it connected successfully.
        // isRunning is nonisolated, so we can read it directly.
        transports[server.id]?.isRunning ?? false
    }

    // MARK: - Parse tools/list

    private func parseTools(from result: [String: Any]) -> [Tool] {
        guard let rawTools = result["tools"] as? [[String: Any]] else { return [] }
        return rawTools.compactMap { raw -> Tool? in
            guard let name = raw["name"] as? String else { return nil }
            let desc   = raw["description"] as? String ?? ""
            let schema = raw["inputSchema"]  as? [String: Any] ?? [:]
            let props  = (schema["properties"] as? [String: [String: Any]] ?? [:])
                .mapValues { d in
                    ToolProperty(type: d["type"] as? String ?? "string",
                                 description: d["description"] as? String)
                }
            return Tool(
                name: name,
                description: desc,
                inputSchema: ToolInputSchema(
                    type:       schema["type"] as? String ?? "object",
                    properties: props,
                    required:   schema["required"] as? [String]
                )
            )
        }
    }

    // MARK: - Errors

    enum MCPError: LocalizedError {
        case notConnected
        var errorDescription: String? { "Server is not connected. Use the sidebar to connect." }
    }
}
