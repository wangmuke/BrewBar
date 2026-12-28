import SwiftUI

/// 单个服务行:状态点 + 名称 + 状态说明 + 主操作按钮;重启/日志/固定在右键菜单
struct ServiceRow: View {
    let service: BrewService
    let isBusy: Bool
    let isPinned: Bool
    let onAction: (ServiceAction) -> Void
    let onTogglePin: () -> Void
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
                    Text(service.name)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                    if service.requiresRoot {
                        Text("root")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                    }
                }
                Text(service.detailLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(service.isError ? Color.red.opacity(0.85) : Color.secondary)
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
            if service.isRunning {
                Button("重启") { onAction(.restart) }
            }
            Button("查看日志") {
                BrewManager.openLog(for: service.name)
            }
        }
    }

    /// 唯一的主操作按钮:32×32 圆角命中区域,悬停有背景反馈
    private var primaryButton: some View {
        Button {
            onAction(service.isRunning ? .stop : .start)
        } label: {
            Image(systemName: service.isRunning ? "stop.fill" : "play.fill")
                .font(.system(size: 13))
                .foregroundStyle(service.isRunning ? Color.red.opacity(0.85) : Color.green.opacity(0.85))
                .frame(width: 32, height: 32)
                .background(
                    isPrimaryHovering ? Color.primary.opacity(0.08) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8)
                )
        }
        .buttonStyle(.plain)
        .onHover { isPrimaryHovering = $0 }
        .help(service.isRunning ? "停止(右键菜单:重启 / 日志 / 固定)" : "启动(右键菜单:日志 / 固定)")
    }

    private var statusColor: Color {
        switch service.status {
        case "started": return .green
        case "error": return .red
        default: return Color.secondary.opacity(0.6)
        }
    }
}