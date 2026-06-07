import SwiftUI
import SwiftData

struct ServerListView: View {
    @ObservedObject var serverVM: ServerViewModel
    @ObservedObject var chatVM: ChatViewModel
    @Environment(\.modelContext) private var context
    @Query(sort: \MCPServer.createdAt) private var servers: [MCPServer]
    @State private var showAddSheet = false
    @State private var serverToDelete: MCPServer?

    var body: some View {
        List(selection: $serverVM.selectedServer) {

            // ── Built-in tools (always on) ────────────────────────────────
            Section("Built-in") {
                HStack(spacing: 10) {
                    Circle().fill(Color.green).frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Test Tools")
                            .fontWeight(.medium)
                        Text("get_current_time · calculate")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }

            // ── MCP servers ───────────────────────────────────────────────
            if !servers.isEmpty {
                Section("MCP Servers") {
                    ForEach(servers) { server in
                        ServerRow(
                            server:   server,
                            serverVM: serverVM,
                            chatVM:   chatVM,
                            context:  context
                        )
                        .tag(server)
                    }
                }
            }
        }
        .navigationTitle("SwiftMCP")

        // ── Connection error banner ───────────────────────────────────────
        if let err = serverVM.connectionError {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                Text(err).font(.caption)
                Spacer()
                Button("✕") { serverVM.connectionError = nil }.buttonStyle(.plain)
            }
            .padding(10)
            .background(.yellow.opacity(0.1))
        }

        Spacer(minLength: 0)

        // ── Footer: active tool count ─────────────────────────────────────
        if let status = chatVM.serverStatusMessage {
            Text(status)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        Divider()

        // ── Add server button ─────────────────────────────────────────────
        Button(action: { showAddSheet = true }) {
            Label("Add MCP Server", systemImage: "plus")
                .font(.callout)
        }
        .buttonStyle(.plain)
        .padding(12)
        .sheet(isPresented: $showAddSheet) { AddServerSheet() }
        .confirmationDialog(
            "Delete \"\(serverToDelete?.name ?? "server")\"?",
            isPresented: .init(
                get: { serverToDelete != nil },
                set: { if !$0 { serverToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let s = serverToDelete { Task { await serverVM.delete(s, context: context) } }
                serverToDelete = nil
            }
            Button("Cancel", role: .cancel) { serverToDelete = nil }
        }
    }
}

struct ServerRow: View {
    let server:   MCPServer
    @ObservedObject var serverVM: ServerViewModel
    @ObservedObject var chatVM: ChatViewModel
    let context: ModelContext

    var body: some View {
        HStack(spacing: 10) {
            // Status dot
            Circle()
                .fill(server.isConnected ? Color.green : Color.gray.opacity(0.4))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(server.name).fontWeight(.medium)
                Text(server.transportType.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Connect / Disconnect button
            if serverVM.isConnecting {
                ProgressView().scaleEffect(0.65)
            } else {
                Button(server.isConnected ? "Disconnect" : "Connect") {
                    Task {
                        if server.isConnected {
                            await serverVM.disconnect(server, context: context)
                        } else {
                            serverVM.chatVM = chatVM
                            await serverVM.connect(server, context: context)
                        }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(server.isConnected ? .red : .blue)
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Delete", role: .destructive) {
                Task { await serverVM.delete(server, context: context) }
            }
        }
    }
}
