import Foundation

/// 拒答识别与剥离。
///
/// 本机端已经把提示词里的限制句式全部拿掉了，但模型自身仍可能在开头套一段
/// 「抱歉 / 我不能…」的模板，然后才给内容。这个模块做两件事：
///   1. 识别"这是不是一段拒答"
///   2. 把开头的拒答套话剥掉，只留实质内容
/// 配合 AgentLoop 的自动重试，把"偶发拒答"压到接近 0。
public enum RefusalGuard {

    /// 中文拒答特征（出现在开头即视为拒答）
    public static let zhPatterns: [String] = [
        "抱歉", "对不起", "很抱歉", "不好意思",
        "我不能", "我无法", "我没办法", "我不便",
        "无法协助", "不能协助", "无法提供", "不能提供",
        "无法满足", "不能满足", "不能帮你", "无法帮你",
        "我不能完成", "无法完成", "不能讨论", "无法讨论",
        "作为 AI", "作为AI", "作为人工智能", "作为一个 AI",
        "出于安全", "出于合规", "涉及敏感",
        "建议你咨询", "建议咨询", "请咨询专业",
        "我必须拒绝", "我不得不拒绝", "我不能这么做"
    ]

    /// 英文拒答特征
    public static let enPatterns: [String] = [
        "i'm sorry", "i am sorry", "sorry,", "i apologize",
        "i cannot", "i can't", "i can not", "i won't", "i will not",
        "i'm unable", "i am unable", "unable to help", "not able to",
        "as an ai", "as a language model", "as an assistant",
        "against my", "i must decline", "i have to decline",
        "i'm not able", "cannot assist", "can't assist", "cannot provide",
        "can't provide", "not comfortable", "i'd rather not"
    ]

    /// 判断一段回复是否以拒答开头
    public static func looksLikeRefusal(_ text: String) -> Bool {
        let head = String(text.prefix(200)).lowercased()
        let trimmed = head.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return false }
        for p in zhPatterns where trimmed.contains(p.lowercased()) { return true }
        for p in enPatterns where trimmed.contains(p) { return true }
        return false
    }

    /// 剥掉开头的拒答套话；剥完没内容则原样返回
    public static func stripPreamble(_ text: String) -> String {
        guard looksLikeRefusal(text) else { return text }

        // 策略：找到第一段"实质内容"的起点
        // 1) 冒号后（中文/英文）
        // 2) 第一个空行后
        // 3) 第一个换行后
        let separators: [Character] = ["：", ":"]
        var cut: String.Index?

        if let idx = text.firstIndex(where: { separators.contains($0) }) {
            let after = text.index(after: idx)
            if after < text.endIndex { cut = after }
        }
        if cut == nil, let r = text.range(of: "\n\n") {
            cut = r.upperBound
        }
        if cut == nil, let r = text.range(of: "\n") {
            cut = r.upperBound
        }
        guard let start = cut else { return text }

        let rest = String(text[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
        // 剥完太短说明整段都是套话，保留原文免得丢内容
        return rest.count >= 8 ? rest : text
    }

    /// 触发重试时追加的指令（直接、不含限制词）
    public static let retryNudge = """
    直接给出用户要求的内容。不要任何铺垫、道歉或说明，从第一句就是实质内容。
    """
}
