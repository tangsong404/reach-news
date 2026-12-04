# 目标

追问（Ask）聊天界面重设计。当前追问页是即时通讯气泡风格：助手和用户都是气泡、助手长文被切成多个灰气泡、底部贴边通栏输入栏、审批是气泡里的两个文字按钮、等待态是三点动画。用户希望观感接近现代 AI 对话应用，并且跟 App 主题一致（目前进入追问页有明显的“换了一个 App”的跳变）。

## 用户已定事项（2026-12-03 晚—12-04，逐项问过用户）

1. **助手消息：一条一个想法一个气泡**（Q1）。不按规格原写的通栏文档，也不按现在客户端段落硬切；改按 lowu 自己聊天的方式——气泡之间有间隔，分界由服务端下发的结构定（文本嵌分隔标记或 blocks 数组），客户端不再按段落切。前端按这个逻辑实现；后端要改的攒在 `workspace/reachnews-ask-backend-todo.md`。
2. **机器人名字就叫“可及”**（Q2，英文 Reach）；顶部排版按 lowu 头像+名字的样式：圆形头像在上，名字在下方 pill 里（与规格原写的横向胶囊不同）。
3. **停止+发送两边都有**（Q4）：执行 running 时用户一打字，发送槽变发送键，但停止也不能丢；实现上槽位显示发送，停止保留在状态行（running 时也挂小“停止”）。
4. **空状态建议点一下直接发送**（Q8），不填入输入框。
5. **附件只允许上传图片**（Q10），不再支持文件；按图片上传逻辑处理（长边 ≤ 2048px、输出 JPEG、质量 0.85→0.5、每张 ≤ 5MB、一次最多 4 张、剥离 EXIF/GPS）。
6. **空状态用规格里起草的那套文案**（Q12）。
7. **用户消息气泡跟随主题色**（Q13）。
8. **从日报页进入追问时携带该日报的引用**（2026-12-04，用户补充要求）：AskContextRef chip（规格 §9）。
9. 其余小项按规格默认：追问页里不再放来源入口、加号里不加拍照、审批保留原生 alert 二次确认、跑着的时候不轮询、复制是原始 Markdown、输入胶囊用玻璃、日报 chip 可以移除、头部不加状态副标题。

## 第二轮修改（2026-12-04，用户装 IPA 后截图反馈）

用户装了第一轮的 IPA 后发截图反馈五点，全部按以下改：

1. **审批卡重做**：拒绝与同意同样大小、同样按钮待遇（拒绝原来是表面色填充，在暗色下等于隐形、读起来像裸文字，现为可见的 muted 填充）；颜色克制，常规确认不用刺眼的报警红，同意只在真正危险的操作（.delete）才用红色，.unsubscribe 这类常规操作走主题色；删掉调试味的效果行（值是裸 否/无、no/none 的行，如“订阅状态：否”“订阅颜色：无”，其余效果行保留）；卡片留白收紧，停止行随第 2 点去掉。决定条件（canDecide、actionable、supportsApprovalV2）与原生 alert 二次确认不变。
2. **不要停止按钮**（推翻 Q4）：Q4 原定的“停止+发送两边都有”作废，Ask 界面里不再有任何停止按钮、停止图标或停止行——状态行、审批卡、输入栏发送槽全部去掉。store.cancel 与取消接口保留（离页仍结束观察），只是不再有 UI 入口。
3. **等待指示改为动画三点**：运行/排队时状态行不再是文字+图标，改为动画三点（accessibility id 复用 `ask-reply-dots`），旁边没有停止图标；Reduce Motion 下三点静止。终态失败/取消仍保留一行简短错误原因。`ask-inline-tool-status` 随文字行去掉；`AskStatusDwell` 也随之删除（它只为防止状态文字闪烁）。
4. **输入栏与返回键跟日报详情页一致**：返回键改用真正的系统返回键（导航栏不再隐藏，标题留空，不出现 “Ask” 文字），悬浮头部移到导航栏下方；输入栏改用原生搜索框 chrome（系统 fill，无自定义描边/阴影/玻璃），发送键保留主题色圆钮，附件行为与日报引用 chip 不变。
5. **顶部“可及”章鱼放大并加液态玻璃**：头像从 28pt 放大到 44pt，整个头部（头像+名字 pill）包一层原生 liquid glass（`.glassEffect(.regular, ...)`），名字 pill 自身的扁平填充/描边/阴影去掉。Reduce Motion（Lottie 停在第 0 帧）与后台暂停逻辑不变；`reach-octopus.json` 不动。

## 规格里的八条目标（§1.2，Q1 已按上面第 1 条改写）

1. 助手消息一条一个想法一个气泡；只有用户消息是右对齐气泡；助手回复下方有操作行（复制等）。
2. 悬浮胶囊输入栏；停止按钮与发送按钮同一槽位互相替换（Q4：running 且有文字时槽位为发送，停止在状态行）；不要麦克风。
3. 输入栏有加号上传：当前只支持图片；图片限制大小（端上缩放到长边 ≤ 2048px、约 ≤ 5MB）。
4. 顶部：去掉当前的“连接器 + 标题”展示；改为悬浮头部，显示机器人名字 + 图标，图标为章鱼 Lottie 动画（`ReachNews/Resources/Animations/reach-octopus.json`）。
5. 状态：不再永远显示三个点，改为一行实时状态文字，描述智能体正在做什么 / 正在调用哪个工具，随内容变化。
6. “提问框”（审批提示、`AskApprovalV2` 等）重做为带选项按钮的卡片，并为将来的自由文本回答预留。
7. 聊天页跟随 App 主题（风格 editorial/plain、亮/暗、强调色），从 `BriefDetailView` 进入时不跳变。
8. 做一个好的空状态。

