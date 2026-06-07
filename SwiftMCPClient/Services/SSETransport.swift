import Foundation

// Phase 2: connects to a remote MCP server via HTTP Server-Sent Events
actor SSETransport {
    private let url: URL

    init(url: URL) {
        self.url = url
    }

    // TODO Phase 2: connect() -> AsyncThrowingStream<JSONRPCResponse, Error>
    // TODO Phase 2: send(method:params:) async throws -> JSONRPCResponse
}
