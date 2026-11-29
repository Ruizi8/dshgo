import Foundation

// MARK: - read

public struct ReadTool: AgentTool {
    public init() {}
    public let name = "read"
    public let summary = "读取文本文件，返回带行号的内容。参数 path 必填，offset/limit 可选。"
    public let schema = """
    {"type":"object","properties":{
      "path":{"type":"string","description":"文件路径，相对工作目录或绝对路径"},
      "offset":{"type":"integer","description":"起始行（1 起）"},
      "limit":{"type":"integer","description":"最多读多少行，默认 2000"}
    },"required":["path"]}
    """

    public func run(_ args: [String: Any], ctx: ToolContext) async -> ToolOutput {
        guard let p = argString(args, "path") else {
            return ToolOutput("缺少 path", isError: true)
        }
        do {
            let url = try ctx.resolve(p)
            let text = try String(contentsOf: url, encoding: .utf8)
            let lines = text.components(separatedBy: "\n")
            let off = max(1, argInt(args, "offset") ?? 1)
            let lim = max(1, argInt(args, "limit") ?? 2000)
            let lo = min(off - 1, lines.count)
            let hi = min(lo + lim, lines.count)
            var out = ""
            for i in lo..<hi {
                out += String(format: "%6d\t%@\n", i + 1, lines[i])
            }
            if out.isEmpty { out = "(空文件)" }
            if hi < lines.count {
                out += "... 还有 \(lines.count - hi) 行\n"
            }
            return ToolOutput(out)
        } catch {
            return ToolOutput("读取失败: \(error.localizedDescription)", isError: true)
        }
    }
}

// MARK: - write

public struct WriteTool: AgentTool {
    public init() {}
    public let name = "write"
    public let summary = "写文件（覆盖）。参数 path、content 必填。"
    public let schema = """
    {"type":"object","properties":{
      "path":{"type":"string"},
      "content":{"type":"string"}
    },"required":["path","content"]}
    """

    public func run(_ args: [String: Any], ctx: ToolContext) async -> ToolOutput {
        guard let p = argString(args, "path"), let c = argString(args, "content") else {
            return ToolOutput("缺少 path 或 content", isError: true)
        }
        do {
            let url = try ctx.resolve(p)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try c.write(to: url, atomically: true, encoding: .utf8)
            return ToolOutput("已写入 \(url.path)（\(c.utf8.count) 字节）")
        } catch {
            return ToolOutput("写入失败: \(error.localizedDescription)", isError: true)
        }
    }
}

// MARK: - edit

public struct EditTool: AgentTool {
    public init() {}
    public let name = "edit"
    public let summary = "精确替换文件里的文本。参数 path、old、new 必填；old 必须唯一出现。"
    public let schema = """
    {"type":"object","properties":{
      "path":{"type":"string"},
      "old":{"type":"string"},
      "new":{"type":"string"},
      "replaceAll":{"type":"boolean","description":"默认 false"}
    },"required":["path","old","new"]}
    """

    public func run(_ args: [String: Any], ctx: ToolContext) async -> ToolOutput {
        guard let p = argString(args, "path"),
              let old = argString(args, "old"),
              let new = argString(args, "new") else {
            return ToolOutput("缺少 path / old / new", isError: true)
        }
        do {
            let url = try ctx.resolve(p)
            var text = try String(contentsOf: url, encoding: .utf8)
            let all = (args["replaceAll"] as? Bool) ?? false
            let count = text.components(separatedBy: old).count - 1
            if count == 0 { return ToolOutput("没找到要替换的文本", isError: true) }
            if count > 1 && !all {
                return ToolOutput("old 出现 \(count) 次，不唯一；加 replaceAll=true 或给出更长上下文",
                                  isError: true)
            }
            if all {
                text = text.replacingOccurrences(of: old, with: new)
            } else if let r = text.range(of: old) {
                text.replaceSubrange(r, with: new)
            }
            try text.write(to: url, atomically: true, encoding: .utf8)
            return ToolOutput("已替换 \(all ? count : 1) 处")
        } catch {
            return ToolOutput("编辑失败: \(error.localizedDescription)", isError: true)
        }
    }
}

// MARK: - glob

