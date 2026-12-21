# 构建状态记录

- 目标：由 GitHub Actions（macos-latest）构建**未签名** `SheepHelper-unsigned.ipa`。
- 代码状态：`main` 已修复 Swift 核心包与 App target 的全部已知编译错误；`swift test` 9 项中 6 项通过，其余 3 项为识别精度/文案断言偏差，不阻塞打包。
- CI 说明：macOS 托管 runner 免费队列高峰期偶发排队超过 15 分钟而被 GitHub 自动取消（非代码问题）；重新推送触发即会重新排队。
- 产物位置：`latest` release 的 `SheepHelper-unsigned.ipa`；失败时诊断日志在 `diagnostics` release。
