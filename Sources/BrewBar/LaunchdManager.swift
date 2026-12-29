import AppKit
import Foundation
import Darwin

/// launchd 服务记录(从 plist 解析 + launchctl 状态)
struct LaunchdService: Sendable {
    let label: String
    let path: String
    let domain: String // "gui" 或 "system"
    let requiresRoot: Bool
    let running: Bool
    let stdOut: String?
    let stdErr: String?
}

/// 无状态的 launchd 数据收集器(Sendable,适配 Swift 6 并发)
/// 枚举 LaunchAgents/LaunchDaemons 的 plist,用 launchctl 查询状态与启停
struct LaunchdManager: Sendable {
    static let launchctl = "/bin/launchctl"

    private static var agentDirs: [String] {
        [
            "\(NSHomeDirectory())/Library/LaunchAgents",
            "/Library/LaunchAgents",
            "/Library/LaunchDaemons",
        ]
    }

    /// 枚举所有 plist,解析 Label 与日志路径;daemon 目录需要 root
    static func fetchServices() async throws -> [LaunchdService] {
        let runningLabels = await runningLabelSet()
        let fm = FileManager.default
        var services: [LaunchdService] = []
        for dir in agentDirs {
            guard let entries = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for entry in entries where entry.hasSuffix(".plist") {
                let path = "\(dir)/\(entry)"
                guard let label = plistLabel(path: path) else { continue }
                let isDaemon = dir.hasSuffix("LaunchDaemons")
                let (stdOut, stdErr) = plistLogPaths(path: path)
                services.append(LaunchdService(
                    label: label,
                    path: path,
                    domain: isDaemon ? "system" : "gui",
                    requiresRoot: isDaemon,
                    running: runningLabels.contains(label),
                    stdOut: stdOut,
                    stdErr: stdErr
                ))
            }
        }
        return services
    }

    /// launchctl list 输出中 PID 非 "-" 的 label 集合(即运行中)
    private static func runningLabelSet() async -> Set<String> {
        guard let (output, status) = try? await BrewManager.run(launchctl, ["list"], timeout: 30), status == 0 else {
            return []
        }
        var labels = Set<String>()
        for line in output.split(separator: "\n") {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }
            let pid = cols[0].trimmingCharacters(in: .whitespaces)
            guard pid != "-" else { continue }
            let label = cols[2].trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
            if !label.isEmpty { labels.insert(label) }
        }
        return labels
    }

    /// 启动 / 停止;daemon 通过 osascript 提权
    static func controlService(_ service: LaunchdService, action: ServiceAction) async throws {
        let uid = getuid()
        switch action {
        case .start:
            if service.requiresRoot {
                try await runRoot("launchctl bootstrap system \(shellEscape(service.path))")
            } else {
                let (_, s1) = try await BrewManager.run(launchctl, ["bootstrap", "gui/\(uid)", service.path], timeout: 60)
                if s1 != 0 {
                    // 已加载但未运行:用 kickstart 拉起
                    let (_, s2) = try await BrewManager.run(launchctl, ["kickstart", "-k", "gui/\(uid)/\(service.label)"], timeout: 60)
                    guard s2 == 0 else { throw BrewError.commandFailed("启动 \(service.label) 失败") }
                }
            }
        case .stop:
            if service.requiresRoot {
                try await runRoot("launchctl bootout system/\(shellEscape(service.label))")
            } else {
                let (_, status) = try await BrewManager.run(launchctl, ["bootout", "gui/\(uid)/\(service.label)"], timeout: 60)
                guard status == 0 else { throw BrewError.commandFailed("停止 \(service.label) 失败") }
            }
        case .restart:
            // launchd 无直接 restart:先 bootout 再 bootstrap/kickstart
            if service.requiresRoot {
                try await runRoot("launchctl bootout system/\(shellEscape(service.label)); launchctl bootstrap system \(shellEscape(service.path))")
            } else {
                _ = try? await BrewManager.run(launchctl, ["bootout", "gui/\(uid)/\(service.label)"], timeout: 60)
                let (_, s1) = try await BrewManager.run(launchctl, ["bootstrap", "gui/\(uid)", service.path], timeout: 60)
                if s1 != 0 {
                    let (_, s2) = try await BrewManager.run(launchctl, ["kickstart", "-k", "gui/\(uid)/\(service.label)"], timeout: 60)
                    guard s2 == 0 else { throw BrewError.commandFailed("重启 \(service.label) 失败") }
                }
            }
        }
    }

    /// 打开日志:优先 plist 指定的输出文件,否则打开 plist 本身
    static func openLog(for service: LaunchdService) {
        let fm = FileManager.default
        let candidates = [service.stdOut, service.stdErr].compactMap { $0 }
        if let path = candidates.first(where: { fm.fileExists(atPath: $0) }) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: service.path))
        }
    }

    // MARK: 内部工具

    private static func runRoot(_ shellCommand: String) async throws {
        let script = "do shell script \"\(shellCommand)\" with administrator privileges"
        let (_, status) = try await BrewManager.run("/usr/bin/osascript", ["-e", script], timeout: 300)
        guard status == 0 else { throw BrewError.commandFailed("需要管理员权限的操作失败(可能已取消)") }
    }

    private static func shellEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "'", with: "'\\''")
    }

    private static func plistLabel(path: String) -> String? {
        guard let data = FileManager.default.contents(atPath: path),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any],
              let label = dict["Label"] as? String else { return nil }
        return label
    }

    private static func plistLogPaths(path: String) -> (String?, String?) {
        guard let data = FileManager.default.contents(atPath: path),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any] else { return (nil, nil) }
        return (dict["StandardOutPath"] as? String, dict["StandardErrorPath"] as? String)
    }
}
