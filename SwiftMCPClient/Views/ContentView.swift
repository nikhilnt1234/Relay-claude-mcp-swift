import SwiftUI
import SwiftData

struct ContentView: View {
    @StateObject private var chatVM   = ChatViewModel()
    @StateObject private var serverVM = ServerViewModel()

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            ServerListView(serverVM: serverVM, chatVM: chatVM)
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
        } detail: {
            ChatView(viewModel: chatVM)
        }
    }
}