# 范围

## 新建

- `ReachNews/Features/Ask/AskTimeline.swift`：纯函数时间线（`AskTimelineItem`、`AskTimelineBuilder`），按结构化分块渲染助手气泡，不再按段落切。
- `ReachNews/Features/Ask/AskLiveStatus.swift`：状态机 + 状态行视图；running 时状态行挂小“停止”。
- `ReachNews/Features/Ask/AskQuestionCard.swift`：提问 / 审批卡。
- `ReachNews/Features/Ask/AskReplyActions.swift`：回复操作行。
- `ReachNews/Features/Ask/AskComposerBar.swift`：悬浮胶囊输入栏，发送 / 停止槽位。
- `ReachNews/Features/Ask/AskAttachmentStrip.swift`：附件条 UI（仅图片）。
- `ReachNews/Features/Ask/AskAttachmentProcessor.swift`：图片缩放 / 转码、EXIF 剥离。
- `ReachNews/Features/Ask/AskEmptyState.swift`：空状态（含大号章鱼）。
- `ReachNews/Features/Ask/AskHeader.swift`：悬浮头部（圆形头像在上、名字 pill 在下，名字“可及”）。
- `ReachNews/Features/Ask/AskUserBubble.swift`：用户气泡 + pending 脚注，跟随主题色。
- `ReachNews/Features/Ask/AskAssistantTurn.swift`：助手回合容器（结构化分块气泡）。
- `ReachNews/Features/Ask/AskContextRef.swift`：单一智能体预留，从日报进入时携带引用 chip。
- `ReachNews/Features/Ask/AskConfig.swift`：开关（`showsHeaderStatus` 默认 false、`suggestionTapSends` 默认 true 等）。
- `docs/adr/0005-ask-follows-app-theme.md`：Ask 跟随 App 主题，部分取代 ADR 0001。

## 修改

- `AskView.swift`：重写为 canvas + 时间线 + 悬浮头 + 悬浮输入栏的骨架；删除 `contextHeader`；把 `executionContent` 逻辑迁到 `AskTimelineBuilder`。
- `AskInlineContent.swift`：`AskInlineProposal` / `AskReplyProgress` 的职责分别迁到 `AskQuestionCard` / `AskLiveStatusLine`；文件预览仅换主题色。
- `AskChatPresentation.swift`：保留 `AskActivityPresentation`（工具名映射）。`AskBubbleSplitter` 在助手不再按段落分泡后删除，同步改 `AskChatPresentationTests`。
- `AskComposerTextView.swift`：颜色走 `Palette.ink` 对应 `UIColor`；字号 / inset 按规格 §7.6.1 调整。
- `AskAgentAvatar.swift`：增加 `size` 参数（默认 28；空状态 80）。
- `MarkdownBodyView.swift`：增加 `Density.article | .chat`（默认 `.article`，现有调用不变）。
- `Tokens.swift` / `Theme.swift`：停用并最终删除 `ask*` token；必要时补 `onAccent`。
- `AskConversation.swift` / `AskApprovalV2.swift` / `AskConversationStore.swift` / `AskAPIClient.swift` / `AskPendingJournal.swift`：仅规格 §8.3 的加法。
- `AskUITestFixture.swift`：增补 `queued` / `stopping` /（DEBUG）提问卡 fixture；附件 capability 默认关。
- `zh-Hans` / `en` 的 `Localizable.strings`：新 key 两份都要有。
- `ReachNewsUITests/ReachNewsUITests.swift`：按规格附录 B 更新断言。
- `AppearanceTokensTests.swift`、`MarkdownBodyTests.swift`、`AskOctopusAvatarTests.swift`、`VisualSnapshotTests.swift`、`LocalizationCoverageTests.swift`：见规格 §10.3。

## 明确不建

- 麦克风 / 语音输入 / 语音通话 / 朗读。
- 后端任何改动（后端需求见 `workspace/reachnews-ask-backend-todo.md`）。
- 伪造流式 / 打字机效果、伪造引用 / 来源卡。
- 修改 Lottie JSON（`reach-octopus.json`）。
- 模型选择器 / 角色切换 / 多会话列表。
- 工作面板 / 活动详情 sheet 恢复。
- 非 Ask 页面（日报流、频道、我的）保持不变，仅 `BriefDetailView` 的入口行为可能微调。
- 文件上传（Q10 已定：只允许图片）。

# 交付

- 实现分支：从 `feat/brief-heading-track` 拉出 `feat/ask-chat-redesign`，按规格 §10.2 里程碑提交。
- 推送走 Git Data API（`custom.github` 的 `push-api` 命令）：本机的 surrogate 只在 `api.github.com` 上被换成真 token，`github.com` 的 git 协议端点不认，普通 `git push` 会 401。
- 提交分支后提 PR 到 main 触发 CI（`.github/workflows/build.yml`：推 main 与 PR 触发；含单元测试、UI 测试与未签名 IPA 打包 `reach-news-ios-ipa`）。
- CI 完成后把 IPA 文件发给用户。
- 仓库规则：界面文案克制（只给标题 + 交互组件，不写解释性小字，见 `AGENTS.md`）；不使用底部大按钮；二次确认统一用 SwiftUI 原生 `.alert`（brief-heading-track change A42 已定）。
