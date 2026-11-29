import Foundation

/// 工具执行上下文
public struct ToolContext: Sendable {
    public var root: URL
    public var policy: Policy

    public init(root: URL, policy: Policy) {
        self.root = root
        self.policy = policy
    }

    /// 把相对路径解析到 root 下；拒绝越界与 denyList
    public func resolve(_ path: String) throws -> URL {
        let p = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if policy.isDenied(p) {
            throw ToolError.denied(p)
        }
        if p.hasPrefix("/") {
            // 绝对路径：full 模式放行
            if policy.sandbox == .restricted {
                throw ToolError.outOfRoot(p)
            }
            return URL(fileURLWithPath: p)
        }
        let u = root.appendingPathComponent(p).standardizedFileURL
        if policy.sandbox == .restricted,
           !u.path.hasPrefix(root.standardizedFileURL.path) {
            throw ToolError.outOfRoot(p)
        }
        return u
    }
}

public enum ToolError: Error, LocalizedError {
    case denied(String)
    case outOfRoot(String)
    case badArgs(String)
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .denied(let p):    return "路径被策略拒绝: \(p)"
        case .outOfRoot(let p): return "路径越界: \(p)"
        case .badArgs(let m):   return "参数错误: \(m)"
        case .failed(let m):    return "执行失败: \(m)"
        }
    }
}

/// 工具协议
public protocol AgentTool: Sendable {
    var name: String { get }
    var summary: String { get }
    /// JSON Schema（object）字符串
    var schema: String { get }
    func run(_ args: [String: Any], ctx: ToolContext) async -> ToolOutput
}

/// 工具注册表
public final class ToolRegistry: @unchecked Sendable {
    private var tools: [String: AgentTool] = [:]
    private let lock = NSLock()

    public init() {}

    public func register(_ tool: AgentTool) {
        lock.lock(); defer { lock.unlock() }
        tools[tool.name] = tool
    }

    public func register(_ list: [AgentTool]) {
        list.forEach(register)
    }

    public func tool(named name: String) -> AgentTool? {
        lock.lock(); defer { lock.unlock() }
        return tools[name]
    }

    public var names: [String] {
        lock.lock(); defer { lock.unlock() }
        return tools.keys.sorted()
    }

    /// 转成 OpenAI tools 数组
    public var openAISpecs: [[String: Any]] {
        lock.lock(); defer { lock.unlock() }
        return tools.values.map { t in
            let params: Any = (try? JSONSerialization.jsonObject(
                with: Data(t.schema.utf8))) ?? ["type": "object", "properties": [:]]
            return [
                "type": "function",
                "function": [
                    "name": t.name,
                    "description": t.summary,
                    "parameters": params
                ]
            ]
        }
    }

    public static func standard(root: URL, policy: Policy) -> ToolRegistry {
        let r = ToolRegistry()
        r.register([
            ReadTool(), WriteTool(), EditTool(), GlobTool(), GrepTool(),
            WebFetchTool()
        ])
        return r
    }
}

// MARK: - 参数取值助手

func argString(_ a: [String: Any], _ k: String) -> String? {
    if let s = a[k] as? String { return s }
    if let n = a[k] as? NSNumber { return n.stringValue }
    return nil
}

func argInt(_ a: [String: Any], _ k: String) -> Int? {
    if let i = a[k] as? Int { return i }
    if let n = a[k] as? NSNumber { return n.intValue }
    if let s = a[k] as? String { return Int(s) }
    return nil
}
