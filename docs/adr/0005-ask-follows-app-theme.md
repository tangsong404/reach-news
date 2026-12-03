# 追问（Ask）跟随 App 主题

追问页不再使用自己的近单色视觉语言，色彩体系统一为 App 主题：页面底色用
`Theme.canvas(for:mode:)`（与 `BriefDetailView` 同一调用），卡片与胶囊用
`Theme.surface(for:mode:)` + `Theme.cardStroke(for:)`，正文用 `Palette.ink`，
用户气泡与主按钮用 `env.appearance.accent`，气泡文字用 `onAccent`（`Palette.canvas`
优先，达不到 4.5:1 时在黑 / 白之间二选一）。

这部分取代 ADR 0001 里关于追问的那一段。ADR 0001 保留对日报 / 频道 / 我的
的描述；两套视觉语言的分裂不再适用于追问。

保留的差异只是版式，不是色彩：追问仍是聊天页——助手消息一条一个想法一个
气泡（分界由服务端下发的结构定，客户端不按段落切），用户消息右对齐气泡，
助手回复下方有操作行，输入栏是悬浮胶囊。风格（编辑 / 简洁）与亮暗仍由
`Theme.canvas/surface` 与 `typography` 自动体现，追问页内不写按风格分支的
颜色逻辑（输入胶囊在编辑风下如需实底是唯一的例外，见实现）。

随之删除 `Palette.askBackground/askSurface/askBubble/askUser/askUserText` 与
`NeutralTokens.ask*`，同步修改 `AppearanceTokensTests`；用户气泡的 24 种
（主题色 × 亮暗 × 风格）文字对比度由 `AskThemeContrastTests` 覆盖，要求 ≥ 4.5:1。

## 背景

用户从日报详情页进入追问时能明显看到“换了一个 App”：详情页是暖纸
`F5EFE2`（编辑风）或纯白（简洁风），追问页是写死的偏灰白 `F6F5F2`；
暗色下 `17140F` / `0C0C0C` 对 `14140F`。push 动画里两张底色并排可见。
同时主题色几乎不进入对话区域，用户气泡永远是近黑 / 米色。

## 放弃的方案

保留追问的独立配色、只把底色改成 `Theme.canvas`：表面上修了跳变，但气泡、
输入框、卡片仍是另一套色，主题色仍进不来，下一处跳变还会出现。
