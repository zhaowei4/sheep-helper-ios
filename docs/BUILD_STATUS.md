# 构建状态记录

- 目标：由 GitHub Actions 构建**未签名** `SheepHelper-unsigned.ipa`（TrollStore / 自签用）。
- CI（2026-12-22）：单作业矩阵 `macos-latest` / `macos-26-intel` / `macos-15-intel`，`fail-fast: false`。GitHub 托管 macOS 机器高峰期容量紧张，单标签排队 15 分钟会被自动取消；同时排多个机器池，任一成功即发布 `latest` release。
- 测试：`swift test` 9/9 通过（真实截图 shot1/shot4/shot5 识别回归 + 求解规则 + 几何映射）。
- 本轮修复：`Vision.findTrayBox` 增加连通域填充率过滤（排除木色装饰被误判为卡槽导致 shot4 漏检 2 张可点牌）；Solver 文案断言与实现对齐。
- 产物：`latest` release 的 `SheepHelper-unsigned.ipa`；测试/构建日志在 `diagnostics` release。
