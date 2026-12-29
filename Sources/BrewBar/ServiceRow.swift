import SwiftUI

/// 单个启动项行:状态点 + 名称 + 说明 + 主操作按钮;更多操作在右键菜单
struct ServiceRow: View {
    let item: ManagedItem
    let isBusy: Bool
    let isPinned: Bool
    let onAction: (ServiceAction) -> Void
    let onTogglePin: () -> Void
    let onOpenLogs: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var isHovering = false
    @State private var isPrimaryHovering = false

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: sourceSymbol)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Text(item.name)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                    if item.requiresRoot {
                        Text("root")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                    }
                }
                Text(item.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(item.isError ? Color.red.opacity(0.85) : Color.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if isBusy {
                ProgressView().controlSize(.small)
                    .frame(width: 32, height: 32)
            } else {
                primaryButton
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background(isHovering ? Color.primary.opacity(0.05) : Color.clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .contextMenu {
            Button(isPinned ? "取消固定" : "固定到顶部") {
                onTogglePin()
            }
            if item.isRunning {
                Button("重启") { onAction(.restart) }
            }
            Button("查看日志") { onOpenLogs() }
            if item.source == .custom {
                Divider()
                Button("编辑…") { onEdit() }
                Button("删除", role: .destructive) { onDelete() }
            }
        }
    }

    /// 唯一的主操作按钮:32×32 圆角命中区域,悬停有背景反馈
    private var primaryButton: some View {
        Button {
            onAction(item.isRunning ? .stop : .start)
        } label: {
            Image(systemName: item.isRunning ? "stop.fill" : "play.fill")
                .font(.system(size: 13))
                .foregroundStyle(item.isRunning ? Color.red.opacity(0.85) : Color.green.opacity(0.85))
                .frame(width: 32, height: 32)
                .background(
                    isPrimaryHovering ? Color.primary.opacity(0.08) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8)
                )
        }
        .buttonStyle(.plain)
        .onHover { isPrimaryHovering = $0 }
        .help(item.isRunning ? "停止(右键菜单:重启 / 日志 / 固定)" : "启动(右键菜单:日志 / 固定)")
    }

    /// 来源徽章:brew 机架 / 自定义终端 / launchd 芯片 / docker 立方
    private var sourceSymbol: String {
        switch item.source {
        case .brew: return "server.rack"
        case .custom: return "terminal"
        case .launchd: return "cpu"
        case .docker: return "cube"
        }
    }

    private var statusColor: Color {
        switch item.status {
        case .running: return .green
        case .error: return .red
        default: return Color.secondary.opacity(0.6)
        }
    }
}