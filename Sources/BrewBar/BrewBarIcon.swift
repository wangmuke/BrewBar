import AppKit

/// 菜单栏图标:单色模板字形(粗体 B + 底部横条),与应用图标的字标一致。
/// B = BrewBar 首字母;横条 = 菜单栏/服务状态。模板图自动适配菜单栏浅深色。
enum BrewBarIcon {
    static let menuBarImage: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            // 设计稿坐标系(512×512,顶部原点),缩放到实际尺寸
            let s = rect.width / 512

            // 粗体 B(设计稿中 B 中心位于顶部原点 (256, 170))
            let font = NSFont.systemFont(ofSize: 300 * s, weight: .heavy)
            let str = NSAttributedString(string: "B", attributes: [.font: font, .foregroundColor: NSColor.black])
            let bSize = str.size()
            let cx = 256 * s
            let cy = (512 - 170) * s // 顶部原点 -> 底部原点
            str.draw(at: NSPoint(x: cx - bSize.width / 2, y: cy - bSize.height / 2))

            // 底部横条(设计稿顶部原点 [110, 380, 402, 430] -> 底部原点 y = 82)
            let bar = NSBezierPath(
                roundedRect: NSRect(x: 110 * s, y: 82 * s, width: 292 * s, height: 50 * s),
                xRadius: 14 * s, yRadius: 14 * s)
            bar.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}