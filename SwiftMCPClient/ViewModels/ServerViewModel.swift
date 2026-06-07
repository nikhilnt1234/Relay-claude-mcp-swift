import Foundation
import SwiftData
import SwiftUI

@MainActor
final class ServerViewModel: ObservableObject {
    @Published var selectedServer: MCPServer?
    @Published var connectionError: String?
    @Published var isConnecting: Bool = false

    // Reference to ChatViewModel so we can inject MCP tools
    weak var chatVM: ChatViewModel?

    func connect(_ server: MCPServer, context: ModelContext) async {
        isConnecting = true
        connectionError = nil
        defer { isConnecting = false }

        do {
            let tools = try await MCPService.shared.connect(server: server)
            server.isConnected = true
            try? context.save()

            // Merge MCP tools into chat (keep built-in test tools too)
            if let vm = chatVM {
                let builtIn = Tool.testTools
                let mcpNames = tools.map(\.name)
                vm.tools = builtIn.filter { !mcpNames.contains($0.name) } + tools
                vm.connectedServer = server
                vm.serverStatusMessage = "Connected to \(server.name) · \(tools.count) tool\(tools.count == 1 ? "" : "s") loaded"
            }
        } catch {
            connectionError = error.localizedDescription
            server.isConnected = false
            try? context.save()
        }
    }

    func disconnect(_ server: MCPServer, context: ModelContext) async {
        await MCPService.shared.disconnect(server: server)
        server.isConnected = false
        try? context.save()
        chatVM?.tools = Tool.testTools
        chatVM?.connectedServer = nil
        chatVM?.serverStatusMessage = nil
    }

    func delete(_ server: MCPServer, context: ModelContext) async {
        if server.isConnected { await disconnect(server, context: context) }
        if selectedServer?.id == server.id { selectedServer = nil }
        context.delete(server)
        try? context.save()
    }
}
