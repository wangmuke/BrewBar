import SwiftUI

/// 单个启动项行:状态点 + 名称 + 说明 + 主操作按钮;圆角悬停,运行中呼吸动效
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
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 10) {
            statusDot

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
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
        .padding(.horizontal, 12)
        .frame(height: UI.rowHeight)
        .background(
            isHovering ? Color.primary.opacity(0.06) : Color.clear,
            in: RoundedRectangle(cornerRadius: 8)
        )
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
        .onAppear {
            // 运行中状态点呼吸动效,增强"活着"的反馈
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }

    /// 状态点:运行中绿色呼吸,错误红色,其余灰色
    private var statusDot: some View {
        Circle()
            .fill(statusColor)
            .frame(width: 10, height: 10)
            .opacity(item.isRunning ? (pulse ? 1.0 : 0.6) : 1.0)
            .shadow(
                color: item.isRunning ? statusColor.opacity(0.5) : .clear,
                radius: 3
            )
    }

    /// 主操作按钮:32×32 圆角,停止红 / 启动绿,悬停有背景反馈
    private var primaryButton: some View {
        Button {
            onAction(item.isRunning ? .stop : .start)
        } label: {
            Image(systemName: item.isRunning ? "stop.fill" : "play.fill")
                .font(.system(size: 13))
                .foregroundStyle(item.isRunning ? UI.accentRed.opacity(0.85) : UI.accentGreen.opacity(0.85))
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

    private var statusColor: Color {
        switch item.status {
        case .running: return UI.accentGreen
        case .error: return UI.accentRed
        default: return Color.secondary.opacity(0.6)
        }
    }
}