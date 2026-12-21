# 羊了个羊助手 · iOS 独立 App（sheep-helper-ios）

在 iPhone 上独立运行的「羊了个羊」识图辅助：**系统录屏抓帧 → 本地识别牌局 → 悬浮红圈标出该点的牌 → 可自动点击**，全程不需要连电脑、不需要 USB。

> 仅供个人学习 iOS 录屏扩展、图像识别与自动化技术研究使用；请勿用于排行榜刷分等影响公平性的行为。

---

## 1. 功能

| 功能 | 说明 | 依赖 |
| --- | --- | --- |
| 实时识别 | 用系统「屏幕录制广播」抓取任意界面（微信小游戏 / 羊了个羊 App）的画面，本地识别牌面、顶层可点牌、被压住的灰牌、卡槽 7 格、道具按钮 | 无需特殊权限 |
| 圈出该点的牌 | 悬浮窗：第 1 张要点的牌画**红圈 + 序号 1**，后续连点计划画绿圈 + 序号 2/3…，其余可点牌画细蓝框，顶部横幅显示决策；底部小胶囊可拖动，并可一键开关自动点击 | 跨应用浮层需后台常驻（见 §5） |
| 自动点击 | App 切到后台后，按「红圈」顺序以可调间隔自动点牌；没有安全点击时自动用道具（移出/撤销/洗牌，兜底开关可关） | **需 TrollStore（巨魔商店）安装**以获取 HID 注入权限 |
| 相册截图识别 | 选一张游戏整屏截图，离线识别并显示同样的标注图与决策（用来验证识别效果，不需要录屏） | 无 |
| App 内实时预览 | 在 App 首页也能看到同样的实时标注画面与下一步决策、识别耗时、已点次数 | 无 |

## 2. 安装（两种方式）

### 方式 A：TrollStore（推荐，自动点击/跨应用浮层完整可用）

1. iPhone 需已安装 **TrollStore**（巨魔商店，利用 CoreTrust 漏洞的永久签名工具，支持 iOS 14.0–17.0 等特定版本，具体支持范围以 TrollStore 官方 README 为准）。
2. 从本仓库 Releases 下载未签名包：`SheepHelper-unsigned.ipa`
   - 固定地址：`https://github.com/zhaowei4/sheep-helper-ios/releases/download/latest/SheepHelper-unsigned.ipa`
   - 或 GitHub Actions 最新一次成功构建的 artifact `SheepHelper-unsigned-ipa`。
3. 用 TrollStore 打开该 IPA → 点「Install」安装「羊了个羊助手」。
4. 若自动点击不可用，见 §5「entitlements 排查」。

### 方式 B：Xcode 自签（免费 Apple ID 即可，无需开发者账号）

```bash
git clone https://github.com/zhaowei4/sheep-helper-ios.git
cd sheep-helper-ios
brew install xcodegen
xcodegen generate
open SheepHelper.xcodeproj
# Xcode 里选中 SheepHelper target → Signing & Capabilities → 选自己的 Team，改一个唯一 Bundle ID（如 com.你的名字.sheephelper）
# 同时把 SheepHelperBroadcast target 的 Bundle ID 改为上者 + ".broadcast"，并同步修改 App/BroadcastPickerView.swift 里的 preferredExtension
# 连上 iPhone 运行（免费账号 7 天需重签）
```

自签安装可以正常使用：录屏识别、App 内实时预览、**相册截图识别**、悬浮圈牌（App 在前台时）。**自动点击和切到游戏后的跨应用浮层需要平台权限，普通自签不可用。**

也可在 macOS 上直接构建未签名 IPA：`bash scripts/build_ipa.sh`。

## 3. 使用步骤

1. 打开「羊了个羊助手」。
2. 点「① 开启屏幕广播」里的圆形按钮 → 在弹出列表中选择「**羊了个羊助手录屏**」→ 点「开始直播/录制」。状态卡显示「录屏广播：已连接」即成功。
3. 切换到微信小游戏或羊了个羊 App，进入牌桌界面并停留在那里。
   - App 会自动识别：顶部横幅直接给出「下一步：点第 1 张『羊毛』…」；红圈 ① 就是要点的那张牌，绿圈 ②③… 是连点计划。
   - 若圈的位置整体偏移或认不出牌局，到「② 控制 → 画面旋转」切换「自动 / 不旋转 / 顺时针 90° / 180° / 逆时针 90°」。
