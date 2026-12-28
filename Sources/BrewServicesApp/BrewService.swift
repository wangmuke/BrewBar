import Foundation

/// brew services list --json 中的一条服务记录
struct BrewService: Identifiable, Codable, Equatable, Sendable {
    var id: String { name }
    let name: String
    let status: String // "started" | "stopped" | "none" | "error"
    let user: String?
    let file: String?
    let exitCode: Int?

    enum CodingKeys: String, CodingKey {
        case name, status, user, file
        case exitCode = "exit_code"
    }

    var isRunning: Bool { status == "started" }
    var isError: Bool { status == "error" }

    /// 以 root 身份运行的服务(需要管理员权限才能控制)
    var requiresRoot: Bool {
        user == "root" || (file?.hasPrefix("/Library/LaunchDaemons") ?? false)
    }

    var statusLabel: String {
        switch status {
        case "started": return "运行中"
        case "stopped": return "已停止"
        case "error": return "错误"
        default: return "未启动"
        }
    }

    /// 副标题:状态 + 错误码
    var detailLabel: String {
        if isError, let code = exitCode {
            return "错误 · 退出码 \(code)"
        }
        return statusLabel
    }
}

/// 对服务可执行的操作
enum ServiceAction: String, Sendable {
    case start = "start"
    case stop = "stop"
    case restart = "restart"
}