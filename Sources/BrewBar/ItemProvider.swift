import Foundation

/// 启动项数据源抽象:brew 服务、自定义命令,以及未来的 docker/pm2 都经此协议接入
protocol ItemProvider: Sendable {
    var source: ManagedItem.Source { get }
    func fetch() async throws -> [ManagedItem]
    func control(_ item: ManagedItem, action: ServiceAction) async throws
    func openLogs(_ item: ManagedItem) async
}

/// brew services 数据源
struct BrewProvider: ItemProvider {
    var source: ManagedItem.Source { .brew }

    func fetch() async throws -> [ManagedItem] {
        try await BrewManager.fetchServices().map(ManagedItem.init(brew:))
    }

    func control(_ item: ManagedItem, action: ServiceAction) async throws {
        guard let service = item.brew else {
            throw BrewError.commandFailed("brew 服务记录缺失")
        }
        try await BrewManager.controlService(service, action: action)
    }

    func openLogs(_ item: ManagedItem) async {
        BrewManager.openLog(for: item.name)
    }
}

/// 自定义命令数据源:进程由 CustomCommandManager 托管
struct CustomProvider: ItemProvider {
    let manager: CustomCommandManager

    var source: ManagedItem.Source { .custom }

    func fetch() async throws -> [ManagedItem] {
        try await manager.fetch()
    }

    func control(_ item: ManagedItem, action: ServiceAction) async throws {
        try await manager.control(item, action: action)
    }

    func openLogs(_ item: ManagedItem) async {
        await manager.openLogs(item)
    }
}

/// launchd 数据源:LaunchAgents / LaunchDaemons plist
struct LaunchdProvider: ItemProvider {
    var source: ManagedItem.Source { .launchd }

    func fetch() async throws -> [ManagedItem] {
        try await LaunchdManager.fetchServices().map(ManagedItem.init(launchd:))
    }

    func control(_ item: ManagedItem, action: ServiceAction) async throws {
        guard let path = item.ref else {
            throw BrewError.commandFailed("launchd 服务记录缺失")
        }
        let service = LaunchdService(
            label: item.name,
            path: path,
            domain: item.requiresRoot ? "system" : "gui",
            requiresRoot: item.requiresRoot,
            running: item.isRunning,
            stdOut: nil,
            stdErr: nil
        )
        try await LaunchdManager.controlService(service, action: action)
    }

    func openLogs(_ item: ManagedItem) async {
        guard let path = item.ref else { return }
        let service = LaunchdService(
            label: item.name, path: path,
            domain: item.requiresRoot ? "system" : "gui",
            requiresRoot: item.requiresRoot, running: item.isRunning,
            stdOut: nil, stdErr: nil
        )
        LaunchdManager.openLog(for: service)
    }
}

/// Docker 数据源:容器启停与日志
struct DockerProvider: ItemProvider {
    var source: ManagedItem.Source { .docker }

    func fetch() async throws -> [ManagedItem] {
        try await DockerManager.fetchContainers().map(ManagedItem.init(docker:))
    }

    func control(_ item: ManagedItem, action: ServiceAction) async throws {
        guard let name = item.ref else {
            throw BrewError.commandFailed("docker 容器记录缺失")
        }
        let container = DockerContainer(name: name, image: "", state: "", status: "")
        try await DockerManager.controlContainer(container, action: action)
    }

    func openLogs(_ item: ManagedItem) async {
        guard let name = item.ref else { return }
        await DockerManager.openLogs(for: DockerContainer(name: name, image: "", state: "", status: ""))
    }
}