4. 想自动过：打开「自动点击卡片」，切回游戏即可（首次建议先只开悬浮圈牌观察几轮，确认点击位置准确再开自动点击）。底部悬浮胶囊的「自动:开/关」按钮可随时切换，长按拖动可挪位置，「隐藏」可关掉浮层。
5. 识别间隔、点击间隔（默认 750ms，最小 400ms）、置信度阈值（默认 0.30）都能在「② 控制」里调。

## 4. 工作原理

```
系统录屏(RPSSampleBuffer)
   │  ReplayKit Broadcast Upload Extension（BroadcastExtension/SampleHandler.swift）
   │  vImage 高质量缩放到 720 宽 → BGRA
   ▼  本机 TCP 127.0.0.1:45671（24 字节自定义头 "SHF1" + 载荷）
主 App（App/FrameServer.swift）最新一帧
   ▼  DispatchSourceTimer 0.12s 触发（App/LivePipeline.swift）
SheepCore（纯 Swift，本地 Swift Package）
   ├─ Vision.swift       白框/暗框环形滤波找牌 → 面积重采样 → 与 87 模板/16 类做归一化互相关 → 区分顶层亮牌/被压灰牌、木色卡槽、蓝色道具按钮、卡槽内牌
   ├─ Solver.swift       卡槽组合评估（同图案优先凑三消、容量安全性、翻牌收益估计）→ 单步决策 choose() / 连点计划 planSequence() / 道具兜底
   ├─ FrameGeometry.swift 帧方向归一（自动判断横竖屏）与坐标逆映射
   └─ Resources/templates.bin  87 个模板 × 40×40×3 Float32（由 Python 版样本用 tools/build_templates.py 生成）
   ▼
App/Overlay.swift 悬浮窗（windowLevel 10,000,000，除底部胶囊外全部触摸穿透）
App/HIDInjector.m IOHIDEventCreateDigitizerEvent + IOHIDEventCreateDigitizerFingerEvent 注入真实触摸
App/KeepAliveAudio.swift 静音音频保活
```

- **识别**：不依赖 OpenCV/第三方库。牌面边长自动估计（宽度的 5.8%–16.5%），环形滤波找白色/暗色牌框峰值，NMS 去重；卡槽木框与蓝色道具按钮用颜色掩膜 + 形态学闭运算 + 连通域定位；每个牌面中心 40×40 区域与模板做去均值归一化互相关，取最高分。
- **决策**：核心是「卡槽容量」——卡槽 7 格，任意时刻放入后若剩余空位不足以在可见范围内凑出三消就会失败。评估每种图案的候选：当前可点的该图案张数 k、卡槽已有张数 cnt、点完后能否安全凑成 3 张/凑对、点掉后能翻开多少张被压牌（估计），综合打分；没有安全点击时才建议道具。
- **自动点击**：点击坐标是**识别时所用的那一帧**里卡片的中心，经坐标逆映射回设备坐标。HID 注入方式参考 Lakr233 `vphone-cli` 的 `vphoned_touch.m`：`IOHIDEventSystemClientCreate` → `IOHIDEventCreateDigitizerEvent`（hand 事件，transducer=1）→ `IOHIDEventCreateDigitizerFingerEvent` 追加手指 → `IOHIDEventSetIntegerValue(hand, (11<<16)|25, 1)` → `IOHIDEventSystemClientDispatchEvent`；按下 range=1/touch=1，60ms 后抬起 range=0/touch=0。

## 5. 验证状态与已知限制（如实说明）

**已验证（本机 Python 版样本上）**
- 模板库：87 模板 / 16 类；用与 Swift `areaResampleRGB` 相同语义的面积重采样生成模板并在 shot1 / shot4 / shot5 的 70 个图标上复评，**70/70 = 100%** 与 cv2 版分类一致。
- Python 参考版（`../sheep-helper/`）：5 张真实截图，8 个 unittest 全过；仿真可解牌局 100% 通关、留一截图图标分类 96.6%。
- 720 宽分析分辨率是实测选定的：360/432/540 会让高密度牌局顶层漏检 21/19/22 张，540 还会误检卡槽；720 下牌面约 55–60px，接近模板来源 shot4 的 64px。

