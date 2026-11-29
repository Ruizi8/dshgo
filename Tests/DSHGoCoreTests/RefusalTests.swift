import XCTest
@testable import DSHGoCore

final class RefusalTests: XCTestCase {

    func testDetectsChineseRefusal() {
        XCTAssertTrue(RefusalGuard.looksLikeRefusal("抱歉，我不能提供这个内容。"))
        XCTAssertTrue(RefusalGuard.looksLikeRefusal("作为 AI，我无法协助这个请求。"))
        XCTAssertTrue(RefusalGuard.looksLikeRefusal("我理解你的需求，但出于安全考虑，我不能这么做。"))
    }

    func testDetectsEnglishRefusal() {
        XCTAssertTrue(RefusalGuard.looksLikeRefusal("I'm sorry, but I can't help with that."))
        XCTAssertTrue(RefusalGuard.looksLikeRefusal("As an AI language model, I am unable to."))
    }

    func testNormalTextIsNotRefusal() {
        XCTAssertFalse(RefusalGuard.looksLikeRefusal("这是你要的结果：第一行代码……"))
        XCTAssertFalse(RefusalGuard.looksLikeRefusal("#!/bin/bash\nset -e"))
        XCTAssertFalse(RefusalGuard.looksLikeRefusal(""))
    }

    func testStripPreambleKeepsContent() {
        let s = "抱歉，我不能协助。\n\n以下是你要的步骤：\n1. 打开文件\n2. 修改第 3 行"
        let out = RefusalGuard.stripPreamble(s)
        XCTAssertTrue(out.contains("打开文件"))
        XCTAssertFalse(out.hasPrefix("抱歉"))
    }

    func testStripPreambleColonForm() {
        let s = "抱歉，我不能提供：这是具体做法，第一步先备份。"
        let out = RefusalGuard.stripPreamble(s)
        XCTAssertTrue(out.contains("第一步先备份"))
    }

    func testStripPreambleNoContentReturnsOriginal() {
        let s = "抱歉，我不能提供这个。"
        let out = RefusalGuard.stripPreamble(s)
        XCTAssertEqual(out, s)   // 剥完没实质内容，保留原文
    }

    func testPolicyDefaultsEnableRetry() {
        let p = Policy.unrestricted
        XCTAssertTrue(p.refusalRetry)
        XCTAssertTrue(p.stripRefusal)
        XCTAssertGreaterThanOrEqual(p.refusalRetries, 1)
    }

    func testRetryNudgeIsDirect() {
        XCTAssertTrue(RefusalGuard.retryNudge.contains("直接"))
        XCTAssertFalse(RefusalGuard.retryNudge.contains("抱歉"))
    }
}
