import SwiftUI

enum FilterKind: String, CaseIterable, Identifiable {
    case all = "全部"
    case running = "运行中"
    case stopped = "已停止"
    case error = "错误"
    var id: String { rawValue }
}

/// 编辑器状态:添加或编辑一个自定义启动项
struct ItemEditor: Identifiable {
    var definition: CustomItemDefinition
    var isAdding: Bool
    var id: String { definition.id }
}

/// 菜单栏下拉面板:顶部栏 + 搜索筛选 + 分组卡片列表 + 底部动作栏
struct ServiceListView: View {
    @StateObject var model: ServicesModel
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var searchText = ""
    @State private var filter: FilterKind = .all
    @State private var editor: ItemEditor?
    @State private var showSettings = false
    @AppStorage("autoRefreshOnOpen") private var autoRefreshOnOpen = true
    @AppStorage("autoStartCustomOnLaunch") private var autoStartCustomOnLaunch = true

    private let panelWidth: CGFloat = 360
    private let listMaxHeight: CGFloat = 520

    var body: some View {
        VStack(spacing: 0) {
            header
            searchAndFilter
            if let errorMessage = model.errorMessage, !model.items.isEmpty {
                errorBanner(errorMessage)
            }
            content
            Divider()
            footer
        }
        .frame(width: panelWidth)
        .animation(.easeInOut(duration: 0.2), value: showSettings)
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

    // MARK: 顶部栏

    private var header: some View {
        HStack(spacing: 8) {
            Text("BrewBar")
                .font(.system(size: 15, weight: .semibold))
            Text(appVersion)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            statusPill
            Button {
                showSettings.toggle()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12))
                    .foregroundStyle(showSettings ? Color.accentColor : Color.secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        Circle().fill(Color.primary.opacity(showSettings ? 0.1 : 0.05))
                    )
            }
            .buttonStyle(.plain)
            .help("设置")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
    }

    /// 状态胶囊:错误红 / 运行中绿 / 其余灰
    private var statusPill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(pillColor)
                .frame(width: 6, height: 6)
            Text(pillText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(pillColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(pillColor.opacity(0.12)))
    }

    private var pillColor: Color {
        if model.hasError { return UI.accentRed }
        if model.runningCount > 0 { return UI.accentGreen }
        return Color.secondary
    }

    private var pillText: String {
        if model.hasError { return "\(errorCount) 错误" }
        return "\(model.runningCount) 运行中"
    }

    private var errorCount: Int { model.items.filter { $0.isError }.count }

    // MARK: 搜索与筛选

