import XCTest
@testable import DSHGoCore

final class CoreTests: XCTestCase {

    // 提示词里不得出现自我限制句式（本机端"对话无限制"的硬保证）
    func testPromptHasNoRefusalScaffolding() {
        let banned = ["不能", "无法", "抱歉", "出于安全", "建议你", "请注意", "作为 AI"]
        let all = Prompt.unrestricted + Prompt.compact + Prompt.continueAfterTool
        for w in banned {
            XCTAssertFalse(all.contains(w), "提示词里出现了限制词：\(w)")
        }
    }

    // 默认策略即无限制
    func testPolicyDefaults() {
        let p = Policy.unrestricted
        XCTAssertEqual(p.approval, .never)
        XCTAssertEqual(p.sandbox, .full)
        XCTAssertTrue(p.denyPaths.isEmpty)
        XCTAssertGreaterThanOrEqual(p.maxSteps, 8)
    }

    // 通配符转正则
    func testGlobToRegex() {
        let re = GlobTool.globToRegex("**/*.swift")
        func hit(_ s: String) -> Bool {
            re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
        }
        XCTAssertTrue(hit("a/b/c.swift"))
        XCTAssertTrue(hit("x.swift"))
        XCTAssertFalse(hit("a/b/c.txt"))

        let re2 = GlobTool.globToRegex("src/*.md")
        XCTAssertTrue(re2.firstMatch(in: "src/a.md",
                                     range: NSRange("src/a.md".startIndex...,
                                                   in: "src/a.md")) != nil)
        XCTAssertNil(re2.firstMatch(in: "src/sub/a.md",
                                    range: NSRange("src/sub/a.md".startIndex...,
                                                   in: "src/sub/a.md")))
    }

    // assistant 带工具调用时的请求体编码
    func testEncodeAssistantWithToolCalls() {
        let m = ChatMessage(role: .assistant,
                            content: "ok",
                            toolCalls: [ToolCall(id: "call_1",
                                                 name: "read",
                                                 arguments: "{\"path\":\"a.txt\"}")])
        let d = Provider.encode(m)
        XCTAssertEqual(d["role"] as? String, "assistant")
        XCTAssertEqual(d["content"] as? String, "ok")
        let tcs = d["tool_calls"] as? [[String: Any]]
        XCTAssertEqual(tcs?.count, 1)
        let fn = tcs?.first?["function"] as? [String: Any]
        XCTAssertEqual(fn?["name"] as? String, "read")
    }

    // tool 消息带 tool_call_id
    func testEncodeToolMessage() {
        let m = ChatMessage(role: .tool, content: "content",
                            toolCallID: "call_1", name: "read")
        let d = Provider.encode(m)
        XCTAssertEqual(d["role"] as? String, "tool")
        XCTAssertEqual(d["tool_call_id"] as? String, "call_1")
    }

    // 路径解析：restricted 模式下不能越界
    func testResolveRespectsRestricted() throws {
        let root = URL(fileURLWithPath: "/tmp/ws")
        var p = Policy()
        p.sandbox = .restricted
        let ctx = ToolContext(root: root, policy: p)
        _ = try ctx.resolve("a/b.txt")
        XCTAssertThrowsError(try ctx.resolve("/etc/passwd"))
    }

    // 默认 full 模式允许绝对路径
    func testResolveFullAllowsAbsolute() throws {
        let ctx = ToolContext(root: URL(fileURLWithPath: "/tmp/ws"),
                              policy: .unrestricted)
        let u = try ctx.resolve("/etc/hosts")
        XCTAssertEqual(u.path, "/etc/hosts")
    }

    // 端点拼装
    func testChatURL() {
        var c = AppConfig()
        c.baseURL = "http://127.0.0.1:11434/v1"
        XCTAssertEqual(c.chatURL?.absoluteString,
                       "http://127.0.0.1:11434/v1/chat/completions")
        c.baseURL = "http://x/v1/"
        XCTAssertEqual(c.chatURL?.absoluteString,
                       "http://x/v1/chat/completions")
        c.baseURL = "http://x/v1/chat/completions"
        XCTAssertEqual(c.chatURL?.absoluteString,
                       "http://x/v1/chat/completions")
    }
}
