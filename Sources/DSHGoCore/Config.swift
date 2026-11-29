import Foundation

/// 端点预设
public struct EndpointPreset: Sendable, Identifiable {
    public let id: String
    public let baseURL: String
    public let model: String
    public let note: String

    public init(_ id: String, _ baseURL: String, _ model: String, _ note: String) {
        self.id = id
        self.baseURL = baseURL
        self.model = model
        self.note = note
    }
}

/// 运行时配置。默认指向本机 / 局域网的无审核模型端点。
public struct AppConfig: Codable, Sendable {
    public var baseURL: String
    public var apiKey: String
    public var model: String
    public var temperature: Double
    public var maxTokens: Int
    public var systemPrompt: String
    public var policy: Policy

    public init(baseURL: String = "http://127.0.0.1:11434/v1",
                apiKey: String = "local",
                model: String = "qwen2.5:32b-instruct",
                temperature: Double = 0.7,
                maxTokens: Int = 4096,
                systemPrompt: String = Prompt.unrestricted,
                policy: Policy = .unrestricted) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.model = model
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.systemPrompt = systemPrompt
        self.policy = policy
    }

    public var chatURL: URL? {
        var s = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        if s.hasSuffix("/chat/completions") {
            return URL(string: s)
        }
        return URL(string: s + "/chat/completions")
    }

    // MARK: - 持久化

    private static let storageKey = "dshgo.config.v1"

    public static func load() -> AppConfig {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let cfg = try? JSONDecoder().decode(AppConfig.self, from: data)
        else { return AppConfig() }
        return cfg
    }

    public func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: AppConfig.storageKey)
    }

    /// 常见端点预设
    public static let presets: [EndpointPreset] = [
        .init("Ollama（本机）",   "http://127.0.0.1:11434/v1", "qwen2.5:32b-instruct", "无审核"),
        .init("Ollama（局域网）", "http://192.168.1.100:11434/v1", "qwen2.5:32b-instruct", "无审核"),
        .init("LM Studio",        "http://127.0.0.1:1234/v1",  "local-model", "无审核"),
        .init("vLLM",             "http://127.0.0.1:8000/v1",  "Qwen2.5-32B-Instruct", "无审核"),
        .init("DeepSeek 官方",    "https://api.deepseek.com/v1", "deepseek-chat", "有服务端策略")
    ]
}