    private var searchAndFilter: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("搜索启动项", text: $searchText)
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
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.primary.opacity(0.05)))
            .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))

            HStack(spacing: 6) {
                ForEach(FilterKind.allCases) { kind in
                    chip(kind)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func chip(_ kind: FilterKind) -> some View {
        Button {
            filter = kind
        } label: {
            Text(kind.rawValue)
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(
                        filter == kind
                            ? Color.accentColor.opacity(0.15)
                            : Color.primary.opacity(0.05)
                    )
                )
                .foregroundStyle(filter == kind ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(.plain)
    }

    /// 搜索 + 筛选后的可见启动项
    private var visibleItems: [ManagedItem] {
        model.items.filter { item in
            let matchesSearch = searchText.isEmpty || item.name.localizedCaseInsensitiveContains(searchText)
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .running: matchesFilter = item.isRunning
            case .stopped: matchesFilter = !item.isRunning && !item.isError
            case .error: matchesFilter = item.isError
            }
            return matchesSearch && matchesFilter
        }
    }

    // MARK: 分组

    private var pinnedItems: [ManagedItem] {
        visibleItems.filter { model.pinnedIDs.contains($0.id) }
    }
    private var brewItems: [ManagedItem] {
        visibleItems.filter { $0.source == .brew && !model.pinnedIDs.contains($0.id) }
    }
    private var customItems: [ManagedItem] {
        visibleItems.filter { $0.source == .custom && !model.pinnedIDs.contains($0.id) }
    }

    /// 非空分组:已固定 > Homebrew > 自定义
    private var sections: [(title: String, items: [ManagedItem])] {
        var result: [(String, [ManagedItem])] = []
        if !pinnedItems.isEmpty { result.append(("已固定", pinnedItems)) }
        if !brewItems.isEmpty { result.append(("Homebrew", brewItems)) }
        if !customItems.isEmpty { result.append(("自定义", customItems)) }
        return result
    }

    // MARK: 内容区

    @ViewBuilder
    private var content: some View {
        if let editorState = editor {
            // 内嵌编辑器:避免 sheet 与菜单栏窗口焦点冲突
            CustomItemEditor(
                definition: editorState.definition,
                isAdding: editorState.isAdding,
                onSave: { saved in
                    let adding = editorState.isAdding
                    editor = nil
                    Task {
                        if adding {
                            await model.addCustom(saved)
                        } else {
                            await model.updateCustom(saved)
                        }
                    }
                },
                onCancel: { editor = nil }
            )
        } else if showSettings {
            settingsView
        } else if model.isLoading && model.items.isEmpty {
            VStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在读取启动项状态…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
        } else if let errorMessage = model.errorMessage, model.items.isEmpty {
            statePanel(icon: "exclamationmark.triangle", title: "读取失败", hint: errorMessage)
        } else if model.brewMissing && model.items.isEmpty {
            statePanel(
                icon: "exclamationmark.triangle",
                title: "未找到 Homebrew",
                hint: "brew 服务不可用,仍可在底部添加自定义启动项"
            )
        } else if model.items.isEmpty {
            statePanel(
                icon: "shippingbox",
                title: "暂无启动项",
                hint: "安装带服务的公式后(如 redis、nginx)会自动出现,也可点底部 + 添加自定义命令"
            )
        } else if visibleItems.isEmpty {
            statePanel(icon: "magnifyingglass", title: "无匹配启动项", hint: "调整搜索或筛选条件")
        } else {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(sections, id: \.title) { section in
                        sectionView(section.title, section.items)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .frame(height: listHeight)
        }
    }

    /// 一个分组:灰色标题 + 计数 + 圆角卡片内的行
    private func sectionView(_ title: String, _ items: [ManagedItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(items.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 4)

            Card {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        ServiceRow(
                            item: item,
                            isBusy: model.busyItemID == item.id,
                            isPinned: model.pinnedIDs.contains(item.id),
                            onAction: { action in
                                Task { await model.perform(action, on: item) }
                            },
                            onTogglePin: {
                                model.togglePin(item.id)
                            },
                            onOpenLogs: {
                                Task { await model.openLogs(item) }
                            },
                            onEdit: {
                                Task {
                                    if let definition = await model.customDefinition(id: item.id) {
                                        editor = ItemEditor(definition: definition, isAdding: false)
                                    }
                                }
                            },
                            onDelete: {
                                confirmDelete(item)
                            }
                        )
                        if item != items.last {
                            Divider()
                                .padding(.leading, 12)
                                .padding(.trailing, 12)
                                .opacity(0.5)
                        }
                    }
                }
            }
        }
    }

    /// 列表高度随分组数量撑开,超出上限才出现滚动条
    private var listHeight: CGFloat {
        let secs = sections
        guard !secs.isEmpty else { return 140 }
        var h: CGFloat = 0
        for (index, section) in secs.enumerated() {
            h += 20 // 分组标题
            h += 6 // 标题与卡片间距
            h += CGFloat(section.items.count) * UI.rowHeight
            h += CGFloat(max(0, section.items.count - 1)) // 行内分隔线
            h += 8 // 卡片底部留白
            if index < secs.count - 1 { h += 12 } // 分组间距
        }
        return min(h + 8, listMaxHeight)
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
            .foregroundStyle(UI.accentRed.opacity(0.9))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Divider()
        }
    }

    // MARK: 设置

    private var settingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                groupLabel("常规")
                Card {
                    VStack(spacing: 0) {
                        switchRow("开机自动启动", launchAtLoginBinding)
                        hairDivider
                        switchRow("启动时运行自定义服务", $autoStartCustomOnLaunch)
                        hairDivider
                        switchRow("打开时自动刷新", $autoRefreshOnOpen)
                    }
                }

                groupLabel("批量操作")
                HStack(spacing: 8) {
                    ActionTile(icon: "play.fill", label: "启动全部", tint: UI.accentGreen) { batch(.start) }
                    ActionTile(icon: "stop.fill", label: "停止全部", tint: UI.accentRed) { batch(.stop) }
                }

                Button {
                    showSettings = false
                } label: {
                    Text("完成")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(height: listMaxHeight)
    }

    private func groupLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    private var hairDivider: some View {
        Divider()
            .padding(.leading, 12)
            .padding(.trailing, 12)
            .opacity(0.5)
    }

    private func switchRow(_ label: String, _ binding: Binding<Bool>) -> some View {
        Toggle(label, isOn: binding)
            .toggleStyle(.switch)
            .font(.system(size: 12))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
    }

    /// 开机自启需调用 LoginItem,用自定义 Binding 包装
    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin },
            set: { value in
                do {
                    try LoginItem.setEnabled(value)
                    launchAtLogin = LoginItem.isEnabled
                } catch {
                    model.errorMessage = "登录项设置失败:\(error.localizedDescription)"
                }
            }
        )
    }

    // MARK: 底部动作栏

    private var footer: some View {
        HStack(spacing: 8) {
            ActionTile(icon: "plus", label: "添加", tint: UI.accentBlue) {
                editor = ItemEditor(
                    definition: CustomItemDefinition(id: UUID().uuidString, name: "", command: "", workdir: nil, autoRestart: false),
                    isAdding: true
                )
            }
            ActionTile(icon: "gearshape", label: "设置", tint: showSettings ? Color.accentColor : Color.secondary) {
                showSettings.toggle()
            }
            ActionTile(icon: "power", label: "退出", tint: UI.accentRed) {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// 批量操作前弹窗确认
    private func batch(_ action: ServiceAction) {
        let targets = visibleItems
        guard !targets.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = action == .start ? "批量启动" : "批量停止"
        alert.informativeText = "将对当前筛选中的 \(targets.count) 个启动项执行\(action.label)"
        alert.addButton(withTitle: "继续")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            Task { await model.performBatch(action, on: targets) }
        }
    }

    /// 删除自定义启动项前弹窗确认
    private func confirmDelete(_ item: ManagedItem) {
        let alert = NSAlert()
        alert.messageText = "删除启动项"
        alert.informativeText = "将停止并删除「\(item.name)」,日志文件保留"
        alert.addButton(withTitle: "删除")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            Task { await model.deleteCustom(id: item.id) }
        }
    }
}