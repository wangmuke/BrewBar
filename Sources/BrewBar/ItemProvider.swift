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