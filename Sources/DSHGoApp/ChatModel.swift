import Foundation
import SwiftUI
import DSHGoCore

@MainActor
final class ChatModel: ObservableObject {
    @Published var messages: [Bubble] = []
    @Published var streaming: String = ""
    @Published var busy: Bool = false
    @Published var status: String = ""
    @Published var config: AppConfig

    struct Bubble: Identifiable {
        enum Kind { case user, assistant, tool, error, note }
        let id = UUID()
        var kind: Kind
        var text: String
        var title: String = ""
    }

    private var runner: AgentRunner
    private let root: URL

    init() {
        let cfg = AppConfig.load()
        self.config = cfg
        let docs = FileManager.default.urls(for: .documentDirectory,
                                            in: .userDomainMask)[0]
        self.root = docs.appendingPathComponent("workspace", isDirectory: true)
        try? FileManager.default.createDirectory(at: root,
                                                 withIntermediateDirectories: true)
        self.runner = AgentRunner(config: cfg, root: root)
    }

    var workDir: URL { root }

    func reloadConfig() {
        config.save()
        runner.apply(config)
        status = "已切换：\(config.model)"
    }

    func reset() {
        runner.cancel()
        messages.removeAll()
        streaming = ""
        busy = false
        status = "新会话"
        runner.reset()
    }

    func send(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !busy else { return }
        busy = true
        streaming = ""
        status = "思考中…"
        messages.append(Bubble(kind: .user, text: t))

        runner.send(t) { [weak self] ev in
            Task { @MainActor in self?.handle(ev) }
        }
    }

    func stop() {
        runner.cancel()
        busy = false
        status = "已停止"
    }

    private func handle(_ ev: AgentEvent) {
        switch ev {
        case .step(let n):
            status = n == 1 ? "思考中…" : "第 \(n) 步"
        case .delta(let t):
            streaming += t
        case .assistantMessage(let t):
            if !t.isEmpty {
                messages.append(Bubble(kind: .assistant, text: t))
            }
            streaming = ""
        case .toolStart(let name, let args):
            messages.append(Bubble(kind: .tool,
                                   text: "运行中…",
                                   title: "\(name)  \(shorten(args))"))
        case .toolEnd(let name, let out):
            if let i = messages.lastIndex(where: {
                $0.kind == .tool && $0.title.hasPrefix(name)
            }) {
                messages[i].text = shorten(out, 1200)
            }
        case .retrying(let why):
            status = why
        case .failed(let e):
            messages.append(Bubble(kind: .error, text: e))
            status = "出错"
        case .done:
            busy = false
            streaming = ""
            status = "就绪"
        }
    }

    private func shorten(_ s: String, _ n: Int = 160) -> String {
        let one = s.replacingOccurrences(of: "\n", with: " ")
        return one.count > n ? String(one.prefix(n)) + "…" : one
    }
}
