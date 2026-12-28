#!/usr/bin/env python3
"""生成 Brew Services 应用图标:石墨色圆角底 + 服务器机架横条 + 状态点。

扁平、单强调色,与菜单栏 server.rack 图标呼应。
用法: python3 make_icon.py <输出目录(.iconset)>
"""
import os
import sys

from PIL import Image, ImageDraw

SIZE = 1024
BG = (38, 40, 46, 255)      # 石墨色底
BAR = (232, 233, 236, 255)  # 机架横条(灰白)
GREEN = (52, 199, 89, 255)  # 系统绿:运行中
GRAY = (138, 143, 152, 255) # 灰:未运行

def main(out_dir: str) -> None:
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # macOS 风格圆角底
    d.rounded_rectangle([0, 0, SIZE - 1, SIZE - 1], radius=224, fill=BG)

    bar_w, bar_h, gap = 560, 110, 56
    total_h = 3 * bar_h + 2 * gap
    x0 = (SIZE - bar_w) // 2
    y0 = (SIZE - total_h) // 2
    dot_r = 28
    dot_inset = 64

    # 三条机架横条,左侧状态点:两绿一灰,表示"服务在运行"
    dot_colors = [GREEN, GREEN, GRAY]
    for i, color in enumerate(dot_colors):
        y = y0 + i * (bar_h + gap)
        d.rounded_rectangle([x0, y, x0 + bar_w, y + bar_h], radius=24, fill=BAR)
        cx, cy = x0 + dot_inset, y + bar_h // 2
        d.ellipse([cx - dot_r, cy - dot_r, cx + dot_r, cy + dot_r], fill=color)

    os.makedirs(out_dir, exist_ok=True)
    # iconutil 要求的标准尺寸集
    sizes = [
        (16, "icon_16x16"), (32, "icon_16x16@2x"),
        (32, "icon_32x32"), (64, "icon_32x32@2x"),
        (128, "icon_128x128"), (256, "icon_128x128@2x"),
        (256, "icon_256x256"), (512, "icon_256x256@2x"),
        (512, "icon_512x512"), (1024, "icon_512x512@2x"),
    ]
    for px, name in sizes:
        img.resize((px, px), Image.LANCZOS).save(os.path.join(out_dir, f"{name}.png"))
    print(f"图标已生成: {out_dir}")

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "dist/AppIcon.iconset")