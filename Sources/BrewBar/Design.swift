import SwiftUI

/// 界面设计常量:统一参考风格的圆角、配色与行高,保证各组件视觉一致
enum UI {
    static let cardRadius: CGFloat = 12
    static let tileRadius: CGFloat = 10
    static let rowHeight: CGFloat = 52

    /// 卡片填充与描边:浅色下呈柔和白卡,深色下自动适配
    static var cardFill: Color { Color.primary.opacity(0.04) }
    static var cardBorder: Color { Color.primary.opacity(0.08) }

    static let accentBlue = Color.blue
    static let accentGreen = Color.green
    static let accentRed = Color.red
}

/// 圆角卡片容器:柔和填充 + 细描边,用于分组各区块
struct Card<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .background(
                RoundedRectangle(cornerRadius: UI.cardRadius)
                    .fill(UI.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: UI.cardRadius)
                    .stroke(UI.cardBorder, lineWidth: 1)
            )
    }
}

/// 图标 + 文字的动作磁贴:底部栏与批量操作共用
struct ActionTile: View {
    let icon: String
    let label: String
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                Text(label)
                    .font(.system(size: 10))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: UI.tileRadius)
                    .fill(hovering ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}