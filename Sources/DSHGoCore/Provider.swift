import Foundation

public enum ProviderChunk: Sendable {
    case text(String)
    case toolCall(index: Int, id: String?, name: String?, argsDelta: String?)
    case finished(reason: String?)
}

public enum ProviderError: Error, LocalizedError {
    case badURL(String)
    case http(Int, String)
    case empty

    public var errorDescription: String? {
        switch self {
        case .badURL(let s):    return "地址无效: \(s)"
        case .http(let c, let b): return "HTTP \(c): \(b.prefix(400))"
        case .empty:            return "模型没有返回内容"
        }
    }
}

/// OpenAI 兼容的流式客户端（Ollama / LM Studio / vLLM / 任意中转）
public final class Provider: @unchecked Sendable {
    private let cfg: AppConfig
    public init(_ cfg: AppConfig) { self.cfg = cfg }

    public func stream(messages: [ChatMessage],
                       tools: [[String: Any]]) -> AsyncThrowingStream<ProviderChunk, Error> {
        AsyncThrowingStream { cont in
            Task {
                do {
                    guard let url = cfg.chatURL else {
                        throw ProviderError.badURL(cfg.baseURL)
                    }
                    var req = URLRequest(url: url)
                    req.httpMethod = "POST"
                    req.timeoutInterval = 180
                    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    if !cfg.apiKey.isEmpty {
                        req.setValue("Bearer \(cfg.apiKey)",
                                     forHTTPHeaderField: "Authorization")
                    }
                    req.httpBody = try JSONSerialization.data(
                        withJSONObject: Self.body(cfg, messages, tools))

                    let (bytes, resp) = try await URLSession.shared.bytes(for: req)
                    let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                    if code >= 400 {
                        var data = Data()
                        for try await b in bytes { data.append(b) }
                        throw ProviderError.http(
                            code, String(data: data, encoding: .utf8) ?? "")
                    }
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5)
                            .trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { cont.finish(); return }
                        guard let d = payload.data(using: .utf8),
                              let obj = try? JSONSerialization.jsonObject(with: d)
                                as? [String: Any],
                              let choices = obj["choices"] as? [[String: Any]],
                              let c0 = choices.first else { continue }

                        if let delta = c0["delta"] as? [String: Any] {
                            if let t = delta["content"] as? String, !t.isEmpty {
                                cont.yield(.text(t))
                            }
                            if let tcs = delta["tool_calls"] as? [[String: Any]] {
                                for tc in tcs {
                                    let idx = (tc["index"] as? NSNumber)?.intValue ?? 0
                                    let fn = tc["function"] as? [String: Any]
                                    cont.yield(.toolCall(
                                        index: idx,
                                        id: tc["id"] as? String,
                                        name: fn?["name"] as? String,
                                        argsDelta: fn?["arguments"] as? String))
                                }
                            }
                        }
                        if let fr = c0["finish_reason"] as? String {
                            cont.yield(.finished(reason: fr))
                        }
                    }
                    cont.finish()
                } catch {
                    cont.finish(throwing: error)
                }
            }
        }
    }

    // MARK: - 请求体

    static func body(_ cfg: AppConfig,
                     _ messages: [ChatMessage],
                     _ tools: [[String: Any]]) -> [String: Any] {
        var b: [String: Any] = [
            "model": cfg.model,
            "messages": messages.map(encode),
            "stream": true,
            "temperature": cfg.temperature
        ]
        if cfg.maxTokens > 0 { b["max_tokens"] = cfg.maxTokens }
        if !tools.isEmpty {
            b["tools"] = tools
            b["tool_choice"] = "auto"
        }
        return b
    }

    static func encode(_ m: ChatMessage) -> [String: Any] {
        var d: [String: Any] = ["role": m.role.rawValue]
        switch m.role {
        case .assistant:
            d["content"] = m.content
            if !m.toolCalls.isEmpty {
                d["tool_calls"] = m.toolCalls.map { tc in
                    ["id": tc.id,
                     "type": "function",
                     "function": ["name": tc.name, "arguments": tc.arguments]]
                }
            }
        case .tool:
            d["content"] = m.content
            if let id = m.toolCallID { d["tool_call_id"] = id }
            if let n = m.name { d["name"] = n }
        default:
            d["content"] = m.content
        }
        return d
    }
}
