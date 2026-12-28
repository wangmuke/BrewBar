import Foundation

/// 界面状态模型:面板打开时刷新并可选轮询,关闭后零开销;含置顶、批量、错误通知
@MainActor
final class ServicesModel: ObservableObject {
    @Published private(set) var services: [BrewService] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var brewMissing = false
    @Published private(set) var busyServiceName: String?
    @Published private(set) var isBatchBusy = false
    @Published private(set) var pinnedNames: Set<String> = []

    private var pollTask: Task<Void, Never>?
    private var knownErrorNames: Set<String> = []
    private var didInitialLoad = false

    var runningCount: Int { services.filter { $0.isRunning }.count }
    var hasError: Bool { services.contains { $0.isError } }

    /// 菜单栏图标:出错或 brew 缺失时显示警示三角,否则机架
    var menuBarSymbolName: String {
        (brewMissing || hasError) ? "exclamationmark.triangle.fill" : "server.rack"
    }

    init() {
        pinnedNames = Set(UserDefaults.standard.stringArray(forKey: "pinnedServices") ?? [])
    }

    func dismissError() { errorMessage = nil }

    /// 面板打开:立即刷新;若开启自动刷新,每 10 秒轮询一次
    func beginSession() {
        Task { await refresh() }
        pollTask?.cancel()
        guard UserDefaults.standard.bool(forKey: "autoRefreshOnOpen") else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                if Task.isCancelled { break }
                await self?.refresh()
            }
        }
    }

    /// 面板关闭:停止轮询
    func endSession() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = ServicesModel.sorted(try await BrewManager.fetchServices(), pinned: pinnedNames)
            services = fetched
            errorMessage = nil
            brewMissing = false
            notifyNewErrors(fetched)
        } catch BrewError.brewNotFound {
            brewMissing = true
            services = []
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 刷新后出现新的错误服务时发系统通知(首次加载静默)
    private func notifyNewErrors(_ list: [BrewService]) {
        let current = Set(list.filter { $0.isError }.map(\.name))
        defer { knownErrorNames = current }
        guard didInitialLoad else {
            didInitialLoad = true
            return
        }
        let fresh = current.subtracting(knownErrorNames)
        if !fresh.isEmpty {
            Notifier.notify(title: "服务错误", body: "\(fresh.sorted().joined(separator: ", ")) 启动失败,请查看日志")
        }
    }

    func perform(_ action: ServiceAction, on service: BrewService) async {
        busyServiceName = service.name
        defer { busyServiceName = nil }
        do {
            try await BrewManager.controlService(service, action: action)
            Notifier.notify(title: "Brew Services", body: "\(service.name) 已\(action.label)")
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
            Notifier.notify(title: "操作失败", body: "\(service.name):\(error.localizedDescription)")
        }
    }

    /// 批量启停:跳过已处于目标状态的服务,逐个执行
    func performBatch(_ action: ServiceAction, on services: [BrewService]) async {
        isBatchBusy = true
        defer { isBatchBusy = false }
        var succeeded = 0
        for service in services {
            if action == .start && service.isRunning { continue }
            if action == .stop && !service.isRunning { continue }
            busyServiceName = service.name
            if (try? await BrewManager.controlService(service, action: action)) != nil {
                succeeded += 1
            }
        }
        busyServiceName = nil
        await refresh()
        Notifier.notify(title: "批量操作", body: "\(action.label)完成:\(succeeded) 个服务")
    }

    func togglePin(_ name: String) {
        if pinnedNames.contains(name) {
            pinnedNames.remove(name)
        } else {
            pinnedNames.insert(name)
        }
        UserDefaults.standard.set(Array(pinnedNames), forKey: "pinnedServices")
        services = ServicesModel.sorted(services, pinned: pinnedNames)
    }

    /// 置顶 > 运行中 > 名称排序
    nonisolated static func sorted(_ services: [BrewService], pinned: Set<String> = []) -> [BrewService] {
        services.sorted { a, b in
            let aPinned = pinned.contains(a.name)
            let bPinned = pinned.contains(b.name)
            if aPinned != bPinned { return aPinned }
            if a.isRunning != b.isRunning { return a.isRunning }
            return a.name < b.name
        }
    }
}

extension ServiceAction {
    var label: String {
        switch self {
        case .start: return "启动"
        case .stop: return "停止"
        case .restart: return "重启"
        }
    }
}