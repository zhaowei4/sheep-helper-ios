#!/usr/bin/env python3
"""生成 App 图标：1024x1024 草地绿底 + 叠放的三张牌 + 红色圆圈与序号 1。"""
import json
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "App", "Assets.xcassets", "AppIcon.appiconset")
os.makedirs(OUT_DIR, exist_ok=True)

S = 1024
img = Image.new("RGB", (S, S), (46, 160, 67))
d = ImageDraw.Draw(img)

# 背景：上浅下深的草地渐变 + 亮点
for y in range(S):
    t = y / S
    r = int(96 - 60 * t)
    g = int(200 - 70 * t)
    b = int(110 - 50 * t)
    d.line([(0, y), (S, y)], fill=(r, g, b))
d.ellipse([-200, -260, 520, 320], fill=(150, 225, 150))
d.ellipse([560, 640, 1240, 1320], fill=(30, 120, 55))


def card(cx, cy, size, fill, border, icon):
    x0, y0 = cx - size // 2, cy - size // 2
    x1, y1 = cx + size // 2, cy + size // 2
    r = int(size * 0.16)
    d.rounded_rectangle([x0 + 10, y0 + 14, x1 + 10, y1 + 14], radius=r, fill=(10, 60, 30))
    d.rounded_rectangle([x0, y0, x1, y1], radius=r, fill=fill, outline=border, width=max(6, size // 28))
    # 图标：内层圆 + 简单几何（胡萝卜/铃铛/草）
    ir = int(size * 0.27)
    d.ellipse([cx - ir, cy - ir, cx + ir, cy + ir], fill=icon)


# 后面两张压住的牌（略暗）
card(360, 430, 360, (236, 226, 200), (170, 140, 90), (200, 120, 60))
card(664, 430, 360, (236, 226, 200), (170, 140, 90), (235, 190, 60))
# 最上面一张亮牌
card(512, 520, 380, (255, 252, 240), (205, 150, 80), (120, 200, 90))

# 红色圈 + 序号 1 徽标
cx, cy, R = 512, 520, 250
d.ellipse([cx - R, cy - R, cx + R, cy + R], outline=(255, 60, 40), width=34)
bx, by, br = 720, 330, 74
d.ellipse([bx - br, by - br, bx + br, by + br], fill=(255, 60, 40), outline=(255, 255, 255), width=8)
try:
    font = ImageFont.truetype("arialbd.ttf", 120)
except Exception:
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 120)
    except Exception:
        font = ImageFont.load_default()


def draw_centered(text, box, font):
    l, t, r_, b = d.textbbox((0, 0), text, font=font)
    w, h = r_ - l, b - t
    d.text((box[0] - w / 2 - l, box[1] - h / 2 - t), text, fill=(255, 255, 255), font=font)


draw_centered("1", (bx, by), font)
draw_centered("羊", (512, 890), font if font.size > 90 else font)

# 底部标题条
d.rounded_rectangle([180, 806, 844, 956], radius=60, fill=(18, 70, 38))
try:
    font_cn = ImageFont.truetype("msyhbd.ttc", 96)
except Exception:
    try:
        font_cn = ImageFont.truetype("/System/Library/Fonts/PingFang.ttc", 96)
    except Exception:
        font_cn = font
draw_centered("羊了个羊助手", (512, 880), font_cn)

img.save(os.path.join(OUT_DIR, "icon-1024.png"))

contents = {
    "images": [
        {"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    ],
    "info": {"author": "xcode", "version": 1},
}
with open(os.path.join(OUT_DIR, "Contents.json"), "w", encoding="utf-8") as f:
    json.dump(contents, f, indent=2, ensure_ascii=False)

assets_root = {
    "info": {"author": "xcode", "version": 1},
}
with open(os.path.join(ROOT, "App", "Assets.xcassets", "Contents.json"), "w", encoding="utf-8") as f:
    json.dump(assets_root, f, indent=2)
print("icon written:", os.path.join(OUT_DIR, "icon-1024.png"))
