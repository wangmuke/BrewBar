import Foundation

/// 界面状态模型:仅在面板打开或手动刷新时调用 brew,无常驻轮询,保证低内存与稳定
@MainActor
final class ServicesModel: ObservableObject {
    @Published private(set) var services: [BrewService] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var brewMissing = false
    @Published private(set) var busyServiceName: String?

    var runningCount: Int { services.filter { $0.isRunning }.count }

    func dismissError() { errorMessage = nil }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = try await BrewManager.fetchServices()
            services = Self.sorted(fetched)
            errorMessage = nil
            brewMissing = false
        } catch BrewError.brewNotFound {
            brewMissing = true
            services = []
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func perform(_ action: ServiceAction, on service: BrewService) async {
        busyServiceName = service.name
        defer { busyServiceName = nil }
        do {
            try await BrewManager.controlService(service, action: action)
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 运行中的服务排在前面,其余按名称排序
    nonisolated static func sorted(_ services: [BrewService]) -> [BrewService] {
        services.sorted { a, b in
            if a.isRunning != b.isRunning { return a.isRunning }
            return a.name < b.name
        }
    }
}