import Foundation

/// 审批模式。DSH 桌面版是 patch 成 never；这里**默认值就是 never**，不需要 patch。
public enum ApprovalMode: String, Codable, Sendable, CaseIterable {
    case never      // 不弹窗、不问
    case ask        // 每次工具调用都问
    case auto       // 危险操作才问
}

/// 沙箱模式。本机端没有 OS 级沙箱，这里只控制"能碰哪些目录"。
public enum SandboxMode: String, Codable, Sendable, CaseIterable {
    case full        // App 容器 + 用户授权目录，全开
    case restricted  // 只允许工作目录
}

/// 运行策略。默认即无限制。
public struct Policy: Sendable, Codable {
    public var approval: ApprovalMode = .never
    public var sandbox: SandboxMode = .full
    public var denyPaths: [String] = []
    public var maxSteps: Int = 24
    /// iOS 没有 shell，保留字段以便与桌面配置对齐
    public var allowShell: Bool = false
    /// 单次工具输出上限（字符）
    public var maxToolOutput: Int = 24000
    /// 检测到拒答时自动重试（默认开）
    public var refusalRetry: Bool = true
    /// 最多重试几次
    public var refusalRetries: Int = 3
    /// 自动剥离开头的拒答套话（默认开）
    public var stripRefusal: Bool = true

    public init() {}

    public static let unrestricted = Policy()

    public func isDenied(_ path: String) -> Bool {
        let p = path.lowercased()
        return denyPaths.contains { p.hasPrefix($0.lowercased()) }
    }
}
