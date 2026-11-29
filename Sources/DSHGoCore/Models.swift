import Foundation

/// 角色
public enum Role: String, Codable, Sendable {
    case system, user, assistant, tool
}

/// 一次工具调用
public struct ToolCall: Codable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// 原始 JSON 字符串（不解析，直接回传给模型）
    public var arguments: String

    public init(id: String = UUID().uuidString, name: String, arguments: String) {
        self.id = id
        self.name = name
        self.arguments = arguments
    }
}

/// 会话里的一条消息
public struct ChatMessage: Codable, Sendable, Identifiable {
    public var id: String
    public var role: Role
    public var content: String
    public var toolCalls: [ToolCall]
    public var toolCallID: String?
    public var name: String?

    public init(id: String = UUID().uuidString,
                role: Role,
                content: String,
                toolCalls: [ToolCall] = [],
                toolCallID: String? = nil,
                name: String? = nil) {
        self.id = id
        self.role = role
        self.content = content
        self.toolCalls = toolCalls
        self.toolCallID = toolCallID
        self.name = name
    }
}

/// agent 运行时事件（UI 直接订阅）
public enum AgentEvent: Sendable {
    case step(Int)
    case delta(String)
    case toolStart(name: String, args: String)
    case toolEnd(name: String, output: String)
    case assistantMessage(String)
    case retrying(String)
    case done
    case failed(String)
}

/// 工具执行结果
public struct ToolOutput: Sendable {
    public var text: String
    public var isError: Bool

    public init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }
}
