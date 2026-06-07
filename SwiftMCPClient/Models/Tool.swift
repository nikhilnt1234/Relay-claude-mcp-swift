import Foundation

struct ToolProperty: Codable {
    let type: String
    let description: String?
}

struct ToolInputSchema: Codable {
    let type: String
    let properties: [String: ToolProperty]
    let required: [String]?
}

struct Tool: Codable, Identifiable {
    let name: String
    let description: String
    let inputSchema: ToolInputSchema

    var id: String { name }

    var apiRepresentation: [String: Any] {
        var props: [String: [String: String]] = [:]
        for (key, prop) in inputSchema.properties {
            var d: [String: String] = ["type": prop.type]
            if let desc = prop.description { d["description"] = desc }
            props[key] = d
        }
        return [
            "name": name,
            "description": description,
            "input_schema": [
                "type": inputSchema.type,
                "properties": props,
                "required": inputSchema.required ?? []
            ] as [String: Any]
        ]
    }
}

extension Tool {
    // Phase 1 hardcoded test tools. Phase 2: replaced by MCP server tools.
    static let testTools: [Tool] = [
        Tool(
            name: "get_current_time",
            description: "Returns the current date and time in the user's locale.",
            inputSchema: ToolInputSchema(type: "object", properties: [:], required: [])
        ),
        Tool(
            name: "calculate",
            description: "Evaluates a simple mathematical expression and returns the result.",
            inputSchema: ToolInputSchema(
                type: "object",
                properties: [
                    "expression": ToolProperty(
                        type: "string",
                        description: "A math expression to evaluate, e.g. '(12 * 8) / 4'"
                    )
                ],
                required: ["expression"]
            )
        )
    ]
}