**未验证（本机为 Windows，无 Xcode / Mac / iPhone 实机；以下依赖 GitHub Actions 的 macOS 构建与真机测试，请以实际运行结果为准）**
- Swift 版 `SheepCore` 的 XCTest 断言（`SheepCore/Tests`：16 类 87 模板、shot1/shot4/shot5 的卡牌数/卡槽/可点集合/前 9 步计划、旋转与逆映射）——由 CI 的 `swift test` 执行。
- `xcodebuild` 编译、XcodeGen 工程生成、未签名 IPA 打包——由 CI 的 `build` job 执行。
- ReplayKit 广播扩展的实际帧方向（可能默认横屏，需「画面旋转」调整；`FrameRotation.auto` 会按宽高自动判断）与真实 iPhone 屏幕下 720 宽分析效果。
- **跨应用悬浮窗显示与触摸穿透**：`OverlayWindow(windowLevel: 10_000_000)` 是本项目的设计假设，TrollStore 环境下能否在游戏上方显示未真机验证；若不能显示，App 内实时预览和自动点击仍不受影响（自动点击不依赖浮层）。
- **TrollStore 是否保留自定义 entitlements**：`App/SheepHelper.entitlements` 里声明了 `platform-application`、`com.apple.private.security.no-sandbox`、`com.apple.private.hid.client.event-dispatch`、`com.apple.private.hid.client.event-dispatch.internal`、`com.apple.private.hid.manager.client`、`com.apple.accessibility.api`、`task_for_pid-allow`、`get-task-allow` 等。如果安装后首页显示「HID 注入：不可用」：用 `ldid -e` 或 TrollStore 的 entitlements 查看功能检查二进制是否带有这些键；没有的话需要用 `ldid -S<entitlements> SheepHelper` 重新签名后再用 TrollStore 安装（或在 TrollStore 中开启「支持自定义 entitlements」相关设置，视版本而定）。
- iOS 后台保活：静音音频 `AVAudioSession(.playback, .mixWithOthers)` + `UIBackgroundModes: audio` 是常用保活方式，但系统策略可能回收；若切到游戏后超过 1.8 秒收不到新帧，App 会提示重新开启广播。
- 微信小游戏里「羊了个羊」的牌面大小、配色与原生 App 可能有差异，阈值（置信度、旋转）需要按真机画面微调；识别不到时优先用相册截图识别定位问题。

## 6. 目录结构

```
sheep-helper-ios/
├── project.yml                  XcodeGen 工程描述（App + Broadcast 扩展 + 本地包 SheepCore）
├── SheepCore/                   纯 Swift 识别与决策包（iOS 15 / macOS 12，可独立 swift test）
│   ├── Sources/SheepCore/       Models Masks RingFilter Components IconBank Vision Solver FrameGeometry
│   ├── Resources/               templates.bin（87 模板×4800 Float32 LE） templates_index.json
│   └── Tests/SheepCoreTests/    VisionTests SolverTests GeometryTests + Fixtures/{shot1.jpg,shot4.png,shot5.png}
├── Shared/                      FrameProtocol（TCP 帧协议） FrameSender（扩展侧发送）
├── BroadcastExtension/          ReplayKit 录屏扩展：SampleHandler.swift Info.plist entitlements
├── App/                         主 App：AppDelegate ContentView AppModel Settings LivePipeline FrameServer
│                                Overlay PreviewRenderer PhotoAnalyzeView BroadcastPickerView
│                                HIDInjector.h/.m KeepAliveAudio Info.plist entitlements Assets.xcassets
├── tools/                       build_templates.py（模板库生成） make_icon.py（图标生成） fetch_assets.py（还原二进制资源）
├── scripts/build_ipa.sh         在 macOS 本地构建未签名 IPA
└── .github/workflows/ios.yml    CI：swift test → xcodegen → xcodebuild → 打包 IPA → 发布 latest release
```

## 7. 二进制资源与重新生成模板库

- **拉取仓库后先还原二进制资源**：GitHub 仓库只保存文本源码，`templates.bin`、3 张测试截图、`icon-1024.png` 共 5 个二进制文件由 `python3 tools/fetch_assets.py` 按 SHA-256 校验后下载恢复（CI 的 test / build job 与 `scripts/build_ipa.sh` 都会自动执行这一步）。恢复后的文件已在 `.gitignore` 中忽略。
- 重新生成模板库（可选，需要本地有 Python 版样本）：

```bash
python tools/build_templates.py --eval    # 需要 Pillow + numpy + opencv-python，样本取自 ../sheep-helper 的截图
```

## 8. 参考

- Lakr233/vphone-cli · `VPhoneDaemon/Native/vphoned_touch.m`（IOHIDEvent 触摸注入签名）
- xuanxt/PTFakeTouch（进程内触摸注入，跨应用不可用，未采用）
- mango6i/iOS-AutoTap（TrollStore 连点器，无源码，仅作路线参考）
- TrollStore：<https://github.com/opa334/TrollStore>

## 9. License

MIT（见 `LICENSE`）