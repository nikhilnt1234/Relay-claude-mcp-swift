import Foundation
import SwiftData

enum TransportType: String, Codable, CaseIterable {
    case stdio
    case sse

    var displayName: String {
        switch self {
        case .stdio: return "Local (stdio)"
        case .sse:   return "Remote (SSE)"
        }
    }
}

@Model
final class MCPServer {
    var id: UUID = UUID()
    var name: String = ""
    var transportType: TransportType = TransportType.stdio
    var command: String = ""        // stdio: executable path
    var args: [String] = []         // stdio: arguments
    var serverURL: String = ""      // sse: endpoint URL
    var isConnected: Bool = false
    var createdAt: Date = Date()

    init(
        name: String,
        transportType: TransportType = .stdio,
        command: String = "",
        args: [String] = [],
        serverURL: String = ""
    ) {
        self.name = name
        self.transportType = transportType
        self.command = command
        self.args = args
        self.serverURL = serverURL
    }
}
