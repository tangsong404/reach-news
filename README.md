# Reach News

Reach News 的手机客户端，包含 SwiftUI iOS 客户端与 Kotlin + Jetpack Compose Android 客户端。
两端连接 `reachapi.niuma.art` 的真实 `/api/v1` 接口，共用离线 fixtures 与客户端契约，
不再使用内置样例数据。

## 项目

- `ReachNews/` — SwiftUI iOS 客户端，由 `project.yml` 经 XcodeGen 生成工程。
- `android/` — Kotlin + Jetpack Compose Android 客户端。
- `Fixtures/` — 真实响应形状的样本，供单元测试与 Preview 使用。
- `docs/client-contract.md` — 客户端侧契约（归一化、状态映射、分页、轮询、鉴权）。
- `docs/backend-api-connector-credentials.md` — 连接器凭据改为用户自连后的前端要求、接口与验收（2026-12-16）。
- `docs/development-notes.md` — 开发踩坑与工作流（环境限制、凭证、CI、测试、iOS 与 Comet 的坑）。新会话先读这个。
- `docs/adr/` — 本轮重设计的关键决策。
- `GLOSSARY.md` — 跨端共享的术语表。
- `.github/workflows/build.yml` — 构建与测试，全部在 GitHub Actions 上执行。

服务端的实测契约以 reach-news 仓库的 `API.md` 为权威。

## 结构

```
ReachNews/
  App/        入口、标签根视图、依赖装配
  Design/     语义 token 与可复用组件
  Domain/     领域模型、枚举、分页与筛选规则
  Data/       API 客户端、DTO、Keychain 与偏好存储
  State/      会话、日报流、频道、详情、追问的 Store
  Features/   日报流 / 详情 / 追问 / 频道 / 我的 / 连接
  Resources/  Assets.xcassets、zh-Hans 与 en 文案
```

## 本地构建

本仓库的构建与测试统一走 GitHub Actions；iOS 需要 macOS 与 Xcode，Android 需要
JDK 17 与 Android SDK。推送分支并开 PR 即可触发。

- `Android Compose APK` — 运行 Android 单测并执行 `./gradlew assembleDebug`。
- `Android Compose UI Tests` — 在 API 35 模拟器运行离线 Compose UI 测试。
- `iOS Unit Tests` — `xcodebuild test`，运行 `ReachNewsTests`。
- `iOS SwiftUI Device IPA` — 生成未签名 IPA。

## 配置

首次启动进入连接页：填入 Base URL（预填 `reachapi.niuma.art`），使用账号密码登录换取
7 天会话。客户端先检查 `/health`，再验证 `/api/v1/channels`，两项都通过才把会话
Token 写入平台安全存储。用户的连接器凭据在“我的”页设置区中的连接器列表配置。
