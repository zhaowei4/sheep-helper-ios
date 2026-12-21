"""从 sheep-helper 的 91 张图标模板生成 iOS 端 SheepCore 使用的 templates.bin / templates_index.json。

用法（在 sheep-helper-ios 目录下）：
    python tools/build_templates.py [--icons <assets/icons 目录>] [--eval]

输出格式
--------
templates.bin  : 每个模板 40*40*3 个 Float32（小端），通道顺序 R,G,B，已经是“去均值”后的向量
templates_index.json : {"size":40,"dim":4800,"templates":[{"key":"bell","offset":0,"norm":123.4}, ...]}
（offset 以 float 元素为单位；norm 是去均值向量的 L2 范数）

--eval 会用“与 Swift 端 areaResample 完全相同的算法”对 sheep-helper/testdata/screens 的
       图标裁切重新分类，用来预估 Swift 端识别精度（需 sheep-helper 工程在同级目录）。
"""
from __future__ import annotations

import argparse
import json
import os
import struct
import sys

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DEFAULT_ICONS = os.path.join(os.path.dirname(ROOT), "sheep-helper", "assets", "icons")
OUT_DIR = os.path.join(ROOT, "SheepCore", "Sources", "SheepCore", "Resources")
SIZE = 40
DIM = SIZE * SIZE * 3


def area_resample_bgr(img: np.ndarray, dst_w: int = SIZE, dst_h: int = SIZE) -> np.ndarray:
    """与 Swift IconBank.areaResample 相同语义：按源像素覆盖面积加权平均。
    返回 (dst_h, dst_w, 3) float64，通道顺序 R,G,B。"""
    src_h, src_w = img.shape[:2]
    src = img[:, :, ::-1].astype(np.float64)  # BGR -> RGB
    sx = src_w / float(dst_w)
    sy = src_h / float(dst_h)
    out = np.zeros((dst_h, dst_w, 3), dtype=np.float64)
    for dy in range(dst_h):
        y0, y1 = dy * sy, (dy + 1) * sy
        iy0, iy1 = int(np.floor(y0)), int(np.ceil(y1))
        for dx in range(dst_w):
            x0, x1 = dx * sx, (dx + 1) * sx
            ix0, ix1 = int(np.floor(x0)), int(np.ceil(x1))
            acc = np.zeros(3)
            wsum = 0.0
            for iy in range(iy0, iy1):
                if iy < 0 or iy >= src_h:
                    continue
                cy = min(y1, iy + 1.0) - max(y0, float(iy))
                if cy <= 0:
                    continue
                for ix in range(ix0, ix1):
                    if ix < 0 or ix >= src_w:
                        continue
                    cx = min(x1, ix + 1.0) - max(x0, float(ix))
                    if cx <= 0:
                        continue
                    w = cx * cy
                    acc += w * src[iy, ix]
                    wsum += w
            out[dy, dx] = acc / max(wsum, 1e-12)
    return out


def build(icons_dir: str):
    keys = sorted(d for d in os.listdir(icons_dir) if os.path.isdir(os.path.join(icons_dir, d)))
    templates = []
    blob = bytearray()
    for key in keys:
        d = os.path.join(icons_dir, key)
        for fn in sorted(os.listdir(d)):
            if not fn.lower().endswith((".png", ".jpg", ".jpeg")):
                continue
            im = cv2.imread(os.path.join(d, fn), cv2.IMREAD_COLOR)
            if im is None:
                continue
            t = cv2.resize(im, (SIZE, SIZE), interpolation=cv2.INTER_AREA).astype(np.float64)
            t = t[:, :, ::-1]  # BGR -> RGB
            centered = t - t.mean()
            norm = float(np.sqrt((centered ** 2).sum()))
            offset = len(blob) // 4
            blob.extend(struct.pack("<%df" % DIM, *centered.reshape(-1).astype(np.float32)))
            templates.append({"key": key, "offset": offset, "norm": round(norm, 4), "file": fn})
    return templates, bytes(blob)


class SwiftStyleBank:
    """复刻 Swift IconBank：模板来自 templates.bin，查询用 area_resample_bgr。"""

    def __init__(self, index, blob):
        self.templates = []
        raw = np.frombuffer(blob, dtype="<f4")
        for t in index["templates"]:
            vec = raw[t["offset"]: t["offset"] + DIM].astype(np.float64)
            self.templates.append((t["key"], vec, float(t["norm"])))

    def classify(self, icon_bgr: np.ndarray):
        q = area_resample_bgr(icon_bgr).reshape(-1)
        qa = q - q.mean()
        qn = float(np.sqrt((qa * qa).sum()))
        best = {}
        for key, vec, norm in self.templates:
            s = float(qa @ vec) / (qn * norm + 1e-6)
            if s > best.get(key, -1.0):
                best[key] = s
        k = max(best, key=best.get)
        return k, best[k]


def evaluate(index, blob):
    sh = os.path.join(os.path.dirname(ROOT), "sheep-helper")
    sys.path.insert(0, sh)
    from sheep_helper import vision  # noqa: E402

    bank = SwiftStyleBank(index, blob)
    screens = os.path.join(sh, "testdata", "screens")
    ok = total = 0
    for name in ["shot1.jpg", "shot4.png", "shot5.png"]:
        img = cv2.imread(os.path.join(screens, name))
        sc = vision.analyze(img)
        for c in sc.cards:
            if c.kind is None:
                continue
            icon = vision.crop_icon(img, c)
            if icon.size == 0:
                continue
            pred, s = bank.classify(icon)
            total += 1
            ok += int(pred == c.kind)
            if pred != c.kind:
                print(f"  MIS {name} ({c.x},{c.y}) in_tray={c.in_tray}: cv2={c.kind} swiftArea={pred} ({s:.2f})")
    print(f"[eval] Swift 风格面积重采样 + 生成模板：{ok}/{total} = {ok / max(1, total):.1%}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--icons", default=DEFAULT_ICONS)
    ap.add_argument("--eval", action="store_true")
    args = ap.parse_args()
    templates, blob = build(args.icons)
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(os.path.join(OUT_DIR, "templates.bin"), "wb") as f:
        f.write(blob)
    index = {"size": SIZE, "dim": DIM, "count": len(templates),
             "templates": [{"key": t["key"], "offset": t["offset"], "norm": t["norm"]} for t in templates]}
    with open(os.path.join(OUT_DIR, "templates_index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False)
    classes = sorted({t["key"] for t in templates})
    print(f"写出 {len(templates)} 个模板 / {len(classes)} 类 -> {OUT_DIR}")
    print("templates.bin", len(blob), "bytes")
    if args.eval:
        evaluate(index, blob)


if __name__ == "__main__":
    main()
