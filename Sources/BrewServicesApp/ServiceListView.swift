import SwiftUI

/// 菜单栏下拉面板:头部 + 服务列表 + 底部工具栏
struct ServiceListView: View {
    @StateObject var model: ServicesModel
    @State private var launchAtLogin = LoginItem.isEnabled

    private let panelWidth: CGFloat = 360
    private let rowHeight: CGFloat = 48
    private let listMaxHeight: CGFloat = 520

    var body: some View {
        VStack(spacing: 0) {
            header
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
            await model.refresh()
        }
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
                if model.isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                }
            }
            .buttonStyle(.borderless)
            .help("刷新状态")
            .disabled(model.isLoading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var subtitle: String {
        if model.brewMissing { return "未找到 Homebrew" }
        if model.isLoading && model.services.isEmpty { return "正在读取…" }
        return "\(model.services.count) 个服务 · \(model.runningCount) 个运行中"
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
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.services) { service in
                        ServiceRow(
                            service: service,
                            isBusy: model.busyServiceName == service.name,
                            onAction: { action in
                                Task { await model.perform(action, on: service) }
                            }
                        )
                        if service != model.services.last {
                            Divider()
                        }
                    }
                }
            }
            .frame(height: listHeight)
        }
    }

    /// 列表高度随服务数量精确撑开,超出上限才出现滚动条
    private var listHeight: CGFloat {
        let count = model.services.count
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
}