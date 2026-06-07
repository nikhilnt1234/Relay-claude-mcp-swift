import Foundation

// JSON-RPC 2.0 types used by MCP protocol (Phase 2)

struct JSONRPCRequest: Encodable {
    let jsonrpc = "2.0"
    let id: Int
    let method: String
    let params: [String: AnyCodable]?
}

struct JSONRPCResponse: Decodable {
    let jsonrpc: String
    let id: Int?
    let result: AnyCodable?
    let error: JSONRPCError?
}

struct JSONRPCNotification: Encodable {
    let jsonrpc = "2.0"
    let method: String
    let params: [String: AnyCodable]?
}

struct JSONRPCError: Decodable {
    let code: Int
    let message: String
}

// Type-erased Codable wrapper for heterogeneous JSON values
struct AnyCodable: Codable {
    let value: Any

    init(_ value: Any) { self.value = value }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Bool.self)              { value = v; return }
        if let v = try? c.decode(Int.self)               { value = v; return }
        if let v = try? c.decode(Double.self)            { value = v; return }
        if let v = try? c.decode(String.self)            { value = v; return }
        if let v = try? c.decode([AnyCodable].self)      { value = v.map(\.value); return }
        if let v = try? c.decode([String: AnyCodable].self) {
            value = v.mapValues(\.value); return
        }
        value = NSNull()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch value {
        case let v as Bool:              try c.encode(v)
        case let v as Int:               try c.encode(v)
        case let v as Double:            try c.encode(v)
        case let v as String:            try c.encode(v)
        case let v as [Any]:             try c.encode(v.map { AnyCodable($0) })
        case let v as [String: Any]:     try c.encode(v.mapValues { AnyCodable($0) })
        default:                         try c.encodeNil()
        }
    }
}

// MCP initialize params
struct MCPClientInfo: Encodable {
    let name = "SwiftMCPClient"
    let version = "1.0.0"
}

struct MCPInitializeParams: Encodable {
    let protocolVersion = "2024-11-05"
    let capabilities: [String: String] = [:]
    let clientInfo = MCPClientInfo()
}

// MCP tools/call params
struct MCPToolCallParams: Encodable {
    let name: String
    let arguments: [String: AnyCodable]
}
