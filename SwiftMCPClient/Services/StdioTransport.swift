import Foundation

// JSON-RPC 2.0 over stdio subprocess transport.
// Launches an MCP server as a child process and communicates via stdin/stdout.
actor StdioTransport {
    private let process     = Process()
    private let stdinPipe   = Pipe()
    private let stdoutPipe  = Pipe()
    private let stderrPipe  = Pipe()   // captured for error messages

    private var pendingRequests: [Int: CheckedContinuation<[String: Any], Error>] = [:]
    private var nextId = 1

    // MARK: - Lifecycle

    init(command: String, args: [String]) {
        // Always use /usr/bin/env so it searches $PATH properly at launch time.
        // GUI apps don't inherit the same PATH as Terminal, so we extend it explicitly.
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments     = [command] + args

        process.standardInput  = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError  = stderrPipe

        // Ensure homebrew / nvm / volta / nix paths are present
        var env = ProcessInfo.processInfo.environment
        let extraPaths = [
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "/usr/local/sbin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin",
        ]
        let existing = env["PATH"] ?? ""
        let merged   = (extraPaths + existing.split(separator: ":").map(String.init))
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        env["PATH"] = merged.joined(separator: ":")
        // Some npx invocations need HOME to resolve cache dirs
        if env["HOME"] == nil { env["HOME"] = NSHomeDirectory() }
        process.environment = env
    }

    func start() throws {
        try process.run()
        startReading()
    }

    nonisolated func stop() {
        process.terminate()
    }

    nonisolated var isRunning: Bool { process.isRunning }

    // MARK: - Send / receive

    /// Send a JSON-RPC **request** and await the matching response.
    func send(method: String, params: [String: Any]? = nil) async throws -> [String: Any] {
        let id = nextId
        nextId += 1

        var body: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method]
        if let p = params { body["params"] = p }

        let line = (try JSONSerialization.string(withJSONObject: body)) + "\n"
        try stdinPipe.fileHandleForWriting.write(contentsOf: Data(line.utf8))

        return try await withCheckedThrowingContinuation { cont in
            pendingRequests[id] = cont
        }
    }

    /// Send a JSON-RPC **notification** (no id, no response expected).
    func notify(method: String, params: [String: Any]? = nil) throws {
        var body: [String: Any] = ["jsonrpc": "2.0", "method": method]
        if let p = params { body["params"] = p }
        let line = (try JSONSerialization.string(withJSONObject: body)) + "\n"
        try stdinPipe.fileHandleForWriting.write(contentsOf: Data(line.utf8))
    }

    // MARK: - Background reader

    private func startReading() {
        let handle = stdoutPipe.fileHandleForReading
        let errHandle = stderrPipe.fileHandleForReading
        Task {
            do {
                for try await line in handle.bytes.lines {
                    guard let data = line.data(using: .utf8) else { continue }
                    handleLine(data)
                }
            } catch { /* pipe closed */ }

            // Read any stderr the server wrote before dying
            let errData = errHandle.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            let error: Error = errText.isEmpty
                ? MCPTransportError.serverExited
                : MCPTransportError.serverExitedWithStderr(errText)
            failAll(with: error)
        }
    }

    private func handleLine(_ data: Data) {
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let id   = json["id"] as? Int,
            let cont = pendingRequests.removeValue(forKey: id)
        else { return }

        if let err = json["error"] as? [String: Any] {
            let msg = err["message"] as? String ?? "MCP error"
            cont.resume(throwing: MCPTransportError.rpcError(msg))
        } else {
            cont.resume(returning: json["result"] as? [String: Any] ?? [:])
        }
    }

    private func failAll(with error: Error) {
        for cont in pendingRequests.values { cont.resume(throwing: error) }
        pendingRequests.removeAll()
    }
}

// MARK: - Errors

enum MCPTransportError: LocalizedError {
    case serverExited
    case serverExitedWithStderr(String)
    case rpcError(String)

    var errorDescription: String? {
        switch self {
        case .serverExited:
            return "MCP server exited immediately. Check that the command and arguments are correct."
        case .serverExitedWithStderr(let msg):
            return "MCP server crashed:\n\(msg)"
        case .rpcError(let m):
            return "MCP error: \(m)"
        }
    }
}

// MARK: - Convenience

private extension JSONSerialization {
    static func string(withJSONObject obj: Any) throws -> String {
        let data = try data(withJSONObject: obj)
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}
