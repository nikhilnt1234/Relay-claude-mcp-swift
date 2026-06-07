import Foundation

struct ToolCallResult: Identifiable {
    let id: String   // Claude's tool_use id
    let name: String
    let input: [String: Any]
    var result: String?
    var isLoading: Bool

    init(id: String, name: String, input: [String: Any]) {
        self.id = id
        self.name = name
        self.input = input
        self.isLoading = true
    }
}
