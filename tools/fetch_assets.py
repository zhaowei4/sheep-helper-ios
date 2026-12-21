#!/usr/bin/env python3
"""还原仓库里的二进制资源（模板库 / 测试截图 / App 图标）。

GitHub 仓库只存放文本源码；以下 5 个二进制文件按 SHA-256 校验从对象存储下载恢复：
  SheepCore/Sources/SheepCore/Resources/templates.bin   图标模板库（87 模板 × 4800 Float32 LE）
  SheepCore/Tests/SheepCoreTests/Fixtures/shot1.jpg     测试截图
  SheepCore/Tests/SheepCoreTests/Fixtures/shot4.png     测试截图
  SheepCore/Tests/SheepCoreTests/Fixtures/shot5.png     测试截图
  App/Assets.xcassets/AppIcon.appiconset/icon-1024.png  App 图标

CI（.github/workflows/ios.yml）与 scripts/build_ipa.sh 会在测试/构建前自动调用。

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
        "url": "https://aka.doubaocdn.com/s/JkqazdBhH9",
    },
    {
        "path": "SheepCore/Tests/SheepCoreTests/Fixtures/shot1.jpg",
        "size": 74605,
        "sha256": "f69e870514bcaff05ccae5f2aa9de7091146a2d8213afee23812d077adab9741",
        "url": "https://aka.doubaocdn.com/s/rqVEK8lCxz",
    },
    {
        "path": "SheepCore/Tests/SheepCoreTests/Fixtures/shot4.png",
        "size": 54457,
        "sha256": "88f518d3764297eba2fdd436db1682f102651914234f42ef3ebf649c63c6996e",
        "url": "https://aka.doubaocdn.com/s/HuyEdMnkR5",
    },
    {
        "path": "SheepCore/Tests/SheepCoreTests/Fixtures/shot5.png",
        "size": 192521,
        "sha256": "08fb53b41da1a0edad79c6764e55f378fd8f11656bfca5afa43c412fa6fe0620",
        "url": "https://aka.doubaocdn.com/s/ae9RTHeiMk",
    },
    {
        "path": "App/Assets.xcassets/AppIcon.appiconset/icon-1024.png",
        "size": 23959,
        "sha256": "be6e1d5359431ff9b60ccfcd02f8fba9d7daec069a4af24a7b892a8ead6e9cf2",
        "url": "https://aka.doubaocdn.com/s/QtaViCXoht",
    },
]


def fetch(url, timeout=120):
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
                    print("[skip] %s 已存在且校验通过" % a["path"])
                    continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        data = None
        for attempt in range(1, 4):
            try:
                data = fetch(a["url"])
                break
            except Exception as e:  # noqa: BLE001
                print("[warn] 第 %d 次下载 %s 失败: %s" % (attempt, a["path"], e))
                time.sleep(2)
        if data is None:
            print("[FAIL] 无法下载 %s (%s)" % (a["path"], a["url"]))
            ok = False
            continue
        if len(data) != a["size"]:
            print("[FAIL] 大小不符 %s: got %d want %d" % (a["path"], len(data), a["size"]))
            ok = False
            continue
        if hashlib.sha256(data).hexdigest() != a["sha256"]:
            print("[FAIL] SHA256 不符 %s" % a["path"])
            ok = False
            continue
        with open(dst, "wb") as f:
            f.write(data)
        print("[ok] %s (%d bytes)" % (a["path"], len(data)))
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
