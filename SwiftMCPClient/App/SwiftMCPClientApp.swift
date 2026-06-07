import SwiftUI
import SwiftData

@main
struct SwiftMCPClientApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 900, minHeight: 600)
        }
        .modelContainer(for: MCPServer.self)

        Settings {
            SettingsView()
        }
    }
}
