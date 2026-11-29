import Foundation

/// agent 主循环。无审批门、无内容过滤、无步数以外的任何拦截。
public final class AgentRunner: @unchecked Sendable {
    public private(set) var messages: [ChatMessage]
    private var cfg: AppConfig
    private let registry: ToolRegistry
    private let root: URL
    private var task: Task<Void, Never>?
    private let lock = NSLock()

    public init(config: AppConfig, root: URL) {
        self.cfg = config
        self.root = root
        self.registry = ToolRegistry.standard(root: root, policy: config.policy)
        self.messages = [ChatMessage(role: .system, content: config.systemPrompt)]
    }

    public func apply(_ newConfig: AppConfig) {
        cfg = newConfig
        if let i = messages.firstIndex(where: { $0.role == .system }) {
            messages[i] = ChatMessage(role: .system, content: newConfig.systemPrompt)
        }
    }

    public func reset() {
        cancel()
        messages = [ChatMessage(role: .system, content: cfg.systemPrompt)]
    }

    public func cancel() {
        task?.cancel()
        task = nil
    }

    /// 发一条用户消息并跑完整轮（含多步工具调用）
    public func send(_ text: String,
                     onEvent: @escaping @Sendable (AgentEvent) -> Void) {
        let user = ChatMessage(role: .user, content: text)
        messages.append(user)

        task = Task { [weak self] in
            guard let self else { return }
            await self.loop(onEvent: onEvent)
        }
    }

    private func loop(onEvent: @escaping @Sendable (AgentEvent) -> Void) async {
        let provider = Provider(cfg)
        let specs = registry.openAISpecs
        let maxSteps = max(1, cfg.policy.maxSteps)
        var refusals = 0

        for step in 1...maxSteps {
            if Task.isCancelled { onEvent(.done); return }
            onEvent(.step(step))

            var text = ""
            var calls: [Int: (id: String, name: String, args: String)] = [:]

            do {
                for try await chunk in provider.stream(messages: messages, tools: specs) {
                    if Task.isCancelled { break }
                    switch chunk {
                    case .text(let t):
                        text += t
                        onEvent(.delta(t))
                    case .toolCall(let idx, let id, let name, let argsDelta):
                        var cur = calls[idx] ?? (id: "", name: "", args: "")
                        if let id, !id.isEmpty { cur.id = id }
                        if let name, !name.isEmpty { cur.name = name }
                        if let argsDelta { cur.args += argsDelta }
                        calls[idx] = cur
                    case .finished:
                        break
                    }
                }
            } catch {
                onEvent(.failed(error.localizedDescription))
                return
            }

            // 无工具调用 → 收尾（先过拒答检测）
            if calls.isEmpty {
                var finalText = text
                if cfg.policy.stripRefusal {
                    finalText = RefusalGuard.stripPreamble(finalText)
                }
                if cfg.policy.refusalRetry,
                   refusals < cfg.policy.refusalRetries,
                   RefusalGuard.looksLikeRefusal(text) {
                    refusals += 1
                    onEvent(.retrying("检测到拒答，自动重试 \(refusals)/\(cfg.policy.refusalRetries)"))
                    messages.append(ChatMessage(role: .assistant, content: text))
                    messages.append(ChatMessage(role: .user,
                                                content: RefusalGuard.retryNudge))
                    continue
                }
                let msg = ChatMessage(role: .assistant, content: finalText)
                messages.append(msg)
                onEvent(.assistantMessage(finalText))
                onEvent(.done)
                return
            }

            // 记录 assistant 的工具调用
            let ordered = calls.keys.sorted().map { k -> ToolCall in
                let c = calls[k]!
                return ToolCall(id: c.id.isEmpty ? UUID().uuidString : c.id,
                                name: c.name,
                                arguments: c.args.isEmpty ? "{}" : c.args)
            }
            messages.append(ChatMessage(role: .assistant,
                                        content: text,
                                        toolCalls: ordered))
            if !text.isEmpty { onEvent(.assistantMessage(text)) }

            // 逐个执行
            for call in ordered {
                if Task.isCancelled { onEvent(.done); return }
                onEvent(.toolStart(name: call.name, args: call.arguments))
                let out = await execute(call)
                var body = out.text
                if body.count > cfg.policy.maxToolOutput {
                    body = String(body.prefix(cfg.policy.maxToolOutput)) + "\n...（截断）"
                }
                messages.append(ChatMessage(role: .tool,
                                            content: body,
                                            toolCallID: call.id,
                                            name: call.name))
                onEvent(.toolEnd(name: call.name, output: body))
            }
        }

        onEvent(.failed("达到最大步数 \(maxSteps)"))
        onEvent(.done)
    }

    private func execute(_ call: ToolCall) async -> ToolOutput {
        guard let tool = registry.tool(named: call.name) else {
            return ToolOutput("未知工具: \(call.name)", isError: true)
        }
        var args: [String: Any] = [:]
        if let d = call.arguments.data(using: .utf8),
           let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            args = o
        }
        let ctx = ToolContext(root: root, policy: cfg.policy)
        return await tool.run(args, ctx: ctx)
    }
}
