#!/usr/bin/env python3
"""生成 BrewBar 应用图标:字标方案。

粗体 B(BrewBar 首字母)+ 底部横条与状态灯(菜单栏服务状态管理)。
渐变底 + 顶部光泽 + 边缘 rim light,贴近 macOS 系统图标质感。
用法: python3 make_icon.py <输出目录(.iconset)>
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

SIZE = 1024
RADIUS = 224
FONT_CANDIDATES = [
    "/System/Library/Fonts/Supplemental/Arial Black.ttf",
    "/System/Library/Fonts/Helvetica.ttc",
    "/System/Library/Fonts/LucidaGrande.ttc",
]


def vgradient(size, top, bottom):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    for y in range(size):
        t = y / (size - 1)
        r = int(top[0] + (bottom[0] - top[0]) * t)
        g = int(top[1] + (bottom[1] - top[1]) * t)
        b = int(top[2] + (bottom[2] - top[2]) * t)
        for x in range(size):
            px[x, y] = (r, g, b, 255)
    return img


def hgradient(w, h, top, bottom):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        r = int(top[0] + (bottom[0] - top[0]) * t)
        g = int(top[1] + (bottom[1] - top[1]) * t)
        b = int(top[2] + (bottom[2] - top[2]) * t)
        for x in range(w):
            px[x, y] = (r, g, b, 255)
    return img


def rounded_mask(img, radius=RADIUS):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, img.size[0] - 1, img.size[1] - 1], radius=radius, fill=255)
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out


def finish(img):
    """macOS 图标质感:顶部光泽 + 边缘 rim light。"""
    gloss = Image.new("RGBA", img.size, (0, 0, 0, 0))
    gp = gloss.load()
    for y in range(img.size[1]):
        t = y / (img.size[1] * 0.5)
        a = max(0, int(36 * (1 - t)))
        for x in range(img.size[1]):
            gp[x, y] = (255, 255, 255, a)
    img.alpha_composite(gloss)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([6, 6, img.size[0] - 7, img.size[1] - 7], radius=RADIUS - 6, outline=(255, 255, 255, 46), width=5)
    return img


def glossy_bar(img, x0, y, w, h, radius=30):
    """光泽横条:垂直渐变 + 顶部高光 + 底部投影。"""
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([x0, y + 14, x0 + w, y + h + 14], radius=radius, fill=(0, 0, 0, 70))
    img.alpha_composite(shadow)
    grad = hgradient(w, h, (246, 247, 251), (201, 205, 214))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=255)
    img.paste(grad, (x0, y), mask)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x0 + 14, y + 8, x0 + w - 14, y + 20], radius=6, fill=(255, 255, 255, 150))


def glow_dot(img, cx, cy, r, color):
    """状态灯:多层光晕 + 高光点。"""
    for k, alpha in ((2.6, 40), (2.0, 70), (1.5, 110)):
        glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(glow).ellipse([cx - r * k, cy - r * k, cx + r * k, cy + r * k], fill=color[:3] + (alpha,))
        img.alpha_composite(glow)
    d = ImageDraw.Draw(img)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=color)
    d.ellipse([cx - r * 0.45, cy - r * 0.6, cx - r * 0.05, cy - r * 0.2], fill=(255, 255, 255, 160))


def build():
    img = rounded_mask(vgradient(SIZE, (64, 68, 80), (18, 20, 26)))
    d = ImageDraw.Draw(img)
    font_path = next((p for p in FONT_CANDIDATES if os.path.exists(p)), FONT_CANDIDATES[0])
    font = ImageFont.truetype(font_path, 520)
    # B 投影
    d.text((512 + 16, 452 + 16), "B", font=font, fill=(0, 0, 0, 90), anchor="mm")
    # B 主体(釉白)
    d.text((512, 452), "B", font=font, fill=(246, 247, 251, 255), anchor="mm")
    # 底部横条 + 状态灯
    glossy_bar(img, 190, 770, 644, 96)
    glow_dot(img, 262, 818, 26, (52, 199, 89, 255))
    glow_dot(img, 352, 818, 26, (52, 199, 89, 255))
    glow_dot(img, 442, 818, 26, (142, 148, 158, 255))
    return finish(img)


def main(out_dir: str) -> None:
    img = build()
    os.makedirs(out_dir, exist_ok=True)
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