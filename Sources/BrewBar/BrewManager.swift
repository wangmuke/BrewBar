import AppKit
import Foundation

enum BrewError: Error, LocalizedError {
    case brewNotFound
    case commandFailed(String)
    case timedOut

    var errorDescription: String? {
        switch self {
        case .brewNotFound:
            return "未找到 Homebrew,请确认已安装 brew"
        case .commandFailed(let message):
            return message
        case .timedOut:
            return "命令执行超时,已终止"
        }
    }
}

/// 线程安全的数据收集盒,供并发闭包写入命令输出
private final class DataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func replace(_ newData: Data) {
        lock.withLock { data = newData }
    }

    func snapshot() -> Data {
        lock.withLock { data }
    }
}

/// 无状态的 brew 命令执行器(Sendable,适配 Swift 6 并发)
struct BrewManager: Sendable {
    /// 按常见安装路径查找 brew,找不到返回 nil
    static var brewPath: String? {
        for path in ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"] {
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return nil
    }

    static func fetchServices() async throws -> [BrewService] {
        guard let brew = brewPath else { throw BrewError.brewNotFound }
        let (output, status) = try await run(brew, ["services", "list", "--json"], timeout: 60)
        guard status == 0 else {
            let message = output.trimmingCharacters(in: .whitespacesAndNewlines)
            throw BrewError.commandFailed(message.isEmpty ? "brew services list 执行失败" : message)
        }
        guard let data = output.data(using: .utf8) else {
            throw BrewError.commandFailed("无法解析 brew 输出")
        }
        return (try? JSONDecoder().decode([BrewService].self, from: data)) ?? []
    }

    /// 启动 / 停止 / 重启服务;root 服务通过 osascript 请求管理员权限
    static func controlService(_ service: BrewService, action: ServiceAction) async throws {
        guard let brew = brewPath else { throw BrewError.brewNotFound }
        if service.requiresRoot {
            // 转义单引号,避免命令注入
            let escaped = service.name.replacingOccurrences(of: "'", with: "'\\''")
            let script = "do shell script \"\(brew) services \(action.rawValue) '\(escaped)'\" with administrator privileges"
            let (_, status) = try await run("/usr/bin/osascript", ["-e", script], timeout: 300)
            guard status == 0 else {
                throw BrewError.commandFailed("需要管理员权限的操作失败(可能已取消)")
            }
        } else {
            let (_, status) = try await run(brew, ["services", action.rawValue, service.name], timeout: 120)
            guard status == 0 else {
                throw BrewError.commandFailed("\(action.rawValue) \(service.name) 执行失败")
            }
        }
    }

    /// 打开服务日志(找不到时打开日志目录)
    static func openLog(for serviceName: String) {
        let logDir = "/opt/homebrew/var/log"
        let baseName = serviceName.components(separatedBy: "@").first ?? serviceName
        let candidates = [
            "\(logDir)/\(serviceName).log",
            "\(logDir)/\(serviceName)/output.log",
            "\(logDir)/\(baseName).log",
        ]
        let fm = FileManager.default
        if let path = candidates.first(where: { fm.fileExists(atPath: $0) }) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: logDir))
        }
    }

    /// 执行外部命令,带超时保护;stdout / stderr 分开收集,避免警告污染 JSON
    static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval) async throws -> (String, Int32) {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.environment = [
                    "PATH": "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
                    "HOME": NSHomeDirectory(),
                ]
                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe

                let queue = DispatchQueue.global(qos: .utility)
                let group = DispatchGroup()
                let outBox = DataBox()
                let errBox = DataBox()
                group.enter()
                queue.async {
                    outBox.replace(outPipe.fileHandleForReading.readDataToEndOfFile())
                    group.leave()
                }
                group.enter()
                queue.async {
                    errBox.replace(errPipe.fileHandleForReading.readDataToEndOfFile())
                    group.leave()
                }

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                let deadline = Date().addingTimeInterval(timeout)
                while process.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.05)
                }
                if process.isRunning {
                    process.terminate()
                    // SIGTERM 被忽略时 3 秒后 SIGKILL,避免 waitUntilExit 永久挂起
                    let killDeadline = Date().addingTimeInterval(3)
                    while process.isRunning && Date() < killDeadline {
                        Thread.sleep(forTimeInterval: 0.05)
                    }
                    if process.isRunning {
                        kill(process.processIdentifier, SIGKILL)
                    }
                    process.waitUntilExit()
                    group.wait()
                    continuation.resume(throwing: BrewError.timedOut)
                    return
                }
                process.waitUntilExit()
                group.wait()

                let text = String(data: outBox.snapshot(), encoding: .utf8) ?? ""
                let errText = String(data: errBox.snapshot(), encoding: .utf8) ?? ""
                // 失败时把 stderr 一并带上,便于定位问题
                let combined = process.terminationStatus == 0 ? text : (text + "\n" + errText).trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: (combined, process.terminationStatus))
            }
        }
    }
}
