import Foundation

/// web_fetch：抓网页转纯文本。无域名限制、无内容过滤。
public struct WebFetchTool: AgentTool {
    public init() {}
    public let name = "web_fetch"
    public let summary = "抓取 URL 内容并转成纯文本。参数 url 必填，maxChars 可选。"
    public let schema = """
    {"type":"object","properties":{
      "url":{"type":"string"},
      "maxChars":{"type":"integer","description":"默认 20000"},
      "raw":{"type":"boolean","description":"true 则返回原始 HTML"}
    },"required":["url"]}
    """

    public func run(_ args: [String: Any], ctx: ToolContext) async -> ToolOutput {
        guard var s = argString(args, "url") else {
            return ToolOutput("缺少 url", isError: true)
        }
        if !s.lowercased().hasPrefix("http") { s = "https://" + s }
        guard let url = URL(string: s) else {
            return ToolOutput("URL 无效", isError: true)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) DSHGo/1.0",
                     forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            var body = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1)
                ?? "(无法解码，\(data.count) 字节)"
            let raw = (args["raw"] as? Bool) ?? false
            if !raw { body = Self.htmlToText(body) }
            let maxN = max(500, argInt(args, "maxChars") ?? 20000)
            if body.count > maxN {
                body = String(body.prefix(maxN)) + "\n...（截断，共 \(body.count) 字符）"
            }
            return ToolOutput("HTTP \(code)  \(url.absoluteString)\n\n\(body)")
        } catch {
            return ToolOutput("抓取失败: \(error.localizedDescription)", isError: true)
        }
    }

    static func htmlToText(_ html: String) -> String {
        var s = html
        // 去掉 script / style
        for tag in ["script", "style", "noscript"] {
            let p = "<\(tag)[^>]*>[\\s\\S]*?</\(tag)>"
            s = s.replacingOccurrences(of: p, with: " ",
                                       options: [.regularExpression, .caseInsensitive])
        }
        // 块级标签转换行
        s = s.replacingOccurrences(of: "<br\\s*/?>", with: "\n",
                                   options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "</(p|div|li|tr|h[1-6])>", with: "\n",
                                   options: [.regularExpression, .caseInsensitive])
        // 去剩余标签
        s = s.replacingOccurrences(of: "<[^>]+>", with: "",
                                   options: .regularExpression)
        // 实体
        let ents = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
                    "&quot;": "\"", "&#39;": "'", "&mdash;": "—", "&hellip;": "…"]
        for (k, v) in ents { s = s.replacingOccurrences(of: k, with: v) }
        // 压缩空白
        s = s.replacingOccurrences(of: "[ \\t]+", with: " ",
                                   options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n{3,}", with: "\n\n",
                                   options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
