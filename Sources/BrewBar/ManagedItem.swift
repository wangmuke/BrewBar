import Foundation

/// 统一启动项模型:brew 服务与自定义命令共用同一套行 UI 与操作
struct ManagedItem: Identifiable, Equatable {
    enum Source: String {
        case brew
        case custom
        case launchd
        case docker
    }

    enum Status: String {
        case running
        case stopped
        case error
        case none
    }

    let id: String
    let name: String
    let status: Status
    let detail: String
    let source: Source
    let requiresRoot: Bool
    /// brew 来源专用:保留原始记录,控制时无需重新查询
    let brew: BrewService?
    /// launchd / docker 来源专用:控制所需的引用(launchd 为 plist 路径,docker 为容器名)
    let ref: String?

    var isRunning: Bool { status == .running }
    var isError: Bool { status == .error }
}

extension ManagedItem {
    init(brew service: BrewService) {
        id = "brew:\(service.name)"
        name = service.name
        source = .brew
        requiresRoot = service.requiresRoot
        brew = service
        ref = nil
        detail = service.detailLabel
        switch service.status {
        case "started": status = .running
        case "error": status = .error
        case "stopped": status = .stopped
        default: status = .none
        }
    }

    init(custom definition: CustomItemDefinition, isRunning: Bool, lastExitCode: Int?) {
        id = definition.id
        name = definition.name
        source = .custom
        requiresRoot = false
        brew = nil
        ref = nil
        if isRunning {
            status = .running
            detail = definition.command
        } else if let code = lastExitCode, code != 0 {
            status = .error
            detail = "错误 · 退出码 \(code)"
        } else {
            status = .stopped
            detail = definition.command
        }
    }

    init(launchd service: LaunchdService) {
        id = "launchd:\(service.label)"
        name = service.label
        source = .launchd
        requiresRoot = service.requiresRoot
        brew = nil
        ref = service.path
        detail = service.requiresRoot ? "系统守护 · \(service.domain)" : "用户代理 · \(service.domain)"
        status = service.running ? .running : .stopped
    }

    init(docker container: DockerContainer) {
        id = "docker:\(container.name)"
        name = container.name
        source = .docker
        requiresRoot = false
        brew = nil
        ref = container.name
        detail = "\(container.image) · \(container.status)"
        status = container.state == "running" ? .running : .stopped
    }
}
