#!/usr/bin/env python3
"""还原仓库里的二进制资源（模板库 / 测试截图 / App 图标）。

仓库源码为纯文本；以下 5 个二进制文件按 SHA-256 校验从多个镜像下载恢复：
  SheepCore/Sources/SheepCore/Resources/templates.bin   图标模板库（87 模板 × 4800 Float32 LE）
  SheepCore/Tests/SheepCoreTests/Fixtures/shot1.jpg     测试截图
  SheepCore/Tests/SheepCoreTests/Fixtures/shot4.png     测试截图
  SheepCore/Tests/SheepCoreTests/Fixtures/shot5.png     测试截图
  App/Assets.xcassets/AppIcon.appiconset/icon-1024.png  App 图标

CI（.github/workflows/ios.yml）与 scripts/build_ipa.sh 会在测试/构建前自动调用。
CI 首次还原成功后会把这些文件固化提交进仓库，后续构建无需再联网下载。

用法：python3 tools/fetch_assets.py
"""
import hashlib
import os
import sys
import time
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

ASSETS = [
    {
        "path": "SheepCore/Sources/SheepCore/Resources/templates.bin",
        "size": 1670400,
        "sha256": "59a44a892df84e2a2b688208caed0a29f068fc2f36d887a2c5c284528ede2470",
        "urls": [
            "https://aka.doubaocdn.com/s/JkqazdBhH9",
            "https://litter.catbox.moe/0vgc4j.bin",
        ],
    },
    {
        "path": "SheepCore/Tests/SheepCoreTests/Fixtures/shot1.jpg",
        "size": 74605,
        "sha256": "f69e870514bcaff05ccae5f2aa9de7091146a2d8213afee23812d077adab9741",
        "urls": [
            "https://aka.doubaocdn.com/s/rqVEK8lCxz",
            "https://litter.catbox.moe/5pntbt.jpg",
        ],
    },
    {
        "path": "SheepCore/Tests/SheepCoreTests/Fixtures/shot4.png",
        "size": 54457,
        "sha256": "88f518d3764297eba2fdd436db1682f102651914234f42ef3ebf649c63c6996e",
        "urls": [
            "https://aka.doubaocdn.com/s/HuyEdMnkR5",
            "https://litter.catbox.moe/iq4fvt.png",
        ],
    },
    {
        "path": "SheepCore/Tests/SheepCoreTests/Fixtures/shot5.png",
        "size": 192521,
        "sha256": "08fb53b41da1a0edad79c6764e55f378fd8f11656bfca5afa43c412fa6fe0620",
        "urls": [
            "https://aka.doubaocdn.com/s/ae9RTHeiMk",
            "https://litter.catbox.moe/zvqd7t.png",
        ],
    },
    {
        "path": "App/Assets.xcassets/AppIcon.appiconset/icon-1024.png",
        "size": 23959,
        "sha256": "be6e1d5359431ff9b60ccfcd02f8fba9d7daec069a4af24a7b892a8ead6e9cf2",
        "urls": [
            "https://aka.doubaocdn.com/s/QtaViCXoht",
            "https://litter.catbox.moe/3lq0dz.png",
        ],
    },
]


def fetch(url, timeout=45):
    req = urllib.request.Request(url, headers={"User-Agent": "sheep-helper-ios-assets/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def main():
    ok = True
    for a in ASSETS:
        dst = os.path.join(ROOT, a["path"])
        if os.path.exists(dst) and os.path.getsize(dst) == a["size"]:
            with open(dst, "rb") as f:
                if hashlib.sha256(f.read()).hexdigest() == a["sha256"]:
                    print("[skip] %s 已存在且校验通过" % a["path"], flush=True)
                    continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        data = None
        for rnd in range(1, 3):
            for url in a["urls"]:
                try:
                    data = fetch(url)
                    break
                except Exception as e:  # noqa: BLE001
                    print("[warn] 第 %d 轮下载 %s 失败 (%s): %s" % (rnd, a["path"], url, e), flush=True)
                    time.sleep(1)
            if data is not None:
                break
        if data is None:
            print("[FAIL] 无法下载 %s (镜像: %s)" % (a["path"], ", ".join(a["urls"])), flush=True)
            ok = False
            continue
        if len(data) != a["size"]:
            print("[FAIL] 大小不符 %s: got %d want %d" % (a["path"], len(data), a["size"]), flush=True)
            ok = False
            continue
        if hashlib.sha256(data).hexdigest() != a["sha256"]:
            print("[FAIL] SHA256 不符 %s" % a["path"], flush=True)
            ok = False
            continue
        with open(dst, "wb") as f:
            f.write(data)
        print("[ok] %s (%d bytes)" % (a["path"], len(data)), flush=True)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
