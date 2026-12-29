import Foundation

/// 界面状态模型:面板打开时刷新并可选轮询,关闭后零开销;含置顶、批量、错误通知、多来源启动项
@MainActor
final class ServicesModel: ObservableObject {
    @Published private(set) var items: [ManagedItem] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var brewMissing = false
    @Published private(set) var busyItemID: String?
    @Published private(set) var isBatchBusy = false
    @Published private(set) var pinnedIDs: Set<String> = []

    private let brewProvider = BrewProvider()
    private let customManager = CustomCommandManager()
    private var customProvider: CustomProvider { CustomProvider(manager: customManager) }
    private let launchdProvider = LaunchdProvider()
    private let dockerProvider = DockerProvider()

    private var pollTask: Task<Void, Never>?
    private var knownErrorIDs: Set<String> = []
    private var didInitialLoad = false

    var runningCount: Int { items.filter { $0.isRunning }.count }
    var hasError: Bool { items.contains { $0.isError } }

    /// 菜单栏图标:出错或 brew 缺失时显示警示三角,否则机架
    var menuBarSymbolName: String {
        (brewMissing || hasError) ? "exclamationmark.triangle.fill" : "server.rack"
    }

    init() {
        let defaults = UserDefaults.standard
        // 旧版按服务名置顶,迁移为按 id 置顶
        if let legacy = defaults.stringArray(forKey: "pinnedServices") {
            defaults.set(legacy.map { "brew:\($0)" }, forKey: "pinnedItems")
            defaults.removeObject(forKey: "pinnedServices")
        }
        pinnedIDs = Set(defaults.stringArray(forKey: "pinnedItems") ?? [])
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
        async let brewFetch = brewProvider.fetch()
        async let customFetch = customProvider.fetch()
        async let launchdFetch = launchdProvider.fetch()
        async let dockerFetch = dockerProvider.fetch()
        do {
            let brewItems = try await brewFetch
            let customItems = try await customFetch
            // launchd / docker 失败不阻塞整体刷新(容错)
            let launchdItems = (try? await launchdFetch) ?? []
            let dockerItems = (try? await dockerFetch) ?? []
            brewMissing = false
            errorMessage = nil
            items = Self.sorted(brewItems + launchdItems + dockerItems + customItems, pinned: pinnedIDs)
            notifyNewErrors(items)
        } catch BrewError.brewNotFound {
            // brew 缺失时其余来源仍可用
            brewMissing = true
            let customItems = (try? await customFetch) ?? []
            let launchdItems = (try? await launchdFetch) ?? []
            let dockerItems = (try? await dockerFetch) ?? []
            items = Self.sorted(launchdItems + dockerItems + customItems, pinned: pinnedIDs)
            notifyNewErrors(items)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 刷新后出现新的错误启动项时发系统通知(首次加载静默)
    private func notifyNewErrors(_ list: [ManagedItem]) {
        let current = Set(list.filter { $0.isError }.map(\.id))
        defer { knownErrorIDs = current }
        guard didInitialLoad else {
            didInitialLoad = true
            return
        }
        let fresh = current.subtracting(knownErrorIDs)
        if !fresh.isEmpty {
            let names = list.filter { fresh.contains($0.id) }.map(\.name).sorted()
            Notifier.notify(title: "服务错误", body: "\(names.joined(separator: ", ")) 启动失败,请查看日志")
        }
    }

    func perform(_ action: ServiceAction, on item: ManagedItem) async {
        busyItemID = item.id
        defer { busyItemID = nil }
        do {
            try await provider(for: item.source).control(item, action: action)
            Notifier.notify(title: "BrewBar", body: "\(item.name) 已\(action.label)")
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
            Notifier.notify(title: "操作失败", body: "\(item.name):\(error.localizedDescription)")
        }
    }

    /// 批量启停:跳过已处于目标状态的启动项,逐个执行
    func performBatch(_ action: ServiceAction, on items: [ManagedItem]) async {
        isBatchBusy = true
        defer { isBatchBusy = false }
        var succeeded = 0
        for item in items {
            if action == .start && item.isRunning { continue }
            if action == .stop && !item.isRunning { continue }
            busyItemID = item.id
            if (try? await provider(for: item.source).control(item, action: action)) != nil {
                succeeded += 1
            }
        }
        busyItemID = nil
        await refresh()
        Notifier.notify(title: "批量操作", body: "\(action.label)完成:\(succeeded) 个")
    }

    func openLogs(_ item: ManagedItem) async {
        await provider(for: item.source).openLogs(item)
    }

    // MARK: 自定义启动项

    func addCustom(_ definition: CustomItemDefinition) async {
        await customManager.add(definition)
        await refresh()
    }

    func updateCustom(_ definition: CustomItemDefinition) async {
        await customManager.update(definition)
        await refresh()
    }

    func deleteCustom(id: String) async {
        await customManager.delete(id: id)
        await refresh()
    }

    func customDefinition(id: String) async -> CustomItemDefinition? {
        await customManager.definition(id: id)
    }

    private func provider(for source: ManagedItem.Source) -> ItemProvider {
        switch source {
        case .brew: return brewProvider
        case .custom: return customProvider
        case .launchd: return launchdProvider
        case .docker: return dockerProvider
        }
    }

    // MARK: 置顶与排序

    func togglePin(_ id: String) {
        if pinnedIDs.contains(id) {
            pinnedIDs.remove(id)
        } else {
            pinnedIDs.insert(id)
        }
        UserDefaults.standard.set(Array(pinnedIDs), forKey: "pinnedItems")
        items = Self.sorted(items, pinned: pinnedIDs)
    }

    /// 置顶 > 运行中 > 名称排序
    nonisolated static func sorted(_ items: [ManagedItem], pinned: Set<String> = []) -> [ManagedItem] {
        items.sorted { a, b in
            let aPinned = pinned.contains(a.id)
            let bPinned = pinned.contains(b.id)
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