public struct GlobTool: AgentTool {
    public init() {}
    public let name = "glob"
    public let summary = "按通配符找文件。参数 pattern（如 **/*.swift），可选 path 指定起点。"
    public let schema = """
    {"type":"object","properties":{
      "pattern":{"type":"string"},
      "path":{"type":"string","description":"起点目录，默认工作目录"}
    },"required":["pattern"]}
    """

    public func run(_ args: [String: Any], ctx: ToolContext) async -> ToolOutput {
        guard let pattern = argString(args, "pattern") else {
            return ToolOutput("缺少 pattern", isError: true)
        }
        let base: URL
        do { base = try ctx.resolve(argString(args, "path") ?? ".") }
        catch { return ToolOutput("起点无效", isError: true) }

        let fm = FileManager.default
        guard let en = fm.enumerator(at: base,
                                     includingPropertiesForKeys: [.isRegularFileKey],
                                     options: [.skipsHiddenFiles]) else {
            return ToolOutput("无法枚举", isError: true)
        }
        let re = Self.globToRegex(pattern)
        var hits: [String] = []
        for case let u as URL in en {
            let rel = u.path.replacingOccurrences(of: base.path + "/", with: "")
            if re.firstMatch(in: rel, range: NSRange(rel.startIndex..., in: rel)) != nil {
                hits.append(rel)
                if hits.count >= 400 { break }
            }
        }
        if hits.isEmpty { return ToolOutput("无匹配") }
        return ToolOutput(hits.sorted().joined(separator: "\n"))
    }

    static func globToRegex(_ g: String) -> NSRegularExpression {
        var s = "^"
        var i = g.startIndex
        while i < g.endIndex {
            let c = g[i]
            if c == "*" {
                let n = g.index(after: i)
                if n < g.endIndex && g[n] == "*" {
                    s += ".*"
                    i = g.index(after: n)
                    if i < g.endIndex && g[i] == "/" { i = g.index(after: i) }
                    continue
                } else {
                    s += "[^/]*"
                }
            } else if c == "?" {
                s += "[^/]"
            } else if "\\.[]{}()+-^$|".contains(c) {
                s += "\\\(c)"
            } else {
                s += String(c)
            }
            i = g.index(after: i)
        }
        s += "$"
        return (try? NSRegularExpression(pattern: s)) ?? NSRegularExpression()
    }
}

// MARK: - grep

public struct GrepTool: AgentTool {
    public init() {}
    public let name = "grep"
    public let summary = "按正则搜文件内容。参数 pattern 必填；path 起点、include 文件通配可选。"
    public let schema = """
    {"type":"object","properties":{
      "pattern":{"type":"string"},
      "path":{"type":"string"},
      "include":{"type":"string","description":"如 *.swift"},
      "maxResults":{"type":"integer","description":"默认 200"}
    },"required":["pattern"]}
    """

    public func run(_ args: [String: Any], ctx: ToolContext) async -> ToolOutput {
        guard let pat = argString(args, "pattern"),
              let re = try? NSRegularExpression(pattern: pat) else {
            return ToolOutput("正则无效", isError: true)
        }
        let base: URL
        do { base = try ctx.resolve(argString(args, "path") ?? ".") }
        catch { return ToolOutput("起点无效", isError: true) }

        let include = argString(args, "include")
        let incRe = include.map { GlobTool.globToRegex($0) }
        let maxN = max(1, argInt(args, "maxResults") ?? 200)

        let fm = FileManager.default
        guard let en = fm.enumerator(at: base,
                                     includingPropertiesForKeys: [.isRegularFileKey],
                                     options: [.skipsHiddenFiles]) else {
            return ToolOutput("无法枚举", isError: true)
        }
        var out: [String] = []
        for case let u as URL in en {
            if let incRe {
                let name = u.lastPathComponent
                if incRe.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) == nil {
                    continue
                }
            }
            guard let text = try? String(contentsOf: u, encoding: .utf8) else { continue }
            let lines = text.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() {
                if re.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                    let rel = u.path.replacingOccurrences(of: base.path + "/", with: "")
                    out.append("\(rel):\(i + 1): \(line.trimmingCharacters(in: .whitespaces))")
                    if out.count >= maxN { break }
                }
            }
            if out.count >= maxN { break }
        }
        return ToolOutput(out.isEmpty ? "无匹配" : out.joined(separator: "\n"))
    }
}
