import AppKit
import Foundation

/// Docker 容器记录(来自 docker ps --format json)
struct DockerContainer: Sendable {
    let name: String
    let image: String
    let state: String
    let status: String
}

/// 无状态的 docker 命令执行器(Sendable,适配 Swift 6 并发)
struct DockerManager: Sendable {
    /// 按常见安装路径查找 docker,找不到返回 nil
    static var dockerPath: String? {
        for path in ["/opt/homebrew/bin/docker", "/usr/local/bin/docker", "/usr/bin/docker"] {
            if FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return nil
    }

    /// docker 未安装时返回空列表(不抛错,避免面板整体报错)
    static func fetchContainers() async throws -> [DockerContainer] {
        guard let docker = dockerPath else { return [] }
        let (output, status) = try await BrewManager.run(docker, ["ps", "-a", "--format", "json"], timeout: 30)
        guard status == 0 else { throw BrewError.commandFailed(output.isEmpty ? "docker ps 执行失败" : output) }
        return parseContainers(output)
    }

    static func controlContainer(_ container: DockerContainer, action: ServiceAction) async throws {
        guard let docker = dockerPath else { throw BrewError.brewNotFound }
        let verb: String
        switch action {
        case .start: verb = "start"
        case .stop: verb = "stop"
        case .restart: verb = "restart"
        }
        let (_, status) = try await BrewManager.run(docker, [verb, container.name], timeout: 60)
        guard status == 0 else { throw BrewError.commandFailed("\(verb) \(container.name) 失败") }
    }

    /// 在终端窗口查看日志(docker logs 输出到 Terminal)
    static func openLogs(for container: DockerContainer) async {
        let script = "tell application \"Terminal\" to do script \"docker logs --tail 200 -f \(container.name)\""
        _ = try? await BrewManager.run("/usr/bin/osascript", ["-e", script], timeout: 30)
    }

    // MARK: 解析

    /// docker ps --format json 输出为 NDJSON(每行一个 JSON 对象)
    private static func parseContainers(_ output: String) -> [DockerContainer] {
        var containers: [DockerContainer] = []
        for line in output.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let name = obj["Names"] as? String,
                  let image = obj["Image"] as? String,
                  let state = obj["State"] as? String else { continue }
            let status = obj["Status"] as? String ?? ""
            containers.append(DockerContainer(name: name, image: image, state: state, status: status))
        }
        return containers
    }
}
