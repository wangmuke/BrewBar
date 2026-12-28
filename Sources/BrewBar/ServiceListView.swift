import SwiftUI

enum FilterKind: String, CaseIterable, Identifiable {
    case all = "全部"
    case running = "运行中"
    case stopped = "已停止"
    case error = "错误"
    var id: String { rawValue }
}

/// 菜单栏下拉面板:头部 + 搜索筛选 + 服务列表 + 底部工具栏
struct ServiceListView: View {
    @StateObject var model: ServicesModel
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var searchText = ""
    @State private var filter: FilterKind = .all
    @AppStorage("autoRefreshOnOpen") private var autoRefreshOnOpen = true

    private let panelWidth: CGFloat = 360
    private let rowHeight: CGFloat = 48
    private let listMaxHeight: CGFloat = 520

    var body: some View {
        VStack(spacing: 0) {
            header
            searchAndFilter
            if let errorMessage = model.errorMessage, !model.services.isEmpty {
                errorBanner(errorMessage)
            }
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: panelWidth)
        .task {
            launchAtLogin = LoginItem.isEnabled
            model.beginSession()
        }
        .background(
            PanelLifecycleObserver(
                onOpen: { Task { @MainActor in model.beginSession() } },
                onClose: { Task { @MainActor in model.endSession() } }
            )
        )
    }

    // MARK: 头部

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Homebrew 服务")
                    .font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await model.refresh() }
            } label: {
                if model.isLoading || model.isBatchBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                }
            }
            .buttonStyle(.borderless)
            .help("刷新状态")
            .disabled(model.isLoading || model.isBatchBusy)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var subtitle: String {
        if model.brewMissing { return "未找到 Homebrew" }
        if model.isLoading && model.services.isEmpty { return "正在读取…" }
        return "\(model.services.count) 个服务 · \(model.runningCount) 个运行中"
    }

    // MARK: 搜索与筛选

    private var searchAndFilter: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("搜索服务", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("清除搜索")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))

            Picker("筛选", selection: $filter) {
                ForEach(FilterKind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// 搜索 + 筛选后的可见服务
    private var visibleServices: [BrewService] {
        model.services.filter { service in
            let matchesSearch = searchText.isEmpty || service.name.localizedCaseInsensitiveContains(searchText)
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .running: matchesFilter = service.isRunning
            case .stopped: matchesFilter = !service.isRunning && !service.isError
            case .error: matchesFilter = service.isError
            }
            return matchesSearch && matchesFilter
        }
    }

    // MARK: 内容区

    @ViewBuilder
    private var content: some View {
        if model.brewMissing {
            statePanel(
                icon: "exclamationmark.triangle",
                title: "未找到 Homebrew",
                hint: "请确认 brew 已安装,或检查 /opt/homebrew/bin/brew"
            )
        } else if model.isLoading && model.services.isEmpty {
            VStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在读取服务状态…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
        } else if let errorMessage = model.errorMessage, model.services.isEmpty {
            statePanel(icon: "exclamationmark.triangle", title: "读取失败", hint: errorMessage)
        } else if model.services.isEmpty {
            statePanel(
                icon: "shippingbox",
                title: "暂无服务",
                hint: "安装带服务的公式后(如 redis、nginx),这里会显示"
            )
        } else if visibleServices.isEmpty {
            statePanel(icon: "magnifyingglass", title: "无匹配服务", hint: "调整搜索或筛选条件")
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(visibleServices) { service in
                        ServiceRow(
                            service: service,
                            isBusy: model.busyServiceName == service.name,
                            isPinned: model.pinnedNames.contains(service.name),
                            onAction: { action in
                                Task { await model.perform(action, on: service) }
                            },
                            onTogglePin: {
                                model.togglePin(service.name)
                            }
                        )
                        if service != visibleServices.last {
                            Divider()
                        }
                    }
                }
            }
            .frame(height: listHeight)
        }
    }

    /// 列表高度随可见服务数量精确撑开,超出上限才出现滚动条
    private var listHeight: CGFloat {
        let count = visibleServices.count
        guard count > 0 else { return 140 }
        let contentHeight = CGFloat(count) * rowHeight + CGFloat(count - 1)
        return min(contentHeight, listMaxHeight)
    }

    private func statePanel(icon: String, title: String, hint: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Text(hint)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 140)
        .padding(.horizontal, 24)
    }

    private func errorBanner(_ message: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 10))
                Text(message)
                    .font(.system(size: 11))
                    .lineLimit(2)
                Spacer()
                Button {
                    model.dismissError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10))
                }
                .buttonStyle(.borderless)
                .help("关闭")
            }
            .foregroundStyle(.red.opacity(0.9))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Divider()
        }
    }

    // MARK: 底部

    private var footer: some View {
        HStack(spacing: 12) {
            Text("\(model.services.count) 个服务")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            Menu {
                Button(launchAtLogin ? "关闭自动启动" : "开机自动启动") {
                    do {
                        try LoginItem.setEnabled(!launchAtLogin)
                        launchAtLogin = LoginItem.isEnabled
                    } catch {
                        model.errorMessage = "登录项设置失败:\(error.localizedDescription)"
                    }
                }
                Button(autoRefreshOnOpen ? "关闭打开时自动刷新" : "打开时自动刷新") {
                    autoRefreshOnOpen.toggle()
                }
                Divider()
                Button("启动全部(当前筛选)") { batch(.start) }
                Button("停止全部(当前筛选)") { batch(.stop) }
                    .disabled(visibleServices.isEmpty)
                Divider()
                Button("退出") {
                    NSApplication.shared.terminate(nil)
                }
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("设置")

            Button("退出") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// 批量操作前弹窗确认
    private func batch(_ action: ServiceAction) {
        let targets = visibleServices
        guard !targets.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = action == .start ? "批量启动" : "批量停止"
        alert.informativeText = "将对当前筛选中的 \(targets.count) 个服务执行\(action.label)"
        alert.addButton(withTitle: "继续")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            Task { await model.performBatch(action, on: targets) }
        }
    }
}