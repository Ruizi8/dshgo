import Foundation

/// 运行环境探测：判断当前是不是 TrollStore / 越狱的"脱离沙盒"环境。
public enum Env {

    /// 能读到容器外的东西 → 说明 no-sandbox 权利生效了
    public static var isUnsandboxed: Bool {
        if FileManager.default.isReadableFile(atPath: "/var/mobile") { return true }
        if (try? String(contentsOfFile: "/etc/hosts", encoding: .utf8)) != nil {
            return true
        }
        if (try? FileManager.default.contentsOfDirectory(atPath: "/Applications")) != nil {
            return true
        }
        return false
    }

    /// 可用的文件系统根
    public static var fsRoot: String { isUnsandboxed ? "/" : NSHomeDirectory() }

    /// 人类可读的能力描述
    public static var capabilityText: String {
        if isUnsandboxed {
            return "已脱离沙盒（TrollStore / 越狱）· 可读写 / 全盘"
        }
        return "沙盒内 · 仅 App 容器 + 文件 App 授权目录"
    }

    /// 是否允许 shell 类操作（iOS 始终没有真正的 shell，这里只做能力标记）
    public static var canSpawnProcess: Bool { false }
}
