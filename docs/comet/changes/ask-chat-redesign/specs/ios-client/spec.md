> **用户已定事项（2026-12-03 晚—12-04，用户逐项确认，优先于正文）**
>
> - Q1：助手消息**不是**通栏文档，也**不是**客户端按段落硬切；改按 lowu 聊天的方式——**一条一个想法一个气泡**，气泡之间有间隔，分界由服务端下发的结构定（文本嵌分隔标记或 blocks 数组），客户端不再按段落切。
> - Q2：机器人名字就叫**“可及”**（英文 Reach）；顶部排版按 lowu 头像+名字样式：**圆形头像在上，名字在下方 pill 里**（不是正文 §7.3 的横向胶囊）。
> - Q4：running 时用户一打字，发送槽变发送键，但停止也不能丢，逻辑是**“停止+发送”两边都有**（槽位显示发送，停止保留在状态行）。
> - Q8：空状态建议点一下**直接发送**（不是填入输入框）。
> - Q10：附件**只允许上传图片**，不再支持文件；图片逻辑：长边 ≤ 2048px、JPEG、质量 0.85→0.5、每张 ≤ 5MB、一次最多 4 张、剥离 EXIF/GPS。
> - Q12：空状态用正文 §7.9.2 起草的那套文案。
> - Q13：用户消息气泡**跟随主题色**。
> - 从日报页进入追问时**携带该日报的引用**（AskContextRef chip，§9）。
> - 其余小项按正文默认：追问页里不再放来源入口、加号里不加拍照、审批保留原生 alert 二次确认、跑着的时候不轮询、复制是原始 Markdown、输入胶囊用玻璃、日报 chip 可以移除、头部不加状态副标题。
> - 后端要改的部分攒在 `workspace/reachnews-ask-backend-todo.md`（结构化分块、仅图片上传），由用户发给后端开发。
> - 第二轮修改（2026-12-04，用户装 IPA 后截图反馈，优先于正文与上面的 Q4 等条目）：
>   - Q4 已推翻：**不要停止按钮**——状态行、审批卡、输入栏发送槽里的停止全部去掉，发送槽只剩发送；store.cancel 与取消接口保留，无 UI 入口。
>   - 等待指示不再是实时状态文字行，改为**动画三点**（id `ask-reply-dots`）；终态失败/取消仍保留简短错误行；Reduce Motion 下三点静止；`ask-inline-tool-status` 废弃，`AskStatusDwell` 删除。
>   - 审批卡重做：拒绝与同意同尺寸同待遇（拒绝为可见的 muted 填充）；同意只在 .delete 操作时用红色，.unsubscribe 走主题色；值是裸 否/无、no/none 的效果行去掉，其余保留；决定条件与原生 alert 二次确认不变。
>   - 返回键用真正的系统返回键（导航栏可见、标题留空），悬浮头部在导航栏下方；输入栏用原生搜索框 chrome（系统 fill，无自定义描边/阴影/玻璃），发送键保留主题色圆钮。
>   - 顶部章鱼头像 28pt → 44pt，整个头部加原生 liquid glass（`.glassEffect(.regular, ...)`）。

# 可及 Reach News · 「追问 / Ask」聊天界面重设计规格书

> 面向：负责实现的 coding agent（SwiftUI / iOS）。
> 性质：**只写规格，不含任何代码改动**；本文档不要求、也不授权 commit / push / PR。
> 基线：仓库 `tangsong404/reach-news`，分支 `feat/brief-heading-track`，头提交 `d4c6ced`（2026-12-03 22:18，Asia/Shanghai；提交说明 “Record verified v2 approval and themed octopus delivery”）。
> 编写日期：2026-12-03（Asia/Shanghai）。
> 部署目标：`project.yml` 中 `deploymentTarget.iOS = "26.0"`、`xcodeVersion = "26.0"`，Lottie 依赖 `lottie-ios` `exactVersion 4.6.1`。

---

## 0. 如何阅读本文档（标记约定）

| 标记 | 含义 |
|---|---|
| ✅ | 已在 `d4c6ced` 源码 / 仓库文档中核实，附文件路径与类型名 |
| 🔶 | **建议值 / 设计提案**，数字与文案需用户确认后才算定稿 |
| ❓ | 未能核实（参考产品的视觉细节或平台 API 细节），实现前请真机 / SDK 核对 |
| 🧩 | **后端 TODO**：前端先按契约占位（fixture / capability 开关），后端未就绪前不得在生产路径假装可用 |
| ⚠️ | 与仓库内既有“历史决定”冲突，需要用户明确确认后再动手（见 §4.7、§12） |

写给实现者的三条总原则：

1. **不要发明数据。** 仓库内多份文档（`docs/ask-client-plan.md` K1–K16、`docs/ask-approval-v2-client-plan.md` P1–P8）反复强调：不伪造 token 流、不伪造结构化引用、不显示原始工具标题 / 参数 / 路径。本规格延续这一点；凡需要新数据的地方都放进 §8 的“后端依赖表”。
2. **只做前端。** 所有改动限于 iOS 客户端；后端能力以 🧩 标出，并要求前端用 `AskCapabilities` 开关 + DEBUG fixture 先行。
3. **别破坏安全 / 幂等 / 恢复层。** `AskConversationStore`、`AskAPIClient`、`AskPendingJournal`、`AskV2Wire` 这一层有大量针对性测试（见 §4.6），本次重设计原则上只在视图层与其上的“视图模型”动刀，store 层只做 §8.3 列出的**加法式**改动。

---

## 1. 背景与目标

### 1.1 背景

可及（Reach）是一个由智能体驱动的小型应用生态。日报应用（`reach-news`，SwiftUI）里有一个“追问（Ask）”功能：在某期日报详情页，用户可向智能体提问，智能体异步执行（可读日报 / 归档素材、写文件、提出“创建 / 编辑 / 删除频道、订阅 / 取消订阅、创建 / 取消跟踪”等需用户审批的操作），并通过 SSE 事件 + 快照推送结果。

当前 Ask 页面是“即时通讯气泡”风格：助手和用户都是气泡、助手长文被切成多个灰气泡、底部是贴边通栏输入栏、审批是气泡里的两个文字按钮、等待态是三点动画。用户（tangsong）希望它的观感 **接近 Grok Bot / Meta Muse 这类现代 AI 对话应用**，并且 **跟 App 主题一致**（目前进入追问页会有明显的“换了一个 App”的跳变）。

### 1.2 本次重设计目标（来自用户原话的八条，编号沿用）

1. 助手消息 **通栏、文档式、无气泡**；只有用户消息是右对齐气泡；助手回复下方有 **操作行**（复制等）。
2. **悬浮胶囊输入栏**；**停止按钮与发送按钮同一槽位互相替换**；**不要麦克风**。
3. 输入栏有 **加号上传**：当前只支持 **图片和小文件**；图片必须限制大小（建议端上缩放到长边 ≤ 2048px、约 ≤ 5MB；文件约 ≤ 10MB + 类型白名单）——**这些数字均为 🔶 建议值，待确认**。
4. 顶部：**去掉**当前的“连接器 + 标题”展示；改为 **悬浮头部**，显示 **机器人名字 + 图标**，图标为章鱼 Lottie 动画（`ReachNews/Resources/Animations/reach-octopus.json`），参考 Grok Bot / Muse。
5. 状态：**不再永远显示三个点**，改为一行 **实时状态文字**，描述智能体正在做什么 / 正在调用哪个工具，随内容变化，参考 Grok Bot / Muse。
6. “提问框”（审批提示、`AskApprovalV2` 等）**很丑、也不像按钮**：重做为 **带选项按钮的卡片**，并为将来的 **自由文本回答** 预留。
7. 聊天页 **跟随 App 主题**（风格 editorial/plain、亮/暗、强调色），**从 `BriefDetailView` 进入时不跳变**。
8. 做一个 **好的空状态**。

### 1.3 未来后端方向（超出本次范围，但前端必须“长得下”）

- 整个 App 将变成 **一个单一智能体**，不再是“每期日报一个智能体会话”。
- 从日报发起提问时，**把该日报作为链接 / 引用** 带入对话。
- 前端需为此设计：**单一机器人身份**、**输入栏 / 消息里的链接 / 引用 chip**。后端部分一律标 🧩 TODO。

---

## 2. 范围与非目标

### 2.1 范围（本次要产出并实现的）

- Ask 页面的视图层重写：消息布局、操作行、顶部悬浮头、实时状态行、提问 / 审批卡片、悬浮输入栏、加号上传（含端上图片 / 文件处理管线与 UI）、空状态、主题一致、滚动 / 键盘 / 触感 / 动效、无障碍与暗色。
- 与之配套的：主题 token 调整、`MarkdownBodyView` 的“聊天密度”变体、时间线构建器（纯函数视图模型）、本地化字符串（zh-Hans + en）、单元 / UI / 预览测试更新。
- 为“单一智能体 + 日报引用”预留的前端抽象（`AskContextRef` 等，见 §9）。

### 2.2 非目标（明确不做）

| 非目标 | 说明 |
|---|---|
| 麦克风 / 语音输入 / 语音通话 / 朗读 | 用户明确“不要麦克风”。参考产品（Grok Bot、Muse、ChatGPT）中有此类入口，本次一律不做。 |
| 后端任何改动 | 包括上传接口、结构化提问协议、重新生成、反馈、单一会话接口。仅在 §8 列出需求。 |
| 伪造流式 / 打字机效果 | 仓库历史决定（`docs/ask-client-plan.md` §1）：实际 API 只有完整助手 message 事件；不伪造 token 流 / 阶段文本。 |
| 伪造引用 / 来源卡 | K13：不虚构结构化引用卡。 |
| 修改 Lottie JSON | `ReachNewsTests/AskOctopusAvatarTests.swift` 钉死了该文件：大小 47_245 字节、SHA-256、`w/h=512`、`fr=30`、`op=90`、单图层 `Octopus`、8 个换色 keypath。**不得改动 JSON**，只在运行时用 `ColorValueProvider` 换色（现状已如此）。 |
| 模型选择器 / 角色切换 / 多会话列表 | K14 未要求；单一智能体后续再议。 |
| 工作面板 / 活动详情 sheet 恢复 | 历史上已被用户否定（见 §4.7），不要恢复。 |
| 非 Ask 页面（日报流、频道、我的） | 保持不变，仅 `BriefDetailView` 的入口行为可能微调（§9）。 |

---

## 3. 术语表

| 术语 | 含义 |
|---|---|
| Ask / 追问 | 日报内的私人智能体对话功能；入口 `BriefDetailView` 右上角按钮与底栏 `NativeSearchField`。 |
| Conversation | 服务端“当前身份 × 具体 briefID”的私人会话；类型 `AskConversation`。 |
| Message | `AskMessage`：`role`（`user`/`assistant`）、`kind`（`text`/`approval_decision`）、`seq`、`text`、`executionId`。 |
| Execution | `AskExecution`：一次后台执行。状态 `queued → running → waiting_approval → completed/failed/cancelled`；`active` = running/queued/waiting_approval。 |
| Activity | `AskActivity`：执行内的一次工具调用，含 `toolName`、`title`、`status`（代码里明确用到 `running`、`failed`）。 |
| Proposal | `AskProposal`：需要用户审批的动作（7 种 `operation`）；v2 版本带 `toolCallId/summary/effects/warnings/version/actionStatus`。 |
| Artifact | `AskArtifact`：服务端登记的文件（≤2MiB 纯文本预览）。 |
| 轮次 / Turn | 本文新增的视图概念：一条用户消息之后，同一次执行产生的连续助手消息 + 附属的状态 / 卡片 / 文件。 |
| 提问卡 / Question Card | 本文新增：统一承载“审批”和“将来的选项 / 自由文本问题”的卡片组件 `AskQuestionCard`。 |
| 上下文引用 / ContextRef | 本文新增：`AskContextRef`，描述被带入对话的对象（目前是一期日报）。 |
| 胶囊 / Pill | 悬浮输入栏的圆角胶囊容器。 |
| Liquid Glass | iOS 26 系统玻璃材质；仓库规则（`RootTabView.swift` 注释）：标签栏 / 导航栏用系统能力，不手写毛玻璃。 |
| Theme / Palette / Tokens | `ReachNews/Design/Theme.swift`、`Tokens.swift`：风格色 `Theme.canvas/paper/surface(for: ReaderStyle)` 与语义色 `Palette.*`。 |

---

## 4. 现状（`feat/brief-heading-track` @ `d4c6ced`）

### 4.1 架构总览

```
BriefDetailView ──(右上角 bubble 按钮 / 底栏 NativeSearchField)──► navigationDestination
        │                                                              │
        │ AskView(brief:, store: env.makeAskStore(briefID:),           ▼
        │         initialQuestion:, initialRequestID:)             AskView
        │                                                              │
        ▼                                                              ▼
 AppEnvironment.askStores[briefID]  ◄──────────────────────  AskConversationStore (@Observable, @MainActor)
        │                                                              │
        ▼                                                              ▼
 client.makePrivateAskClient() → AskAPIClient (AskServing)     AskURLSessionEventStream (SSE)
                                                              AskPendingJournal（本地待发送 / 待决定持久化）
```

- 入口：`ReachNews/Features/BriefDetail/BriefDetailView.swift`
  - 工具栏按钮 `ask-pill`（SF Symbol `bubble.left.and.text.bubble.right`），仅当 `env.session.capabilities.ask` 为真。
  - 底栏 `safeAreaInset(edge: .bottom)` 里是 `askBar` = `NativeSearchField(sendsQuestion: true)`（UIKit `UISearchBar`，回车键为 Send；id `brief-ask-field`）。`sendQuestion()` 生成 `pendingQuestion` + `pendingQuestionID = UUID().uuidString` 后 `showsAsk = true`。
  - 详情页背景：`.background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))`；进入 Ask 用 `.navigationDestination(isPresented: $showsAsk)`。
- 依赖装配：`ReachNews/App/AppEnvironment.swift` 的 `makeAskStore(briefID:)`，缓存字典 `askStores: [String: AskConversationStore]`（**按 briefID 分 store**），身份变化（`validateAskIdentity()`）时清空。
- 版本门槛：`AskConversationStore.supportsApprovalV2`（`protocolVersion == 2 && capabilities.approvalContinuation == true`，见 `AskSnapshot.supportsApprovalV2`）。v1 服务端下不提供审批入口。

### 4.2 文件清单与职责（逐文件）

#### 视图层（`ReachNews/Features/Ask/`）

| 文件 | 关键类型 | 职责与现状要点 |
|---|---|---|
| `AskView.swift`（约 16 KB） | `AskView`、`private struct AskMessageRow` | 整页：`VStack(spacing:0){ contextHeader; conversation; composer }`，背景 `Palette.askBackground`。含上下文头、滚动列表、执行附属内容 `executionContent(_:isLatest:)`、待发送项、输入栏 `composer`、`AskMessageRow`。 |
| `AskInlineContent.swift` | `AskInlineProposal`、`AskReplyProgress`、`AskFilePreview`、`AskFileShare` | 审批卡（气泡内 summary / effects / warnings + 两个文字按钮 + 原生 alert 确认）；回复进度（三点或文字，包在灰气泡里）；文件预览 sheet + 分享。 |
| `AskChatPresentation.swift` | `AskBubbleSplitter`、`AskActivityPresentation` | 把助手长文按空行 / 围栏 / 列表切成多段（每段一个气泡）；`toolName → 本地化 key` 的白名单映射（不显示原始工具标题）。 |
| `AskComposerTextView.swift` | `AskComposerTextView: UIViewRepresentable` | UIKit `UITextView`：背景透明、`textColor = .label`、`.systemFont(ofSize:)`、`textContainerInset(10,7,10,7)`；`sizeThatFits` 最小 44、最大 `fontSize*6+20` 并在超限时才 `isScrollEnabled`；`accessibilityIdentifier = "ask-composer-field"`。 |
| `AskAgentAvatar.swift` | `AskAgentAvatar`、`AskOctopusAnimation`、`AskOctopusAnimationContainer` | 32×32 Lottie 章鱼：`LottieAnimation.named("reach-octopus", bundle:.main, subdirectory:"Animations")`，`renderingEngine: .mainThread`，`loopMode .loop`，后台 / 窗口隐藏 `pause`，Reduce Motion 停在第 0 帧；`ColorValueProvider` 换色。 |
| `AskOctopusTheme.swift` | `AskOctopusTheme` | 8 个 keypath：`bodyKeypaths`（5 个：`Octopus.Right Hang Tentacle…` 等）+ `faceKeypaths`（3 个：眼 L / 眼 R / 嘴描边）；`palette(accent:traits:)` 用强调色作身体色，五官自动选黑 / 白保证对比 ≥ 4.5。 |
| `AskWorkPanel.swift` | — | 已清空，仅两行注释（工作面板与整页提案编辑器已被移除）。 |

#### 数据 / 状态层

| 文件 | 要点 |
|---|---|
| `ReachNews/Domain/AskConversation.swift` | `AskConversation/Message/Execution/Activity/Proposal/Artifact/Event/Snapshot/PendingMessage`、`AskClientError`、`AskValue`（宽松 JSON）。 |
| `ReachNews/Domain/AskApprovalV2.swift` | `AskCapabilities { approvalContinuation, askPromptEditable }`、`AskApprovalTarget/Warning`、`AskActionResult`、`AskDecisionReceipt`、`AskMinimalReceipt`、`AskPendingDecision`、`AskV2Wire.validate`（严格 required-nullable 校验）。 |
| `ReachNews/State/AskConversationStore.swift` | 核心 `@Observable` store：六个独立游标分页快照、SSE 观察、`apply(event)→patch→refresh()`、`send/retry/cancel/decide/retryDecision/reconcileReceipt/preview`、身份 / generation 保护、`revoke()`。 |
| `ReachNews/State/AskPendingJournal.swift` | 待发送消息、待决定的本地持久化（按 identity × briefID）。 |
| `ReachNews/Data/AskAPIClient.swift` | `AskServing` 协议与实现：`GET /api/v1/briefs/{id}/ask`、`GET /api/v1/ask/conversations/{cid}`、`POST /api/v1/briefs/{id}/ask`（202，`Idempotency-Key`）、`POST …/executions/{eid}/cancel`、`POST …/proposals/{pid}/decision`、`GET …/proposals/{pid}/receipt`、`GET …/files/{aid}`、`GET …/events`（SSE）。 |
| `ReachNews/Data/AskEventStream.swift` | `AskSSEParser`（字节碎片安全、≤1MiB 帧、注释心跳）、`AskURLSessionEventStream`（`timeoutIntervalForResource = 45`，所以 SSE 约每 ≤45 秒会正常断开重连）。 |
| `ReachNews/App/AskUITestFixture.swift`、`UITestLaunchFixture.swift` | DEBUG 离线服务端模拟；`UI_TEST_ASK_PHASE` ∈ `chat`/`waiting`/`tool`/其他（默认直接给一条助手回复“这是本篇日报的私人测试回复。联网搜索尚未配置。”）。 |

#### 设计系统（`ReachNews/Design/` 及相关）

| 文件 | 与 Ask 相关的点 |
|---|---|
| `Tokens.swift` | `NeutralTokens.askBackground/askSurface/askBubble/askUser/askUserText` + `Palette.ask*`（**独立于 Theme 的一套近单色色值**，见 §4.5）；`Space`（4/6/8/12/16/22/28）、`Radius`（8/12/16/pill）、`TypeFace`、`L10n`。 |
| `Theme.swift` | `ReaderStyle { editorial, plain }`、`ThemeTint`（ink/azure/emerald/ember/violet/teal）、`Theme.canvas/paper/surface(for:)`、`Theme.cardStroke(for:)`。 |
| `AppTypography.swift` | `@AppTypography var typography` → `ResolvedTypography`（`body(_:)/label(_:)/heading(_:)/scaledSize(_:)`…），乘以 `readingTextScale`（0.90–1.15）与系统 Dynamic Type。 |
| `Components.swift` | `PrimaryButton`（`env.appearance.accent` 底 + `Palette.canvas` 字）、`MessageStateView`、`LoadingLine`、`InlineNotice`、`PressableButtonStyle`（`.pressable`）、`ConnectorIconStack`（在 Channels 下）。 |
| `NativeSearchField.swift`、`KeyboardDismissObserver.swift` | 详情页底栏的 `UISearchBar` 包装；点空白收键盘的观察器（不拦截 `UIControl/UITextView`）。 |
| `Features/BriefDetail/MarkdownBodyView.swift` | `MarkdownBodyView` + `MarkdownBlockBuilder`：Foundation `AttributedString(markdown:)`（`.full`）切块：段落 / 标题 / 列表 / 代码块 / 引用 / 分割线；段落 `body(16)` + `lineSpacing(7)`；块间距 `Space.l`(16)；链接保持正文色 + 下划线 + 外链小图标（用户明确“不要颜色区分”）；**当前不处理表格 / 图片**。Ask 助手气泡调用 `style: .plain`。 |

### 4.3 当前视图树（精确到容器）

```
AskView
└─ VStack(spacing: 0)                                    .background(Palette.askBackground)
   ├─ [!inaccessible] contextHeader                      ← 要删（需求 4）
   │    VStack(alignment: .leading, spacing: 5)
   │     ├─ Button { dismiss() }  Text(brief.title)  label(13) inkSecondary lineLimit(1)
   │     └─ HStack { ConnectorIconStack(…) as Button → showsSources = true (id "ask-brief-sources") ; Spacer }
   ├─ [inaccessible] MessageStateView(.empty) + Button "重试"
   └─ [else]
      ├─ conversation  (ScrollViewReader → ZStack(.bottom) → ScrollView → LazyVStack(spacing: 14).padding(16))
      │    ├─ LoadingLine (isLoading)
      │    ├─ InlineNotice(error) + Button "重试"
      │    ├─ 空态：一行 Text(ask.private.empty) body(15) inkSecondary
      │    ├─ "加载更早" Button（messages.count > visibleMessageCount(80)）
      │    ├─ ForEach(messages.suffix(80)):
      │    │     AskMessageRow(message)                   ← 助手：拆成多个灰气泡；用户：右对齐黑 / 米气泡
      │    │     [message.role == "user" 且是该 execution 的最后一条用户消息] executionContent(execution, isLatest)
      │    ├─ ForEach(store.pending): 右对齐用户气泡 + “发送中 / 尚未确认接收，可核对后重试” + 重试按钮
      │    └─ Color.clear(1pt).id("ask-bottom")
      │   + “有新消息 · 回到底部” Capsule（hasNewMessages）
      └─ composer  HStack(alignment: .bottom, spacing: 8)  .padding(h12, v8) .background(Palette.askBackground)
           ├─ ZStack(topLeading){ placeholder Text ; AskComposerTextView }  .background(Palette.askSurface, RoundedRectangle(15))
           ├─ [store.running] 停止按钮 stop.fill 44×44 (id "ask-stop")
           └─ 发送按钮 arrow.up 44×44 圆（canSend ? accent : askSurface）(id "ask-composer-send")
toolbar: ToolbarItem(.principal){ AskAgentAvatar() }   .toolbar(.hidden, for: .tabBar)
```

`executionContent` 的内部顺序（✅）：

1. `execution.working`（running 或 queued）：
   - 取该 execution 下 `status == "running"` 的最后一个 activity。
   - 若 `isLatest || activity != nil` → `AskReplyProgress(textKey: cancelRequestedAt != nil ? "ask.private.stopping" : activity.map{ AskActivityPresentation.key(for: $0.toolName) }, waiting: status == "queued")`；
   - 否则 `Text("ask.private.status.<status>")`。
   - `status == "queued"` → “停止”文字按钮（id `ask-execution-cancel-<id>`）。
2. 否则若 `failed/cancelled` → 状态文字（`interrupted` 有专用文案）。
3. `waiting_approval` → “停止”文字按钮。
4. 该 execution 下 `status == "failed"` 的 activities → 红色提示文字（`web_search` 用 `ask.private.searchUnavailable`）。
5. 该 execution 的 proposals → `AskInlineProposal`。
6. 该 execution 的 artifacts → `Label(name, systemImage: "doc.text")` 灰气泡按钮（id `ask-file-<id>`）。

> 注意：执行附属内容是插在“**该 execution 最后一条用户消息之后**”，也就是**夹在用户消息与助手回复之间**（按 `seq` 排序后助手消息在其后）。审批决定消息（`kind == "approval_decision"`，role 为 `user`）属于同一个 execution，但卡片只出现一次（用 `anchor` 判断）。新时间线构建器必须**逐字保持这套锚定逻辑**（§8.1）。

### 4.4 数据流与流事件（✅ 代码 + 🧩 未知项）

**进入页面**：`AskView.task → store.activate(initialQuestion:requestID:)` → `refresh()`（六个游标从 0 起分页读完 `hasMore`，合并为 `messages/executions/activities/proposals/artifacts`，再按 `baseline` 重放后续页事件）→ 若有初始问题且尚未入队则 `submit` → 重试待决定 → `beginObservation()`。

**发送**：`send()` → `submit(AskPendingMessage(id: UUID, text))`：先写入 `pending` 并 `persistPending()`（`AskPendingJournal`），`api.enqueue` → 202 → 校验回执 → 合并 `message/execution`、移除 pending、清草稿（仅当草稿仍等于该文本）。失败 → `pending[i].unknown = true` + `refresh()` 核对（**稳定 requestId，不换 UUID 盲发**）。

**观察**：`beginObservation()` 在 `Task` 中循环：`stream.frames(for: api.eventRequest(conversationID:after:lastEventID))`。
- 帧里 `event == "access.revoked"` → `revoke()`（立即清空全部私有实体）。
- 其它帧 `JSONDecoder().decode(AskEvent.self, …)`（`{id, conversationId, executionId, type, payload, createdAt}`）→ `apply(event)` → **`patch(event)`（局部更新）然后 `await refresh()`（全量快照校正）**。
- 流结束（含正常 EOF，约 45s）→ `refresh()` → 休眠 `min(15, max(2, failures*2))` 秒 → 重连（带 `Last-Event-ID`）。

**`patch(event)` 实际处理的 payload 键**：`message`、`execution`、`decisionMessage`、`proposal`（v2 完整提案或 `minimal` 回执，分别校验）、`proposalId`+`status`、`executionId`+`status/cancelRequestedAt/error`；`type == "approval.action_started"` 记 `transientRunningProposals`。代码注释：“Unknown/new activity/proposal/artifact payloads omit fields; **refresh supplies the full safe entity**”。

**已知事件类型**（来自 `docs/ask-approval-backend-handoff.md`、`docs/ask-approval-v2-client-plan.md`、`Fixtures/AskApprovalV2/ask-approval-v2.json`）：`message.created`、`execution.queued`、`execution.running`、`execution.waiting_approval`、`execution.resumed`、`approval.requested`、`approval.decided`、`approval.action_started/succeeded/failed/skipped`、旧版兼容 `proposal.proposed`，以及无 id 的 SSE 事件名 `access.revoked`。
🧩 **仓库内没有任何 activity（工具调用）事件类型的契约样例**——现在工具状态只能靠“事件触发 → 全量快照 → `activities` 数组里出现 `status == running` 的条目”。这直接决定 §7.4 实时状态行的延迟与可行性（§8.2 提出事件契约）。

**重要性能事实**：每个 SSE 帧都会触发一次最多 10 000 页上限的全量 `refresh()`（有 `synchronizing/syncAgain` 合并，但仍是“每事件一次快照”）。实时状态行若依赖大量 activity 事件，会放大这一成本（§7.4.6、§8.3）。

### 4.5 主题处理现状与“跳变”成因（✅）

两套色并存（`docs/adr/0001-two-visual-languages.md`）：日报 / 频道 / 我的走“编辑风”；追问走“近单色工具风”，**ADR 原文写明参照 Grok Bot：黑气泡、大留白、底部 `+`/输入框/麦克风三件套**（这套“三件套”从未完整落地：`+` 在 `main` 上有占位但在 `feat` 被移除，麦克风从未实现）。

| 位置 | 日报详情页（`BriefDetailView`） | Ask 页 |
|---|---|---|
| 背景 | `Theme.canvas(for: style)`：editorial `F5EFE2`/`17140F`；plain `FFFFFF`/`0C0C0C` | `Palette.askBackground`：`F6F5F2`/`14140F`（**写死，不随 `ReaderStyle` 变化**） |
| 气泡 / 表面 | — | `askBubble` `EFEDE8`/`31312B`、`askSurface` `FFFFFF`/`1F1F1A`、`askUser` `121211`/`EDE9DF`、`askUserText` `F7F6F4`/`17170F` |
| 强调色 | `env.appearance.accent`（`ThemeTint`） | 仅发送键填充与章鱼身体用 accent；用户气泡永远近黑 / 米色，不跟 tint |
| 导航栏 | 系统 inline，背景同 canvas | 无专门 `toolbarBackground`（`main` 版曾有 `.toolbarBackground(Palette.askBackground, for: .navigationBar)`，`feat` 删除） |

后果：
- 在“我的 → 外观与阅读”选 **编辑风** 时，详情页是暖纸 `F5EFE2`，推入的 Ask 是偏灰白 `F6F5F2`；选 **简洁风** 时详情页纯白 `FFFFFF`、Ask 仍是 `F6F5F2`；暗色下 `17140F`（editorial）或 `0C0C0C`（plain）对 `14140F`。**push 动画里两张底色并排可见 → “跳变”。**
- `askBubble` 等表面不随风格变化；主题色几乎不进入对话区域。
- 输入框 `AskComposerTextView` 用 `UIColor.label` + `.systemFont`，没有走 `Palette.ink` 与阅读字号偏好的颜色体系（字号有传 `typography.scaledSize(15)`）。
- Markdown 代码块底色用编辑风 `Palette.paper`（`MarkdownBodyView`），放在 Ask 灰气泡里颜色不协调。
- 测试耦合：`ReachNewsTests/AppearanceTokensTests.swift` 对 `NeutralTokens.askBackground/askSurface/askBubble/askUser/askUserText` 做对比度断言（含 `testAskBubblesInvertInDarkMode`：`askUserText` 对 `askUser` ≥ 10:1）。**删除或改名这些 token 必须同步改测试。**

暗色模式本身是接了的（`Color(light:dark:)` 动态色 + 根上 `.preferredColorScheme(env.appearance.resolvedColorScheme)`），问题不是暗色坏，而是 **Ask 不跟随“界面风格”与主题色**。

### 4.6 现有测试与 accessibility id（改动时的“地雷图”）

单元（`ReachNewsTests/`）：`AskChatPresentationTests`（6 项：`AskBubbleSplitter` 5 项 + `AskActivityPresentation.key` 1 项）、`AskSnapshotTests`、`AskConversationTests`、`AskReconnectTests`、`AskRecoveryTests`、`AskDecisionSafetyTests`、`AskFileCancellationTests`、`AskApprovalV2*Tests`、`AskOctopusAvatarTests`（钉死 Lottie 文件与换色 keypath）、`AppearanceTokensTests`、`LocalizationCoverageTests`（新 key 必须 zh-Hans 与 en 都有）、`MarkdownBodyTests`（`MarkdownBodyView` 改动须保持默认行为）、`VisualSnapshotTests`。
交付记录（`docs/ask-client-verification.md`）：候选 `732384c` 单元 358 项 0 失败、UI 29 项 0 失败（离线 fixture）。**这是实现者的回归基线，不应降低。**

UI 测试（`ReachNewsUITests/ReachNewsUITests.swift`）里与 Ask 相关的 id 与断言（节选）：

| id / 断言 | 位置（测试名） | 影响 |
|---|---|---|
| `ask-view`、`ask-composer-field`、`ask-composer-send` | `testPrivateAskDarkAccessibilityLongMessageLayout` 等 | 保持不变 |
| `ask-bubble-assistant`（存在）、`ask-bubble-user` | 同上、`testAskReplyDotsUnderLatestUserMessageWithoutTopStatus` | 助手无气泡后 id 需改（§附录 B） |
| `ask-assistant-part-ui-assistant-1-2` | `testPrivateAskInlineApprovalFilesAndMultipleBubbles` | 不再分泡，需改 |
| `ask-reply-dots`（等待时存在 / 审批时不存在） | `testAskReplyDotsUnderLatestUserMessageWithoutTopStatus` 等 | 三点被替换，需改 |
| `ask-inline-tool-status`，`label == "正在读取本篇日报"`，`frame.minY ≥ ask-bubble-user.maxY` | `testAskSemanticToolStatusOccupiesReplySlot` | **建议保留该 id 与语义**，只改外观 |
| `ask-composer-add` **不存在**；`ask-work-button/panel` 不存在 | `testPrivateAskInlineApprovalFilesAndMultipleBubbles` | `ask-composer-add` 断言需随“加号”能力改（§7.7） |
| `ask-agent-avatar`，`label == "智能体"`，`frame.width ≤ 40` | `testQuestionUsesKeyboardSendOnly` | 头部仍要保留 32pt 头像且 id/label 不变；空状态大头像必须换 id（§7.9） |
| `ask-inline-proposal-ui-proposal`、`ask-proposal-approve/reject-ui-proposal`、`ask-execution-cancel-<id>`、`ask-file-<id>`、`ask-file-preview` | 审批 / 文件相关测试 | 保持 |
| 导航栏不存在 `staticTexts["Ask"]` | 多处 | 机器人名字不能叫 “Ask” |

UI fixture 阶段（`UI_TEST_ASK_PHASE`）：`chat`（waiting_approval + 提案 `ui-proposal`，`operation: channel.create`，`summary: "创建一个停用的测试频道，可以吗？"`，`effects: ["仅自己可见，当前保持停用"]`）、`waiting`（running 且无助手回复）、`tool`（running + 工具活动）。

### 4.7 与仓库内“历史决定”的冲突清单 ⚠️

| # | 历史决定（出处） | 新需求 | 处理建议 |
|---|---|---|---|
| H1 | `docs/ask-client-verification.md` “R1–R6”：*“用户已否定旧独立工作面板、**助手平铺正文**和**顶部处理状态**；新的有效要求是…**双方气泡和自然分泡**、最新用户消息下动态三点 / 真实工具同位状态”* | 需求 1 要求助手**通栏无气泡** | 视为用户最新意志：**推翻“助手气泡 / 自然分泡”**，保留“**不要**独立工作面板”。并且 **“顶部处理状态”仍然不要**——实时状态行放在**回复位**（用户消息下方），不放头部（§7.4）。需用户确认 H1，见 §12 Q1。 |
| H2 | `docs/ask-client-plan.md` K14 / §2 “发送与停止独立…不展示无实现的加号 / 上传 / 语音入口” | 需求 2 要求停止与发送**同槽位替换**；需求 3 要加号上传 | 以新需求为准；但加号 **在后端上传能力就绪前不得出现**（能力开关，§7.7、§8.2）。 |
| H3 | ADR 0001 “两套视觉语言” | 需求 7 要 Ask 跟随 App 主题 | 需要新增 ADR（建议 `docs/adr/0005-ask-follows-app-theme.md`）说明 ADR 0001 对 Ask 部分作废；日报与追问仍可保留“版式”差异，但**色彩体系统一**。 |
| H4 | K13 “不虚构结构化引用卡 / 问题选项” | 需求 6 的选项按钮、将来自由文本、引用 chip | 选项 / 自由文本卡与引用 chip 是**新协议**，前端只建组件 + fixture，真实数据 🧩 等后端。审批卡继续只用真实 `AskProposal`。 |
| H5 | v2 计划 P3：审批是“简短 summary + 轻量同意 / 拒绝”，“不再堆标题 / 目标 / 重复字段”，“长 prompt / tone 不硬截” | 需求 6 做成卡片 | 卡片要**保持简洁**；不得对 `effects`/`warnings` 做 `lineLimit` 截断或正则删减；`target` 仅在 summary 未包含其名称时才显示。 |
| H6 | K10 “最终原生 alert 确认” | 卡片按钮更像“一键决策” | 默认**保留** alert（行为不变），是否对非破坏性操作去掉 alert 作为开放问题 Q6。 |
| H7 | v2 计划“头像仅是界面占位，不作为模型实际运行证明” | 需求 4 头部显示章鱼 | 保持：头部章鱼**持续循环**，不与“工作中”状态联动（可选联动见 §7.3.5，默认关闭）。 |
| H8 | K6 “Stop 默认只停止当前 running；逐项取消排队任务” | 需求 2 同槽替换 | 保持语义：槽位里的“停止”只针对 `store.running`；排队 / 等待审批的取消入口留在状态行 / 卡片上（§7.6.3）。 |


### 4.8 “文字截图”：当前每种状态长什么样（基于代码推演；真机截图见 CI 产物 `screenshots-<run>/`）

> 以亮色 + 编辑风为例。尺寸为代码中的实际数值。

**A. 刚从日报点进来（有历史、助手已回复）**
顶部系统导航栏：左侧返回箭头，中间一个 32pt 章鱼（身体色 = 当前主题色，五官黑 / 白）。导航栏下面紧跟一小块“上下文头”：第一行是日报标题（13pt、次级灰、单行截断，可点 = 返回日报），第二行左侧是连接器图标叠（`ConnectorIconStack`，可点开来源 sheet）。内容区底色偏灰白（`F6F5F2`），而上一页（日报详情）是暖纸色 `F5EFE2`。
消息区：用户消息靠右，近黑色圆角 17 气泡（浅色字，15pt）；助手消息靠左，**每个自然段一个** 浅灰（`EFEDE8`）圆角 17 气泡，内边距 12，气泡之间间距 8；一整条助手回复看上去像一串聊天气泡。底部是通栏输入区：同背景色、左侧圆角 15 的白色输入框、右侧一个 44pt 圆形发送键（可发送时填充主题色）。没有加号、没有麦克风。

**B. 空会话**
消息区只有一行 15pt 灰字“关于这篇日报，想了解什么？”，贴在左上角。没有头像、没有建议、没有欢迎语。

**C. 用户刚发送、等待助手（`running`、无工具）**
用户气泡下面一个 40pt 高的灰色圆角块，里面 3 个 6pt 圆点，每 0.4 秒轮流高亮（Reduce Motion 下固定）。没有任何文字说明在做什么。输入区右侧多出一个 `stop.fill` 停止键（仅 `running` 时）。

**D. 工具执行中（`tool` phase）**
同一个灰色块里是一行 13pt 文字，如“正在读取本篇日报 / 正在查阅归档资料”，无图标、无动画。工具名只映射有限几种，未知工具 → “正在整理回复”。

**E. 排队（`queued`）**
同样的灰块，三点 + 无障碍文字“等待处理”；下面一个文字按钮“停止”。

**F. 等待审批（`waiting_approval` + v2 提案）**
没有三点。灰气泡里：一行 15pt summary（例：“创建一个停用的测试频道，可以吗？”）、若干 14pt effects 行、红色 footnote 警告；最后一行是两个**纯文字按钮**“同意”（跟随 tint 的文字色）、“拒绝”（红色 destructive），两者之间 18pt，**没有按钮外观**。点任一个先弹系统 alert “确认执行这项变更？/ 拒绝这项变更？”。气泡下面再有一个“停止”文字按钮。
→ 这就是用户说的“提问框丑、不像按钮”。

**G. 审批已决定**
卡片按钮消失，换成一行 12pt 文字：“决定已记录，等待智能体继续 / 业务操作已完成 / 已跳过此操作 / 已过期 / 已失效 / 失败”（`AskInlineProposal.statusKey`）。随后后端创建的用户消息“同意 / 拒绝”以普通黑气泡出现。

**H. 文件（artifact）**
灰气泡里 `doc.text` 图标 + 文件名（15pt），整块可点开 `AskFilePreview` sheet（纯文本 + 导出）。

**I. 待发送 / 发送未确认（`pending`）**
右侧用户气泡 + 下方 11pt 灰字“发送中 / 尚未确认接收，可核对后重试” + “重试”文字按钮。

**J. 滚动离开底部且来了新消息**
底部浮一个胶囊“有新消息 · 回到底部”（12pt，`askSurface` 底，仅有此一个元素）。

**K. 无权访问 / 撤权（`inaccessible`）**
整页 `MessageStateView(kind: .empty)`（`tray` 图标 + 文案 `ask.private.inaccessible`）+ 文字按钮“重试”（调用 `refreshSafeReceipts()`）。

**L. 加载错误**
`InlineNotice(kind: .error)` 红底条 + “重试”文字按钮。

---

## 5. UI 参考（Grok Bot / Muse 等）

用户指定 **Grok Bot、Muse** 作为 Ask 页的**视觉与交互参考**（不是产品对比，也不做市场分析）。ChatGPT / Claude 的 iOS 聊天界面仅在“输入栏槽位、回复操作行、上传限制”等与实现直接相关处作为补充参考。下列只摘对实现有用的版式 / 交互模式；**像素级、气泡 / 通栏等视觉细节官方文档大多未给出**（❓），以实现规格 §7 和用户提供的截图 / 真机为准。

> **版式依据是用户需求，不是“参考产品都这么做”。** “助手通栏无气泡、仅用户消息为气泡”来自需求 1。Muse 官方导览甚至说聊天页“感觉和即时通讯 App 很像，这是有意的”，故不得把参考产品的即时通讯形态反向覆盖需求 1。实现时若有冲突，以用户截图 / 真机和 §7 为准。

### 5.1 分领域：可落地的交互模式

**消息版式。** Grok Bot：聊天是主界面，工具活动、创建的文件、提问、审批请求与普通消息**并列出现在对话流里**；工作进行中仍可继续发送新指令。通栏 / 气泡的具体视觉 ❓。Muse：对话页“像发消息一样”；**不必等回复就可继续追问**。本项目：助手通栏文档式（需求 1）；保留“运行中仍可发送（排队追加）”。

**回复下方操作行。** ChatGPT 一类界面在助手回复下提供一排小图标（复制、分享等；反馈 / 重新生成 / 朗读亦常见）。本项目 v1 落地 **复制 +（可选）分享**；重新生成 / 反馈需要后端（🧩），默认隐藏；朗读不做。

**输入栏与停止。** 常见模式：加号在左，发送键（上箭头）在右；生成中若输入框为空，同一槽位变为停止。Grok Bot 支持粘贴文字 / 链接 / 图片、附加本地文件，进行中仍可发新指令；其语音通话按钮“仅在输入框为空时显示”——本项目明确不要麦克风，忽略语音入口。本项目采用：**悬浮胶囊 + 左加号 + 右发送 / 停止同槽替换**。

**上传限制（仅用于校准 🔶 建议值，非正式对标）。** 常见聊天应用的上限通常高于本项目建议：ChatGPT 单图约 20 MB、文档可达数百 MB；Claude 单图约 10 MB（单边可达数千 px）、聊天文件可达数百 MB。本项目建议更紧（长边 ≤ 2048 px、图约 5 MB、文件约 10 MB、数量更少），理由是移动端带宽、后端能力未定、私人会话存储成本；**待用户 / 后端确认**。限制以后端 `capabilities.attachments` 为准，客户端常量只作兜底。

**实时状态。** Muse：可在**屏幕顶部状态**看到“此刻在做什么”，点开能看正在做 / 做过 / 将要做、以及待许可的动作。Grok Bot：对话记录里逐步显示每一步。本项目用户要“实时状态文字行”，但历史上否定过“顶部处理状态”（H1），故采用 **对话流内状态行**（在回复位），不采用顶部状态条 + 活动日志 sheet。头部状态副标题默认关闭（§7.3.5）。

**审批 / 提问卡。** 参考产品的审批卡是**带明确按钮和警告语的卡片**（不是纯文字链接）。Grok Bot / Muse 常提供 “Allow once / Always allow / Deny” 等多档授权；Grok Bot 由聊天发起的卡片可不超时，且“发新消息而不回答会关闭未决卡片”。**本项目不得照搬多档授权与“始终允许”**：审批是一次性、绑定 proposal 版本与固定参数，**15 分钟过期**（✅ `AskProposal.actionable(at:)` + `expiresAt`），`docs/ask-approval-backend-handoff.md` 明确不做“始终允许”。因此卡片只设 **同意 / 拒绝** 两个选项。自由文本 / 选项问题须等后端协议（🧩）。

**头部 / 身份。** Muse：机器人出现在屏幕顶部（头像 + 身份）。本项目：悬浮头 = **章鱼图标 + 机器人名字**，居中；点击行为本次不做（预留）。

**空状态。** Muse 一类界面会在空对话提供“可以问什么”的建议。本项目空状态给 **3 条与当前日报相关的静态建议**（🔶，文案待确认）；不得假装由模型个性化生成。

---

## 6. 差距表（现状 vs UI 参考 vs 需求）

优先级：**P0** = 不做就不符合需求主旨；**P1** = 需求明确要求但可后做；**P2** = 打磨项。

| # | 领域 | 现状（✅ 文件 / 类型） | UI 参考（Grok Bot / Muse 等，含 ❓） | 用户需求 | 优先级 |
|---|---|---|---|---|---|
| G1 | 助手消息 | `AskMessageRow` 助手每段套灰气泡；`AskBubbleSplitter` 切段 | 版式 ❓；对话流内混排工具 / 文件 / 提问 | 通栏文档式无气泡；仅用户右对齐气泡（需求 1） | **P0** |
| G2 | 回复操作行 | 仅 `contextMenu` “复制完整消息” | ChatGPT 有复制 / 反馈 / 分享 / 更多 | 回复下方操作行（复制等）（需求 1） | **P0** |
| G3 | 输入栏形态 | `composer`：通栏、`askBackground` 底、圆角 15 输入框 + 独立发送 / 停止 | 悬浮 / 紧凑输入框 ❓ | 悬浮胶囊（需求 2） | **P0** |
| G4 | 停止与发送 | 停止（仅 `running`）与发送并排两个 44pt 键 | ChatGPT / Claude 同槽替换（中置信） | 同槽位替换（需求 2） | **P0** |
| G5 | 加号 / 上传 | 无（`main` 有占位、`feat` 已移除） | Grok Bot / ChatGPT / Claude 有 | 图片 + 小文件，限制大小（需求 3） | P1（🧩 后端） |
| G6 | 顶部 | `contextHeader` 显示日报标题 + 连接器图标叠；头像在导航栏 32pt | Muse 顶部头像承载状态 | 删标题 / 连接器；悬浮头：名字 + 章鱼 Lottie（需求 4） | **P0** |
| G7 | 状态 | `AskReplyProgress`：三点（无工具时）或一行文字，装在灰块里 | Grok Bot 流内逐步；Muse 顶部状态 | 实时状态行，随内容变化（需求 5） | **P0** |
| G8 | 提问 / 审批 | `AskInlineProposal`：气泡 + 文字按钮 + 原生 alert | Grok Bot 审批卡带明确按钮与警告 | 带选项按钮的卡片，预留自由文本（需求 6） | **P0** |
| G9 | 主题 | `Palette.ask*` 独立色；背景 `askBackground`；强调色几乎不进入 | — | 跟 App 主题，无跳变（需求 7） | **P0** |
| G10 | 空状态 | 一行灰字 | Muse 提供建议（Ideas） | 好的空状态（需求 8） | P1 |
| G11 | Markdown 排版 | `MarkdownBodyView` 为日报文章设计：16pt / `lineSpacing(7)` / 块间距 16；无表格；代码块用编辑风 `paper`、无复制键 | — | 聊天密度、可读（需求 1 的一部分） | P1 |
| G12 | 滚动 | 贴底跟随 + “新消息”胶囊；**自己发送时若不在底部也只出胶囊** | — | 自己发送必滚到底；回到底部圆钮 | P1 |
| G13 | 触感 / 动效 | 无任何 haptics；新消息无进入动画 | — | 发送 / 停止 / 复制 / 决定的轻触感；柔和进入 | P2 |
| G14 | 实时性 | 工具活动只能靠“事件→全量快照”；无 activity 事件契约 | Grok Bot 逐步实时 | 状态行要“随内容变化” | P1（🧩 契约 + 前端局部 patch） |
| G15 | 单一智能体 | `AskConversationStore(briefID:)`、`makeAskStore(briefID:)`、`AskView(brief:)`、journal 按 briefID | — | 前端设计要适配（上下文 chip、单一身份） | P1（抽象预留） |
| G16 | 来源入口 | 头部 `ConnectorIconStack` 点开来源 sheet（K13 “历史来源独立入口”） | — | 头部不再显示连接器 → **入口去向待定** | 待确认 Q3 |


---

## 7. 详细规格（按领域）

> 约定：下文所有数值默认 🔶（建议值），除非标 ✅。`pt` = SwiftUI 点。颜色一律使用语义 token（`Theme.*` / `Palette.*` / `env.appearance.accent`），**禁止在 `Features/Ask/` 内出现任何硬编码十六进制 / `Color(red:)`**（验收项 A-THEME-3）。字体一律走 `@AppTypography var typography`（`typography.body(_:)` / `.label(_:)` / `.heading(_:)` / `.scaledSize(_:)`），以继承“阅读字号偏好 × Dynamic Type”。

### 7.1 主题与色彩（需求 7）

#### 7.1.1 目标
进入追问页时，**背景色、导航区域、字体、强调色与 `BriefDetailView` 完全同源**；push 动画过程中两页底色一致、无“闪”。

#### 7.1.2 规则
1. 页面底色 = `Theme.canvas(for: env.appearance.style, mode: env.appearance.mode)`（与 `BriefDetailView` 现有 `.background(...)` **同一调用**，并加 `.ignoresSafeArea()` 让色铺到状态栏与底部安全区）。**移除** `Palette.askBackground` 的使用。
2. 取消 ADR 0001 中对 Ask 的“近单色独立语言”。新增 ADR：`docs/adr/0005-ask-follows-app-theme.md`（实现者按仓库 ADR 序号为准），写明：① 色彩体系统一；② 版式差异（聊天文档式）保留；③ 替代的是 ADR 0001 中涉及 Ask 的段落。
3. 语义映射（新）：

| 角色 | Token（亮 / 暗由 token 自身处理） | 用途 |
|---|---|---|
| 页面底 | `Theme.canvas(for:mode:)` | 整页背景 |
| 助手正文 | `Palette.ink` | 文档式正文 |
| 次级文字 | `Palette.inkSecondary` | 状态行、操作行图标、时间、说明 |
| 三级文字 | `Palette.inkTertiary` | 极次要提示（沿用 `ask.private.*` 小字） |
| 用户气泡底 | `env.appearance.accent` | 用户消息背景（见 7.1.3 的对比度要求） |
| 用户气泡字 / 发送键字 | `Palette.canvas`（与现有 `PrimaryButton` 一致）；若某 tint 不达标改用 7.1.3 的 `onAccent` | |
| 悬浮胶囊 / 卡片底 | `Theme.surface(for:mode:)`（**实现者先读 `Theme.swift` 核对其与 canvas 的实际差异**）；若与 canvas 视觉差 < 约 1.15:1（现有 askSurface 与 askBackground 就是 ≈1.1），必须靠 **描边 + 投影** 区分 | 输入胶囊、提问卡 |
| 描边 | `Theme.cardStroke(for:)`（✅ 已存在），0.5–1pt | 胶囊、卡片、头部胶囊 |
| 危险 / 警告 | `Palette.failedForeground`（✅ 现用于 `AskInlineProposal` 警告） | 警告行、失败提示 |

4. **不要**再使用：`Palette.askBackground/askSurface/askBubble/askUser/askUserText` 与 `NeutralTokens.ask*`。
   - 删除这些 token 的同时，**必须同步修改** `ReachNewsTests/AppearanceTokensTests.swift` 里对应断言（含 `testAskBubblesInvertInDarkMode`），并新增“用户气泡对比度”测试（见 7.1.3）。若想降低风险，可分两步：先停止引用，PR 末尾再删 token。
5. 导航栏：不再设置独立背景；使用系统（iOS 26）透明 / 玻璃导航栏，使页面色透出（与日报详情页一致）。

#### 7.1.3 用户气泡与强调色的对比度（必须验证）
- 用户气泡用 `accent` 填充、`Palette.canvas` 作文字色，这套组合与现有 `PrimaryButton` 一致（✅ `Components.swift`）。
- 但 **`ThemeTint`（ink/azure/emerald/ember/violet/teal）× 亮暗 × 风格(editorial/plain) = 24 种组合**，文字对比度必须 ≥ 4.5:1（正文 15pt）。**实现者必须写一个单元测试遍历这 24 种组合**（`AskThemeContrastTests`，仿 `AppearanceTokensTests` 的计算方式）。
- 不达标的组合：不要改 tint 本身；引入 `AppearanceStore.onAccent(for:)`（或 `AskOctopusTheme` 中已有的“黑 / 白二选一达标”逻辑，✅ 现已用于章鱼五官）选择黑或白文字。
- 默认 tint（`ink`）下：亮色 = 近黑气泡 + 浅字；暗色 = 近白气泡 + 深字 —— **与现在视觉基本一致**，用户不会觉得“突然全变了”，只有选了彩色 tint 的用户会看到彩色气泡。

#### 7.1.4 风格差异（editorial / plain）
- 仅通过 `Theme.canvas/surface` 和字体（`typography` 本身已区分）自动体现；Ask 页内不写 `if style == .editorial` 的分支，除非 7.6.2 的胶囊底色需要（见该节）。
- 助手正文用 `typography.body(16)`；editorial 风下若项目使用衬线正文字体，**Ask 沿用同一 `typography` 输出**，不要单独指定字体（避免和日报正文观感割裂）。

#### 7.1.5 无跳变验收
- 手工：编辑 / 简洁 × 亮 / 暗 四种组合，从日报详情点右上角“追问”和点底栏提问两个入口，慢速录屏逐帧看，push 过程中**无整屏色块切换**。
- 自动：快照测试（`VisualSnapshotTests` 风格）对 Ask 页与详情页取 (0,0) 像素色，断言相等。

### 7.2 页面骨架与布局（总体）

```
ZStack / NavigationStack destination
├─ Theme.canvas  (ignoresSafeArea)
├─ ScrollView ──────── 消息时间线（见 7.5）   .scrollEdgeEffectStyle(.soft, for: .top)
│    ├─ [空] AskEmptyState（7.9）
│    └─ LazyVStack(spacing: 0) { AskTimelineRow… ; bottom anchor }
├─ 顶部悬浮头部（7.3）           ← toolbar principal（首选）或 overlay（备选）
└─ 底部悬浮输入栏（7.6）         ← .safeAreaBar(edge: .bottom)（首选）或 .safeAreaInset（备选）
   └─ “回到底部”圆钮（7.10）叠在输入栏上方右侧
```

规则：
1. **整页水平边距 16pt**（助手文档、卡片、用户气泡外侧都以 16 为基线）；iPad / 横屏时内容列最大宽 **720pt 居中**（🔶），胶囊同宽。
2. **不再有 `contextHeader`**；`VStack(spacing:0){ header; list; composer }` 的纵向堆叠改为“内容铺满 + 上下悬浮件”，列表通过 `safeAreaBar` / `safeAreaInset` 自动获得上下内边距，**禁止手算“输入栏高度”再给列表加 padding**（键盘弹出时会错）。
3. 标签栏继续隐藏：`.toolbar(.hidden, for: .tabBar)`（✅ 现状）。
4. iOS 26 API（均 ❓ 需在 Xcode 26 上编译确认；这些名字已通过 Apple 文档镜像核对存在，但签名细节以 SDK 为准）：
   - `View.safeAreaBar(edge:alignment:spacing:content:)`：把内容放在边缘并与滚动边缘效果联动（首选，用于输入栏）。
   - `View.glassEffect(_:in:)`（默认 `.regular`，形状如 `Capsule()` / `RoundedRectangle`）、`GlassEffectContainer(spacing:)`（把相邻玻璃元素合并以避免采样叠加；输入栏里“加号 + 文本区 + 发送”整体只用 **一个** glassEffect，不要给每个按钮单独上玻璃）。
   - `View.scrollEdgeEffectStyle(_:for:)`（顶部用 `.soft`，让消息滚到头部下面时柔和淡出，**替代**现在没有的头部分隔线）。
   - 若某 API 在 Xcode 26.0 SDK 里签名不同：用 `safeAreaInset` + 手写 `Capsule().fill(Theme.surface…)` + 描边 + 投影作等价降级；**降级方案同样必须满足本规格的几何与对比度**。

### 7.3 悬浮头部（需求 4）

#### 7.3.1 视觉
- 屏幕顶部居中一枚 **悬浮胶囊**（玻璃或实底，见下），内含：`[章鱼图标 28pt] [8pt 间距] [机器人名字]`；左侧是系统返回键（保持系统控件，**不要自绘返回键**，以保留侧滑返回与无障碍）。
- 高度 40pt（视觉）、水平内边距 14pt、胶囊圆角（`Capsule`）、名字 `typography.label(15)` 加粗（semibold）、`Palette.ink`、单行。
- **不显示**：日报标题、连接器图标叠、副标题（见 7.3.5 的可选项）、状态点。
- 图标：`AskAgentAvatar`（✅ 现有）。需把固定 32pt 改成可传 `size`（默认 28 用于头部；空状态用 72–96）；Lottie 资源、换色逻辑（`AskOctopusTheme`）、Reduce Motion / 后台暂停逻辑 **全部保持**；`AskOctopusAvatarTests` 不应失败。
- 机器人名字：🔶 默认 `L10n` key `ask.agent.name`，zh-Hans “可及”，en “Reach”（**待用户确认名称**，见 §12 Q2）。**不得是 “Ask”**（✅ 多个 UI 测试断言导航栏里没有 `staticTexts["Ask"]`）。

#### 7.3.2 实现路径（首选 + 备选）
- **首选（A）**：保留系统导航栏（返回键 + 侧滑），把头部胶囊作为 `ToolbarItem(placement: .principal)` 的内容；视图本体自己加 `.glassEffect(.regular, in: Capsule())`，并对该 `ToolbarItem` 使用 `.sharedBackgroundVisibility(.hidden)` 去掉系统自动加的共享玻璃底，避免“玻璃套玻璃”。❓ 以上两个 API 的确切名称 / 行为需在 Xcode 26 编译确认。
- **备选（B）**：`.navigationBarBackButtonHidden(false)` 保持系统返回键，导航栏背景隐藏（`.toolbarBackgroundVisibility(.hidden, for: .navigationBar)`），头部胶囊用 `.overlay(alignment: .top)` 放在内容之上并避开安全区；需处理与返回键的水平避让（胶囊居中、最大宽度 = 屏宽 − 2×(返回键宽 + 16)）。
- 无论 A/B：**必须保留** `accessibilityIdentifier("ask-agent-avatar")` 于图标，新增 `ask-agent-name`（名字）、`ask-header`（整个胶囊）。

#### 7.3.3 行为
- 点击头部：本次**无操作**（预留未来“智能体资料 / 活动记录”）。不要给它加 `Button`，避免给用户“可点”的错觉（若设计需要可点，另议）。
- 随滚动：头部始终悬浮；内容在其下方被 `.soft` 边缘效果淡出，不额外加分隔线。
- 键盘弹出 / 收起：头部不动。

#### 7.3.4 无障碍
- 头部整体 `.accessibilityElement(children: .combine)`，label = 名字，trait `.isHeader`；图标 `accessibilityHidden(true)`（避免读两遍）。
- ⚠️ 现有 UI 测试 `testQuestionUsesKeyboardSendOnly` 断言 `ask-agent-avatar` 的 label 为“智能体”且 `frame.width ≤ 40`：实现后头像仍 ≤ 40pt，但 label 改为 hidden → 需要更新该断言为检查 `ask-agent-name` 的 label。见附录 B。
- Dynamic Type：名字 `minimumScaleFactor(0.8)`，头部整体 `dynamicTypeSize(...DynamicTypeSize.accessibility1)` 封顶，避免巨型头部吃掉屏幕。

#### 7.3.5 可选：头部状态副标题（默认关闭）
- Muse 把状态放在顶部。**本项目默认不做**（H1：用户曾明确否定“顶部处理状态”）。
- 若用户后来要，可在名字下加 11pt 副标题（与 7.4 状态行**同一数据源**），受 `AskConfig.showsHeaderStatus` 开关控制。头像在 working 时是否加强动画也同理（H7：默认不联动）。

#### 7.3.6 来源入口去向（G16 / Q3）
- 原 `ConnectorIconStack`（点开 `ConnectorListSheet`）随头部一起消失。默认：**Ask 页内不再提供来源入口**（日报详情页本来就有来源展示）。
- 若用户要保留：放进“日报引用 chip”（§9.3）的长按菜单或 chip 点击后的 sheet；不要放回头部。

### 7.4 实时状态行（需求 5）

#### 7.4.1 目标与形态
- 替换 `AskReplyProgress`（灰块 + 三点 / 文字）。新组件 `AskLiveStatusLine`：**无气泡、无底色**，一行文字（`typography.label(14)`，`Palette.inkSecondary`），左侧 14pt 小图标，位于**本轮回复末尾**、与助手文档左对齐（leading 16）。
- 文字**随智能体当前动作变化**，变化时淡入淡出，并带“流光”效果（文字上掠过一道高亮渐变，约 1.6s 一周期；Reduce Motion 下关闭）。
- **永不再显示三个点**（对应 UI 测试 id `ask-reply-dots` 废弃）。无数据时的兜底文案是现有的 `ask.chat.working`，不是动画点。

#### 7.4.2 位置（相对现状的变化）
- 现状：执行附属内容插在“该 execution 最后一条用户消息之后”（即用户消息与助手回复**之间**）。
- 新：**状态行永远是该轮的最后一个元素**（在已到达的助手消息之后、提问卡 / 文件之后）；只要 execution 仍 `running`/`queued`（或 `cancelRequestedAt != nil` 的“停止中”）就显示。这样 working 期间，新到达的助手消息出现在状态行**上方**，状态行始终贴着底部，像 Grok Bot / Muse 的“正在做…”。
- 保持 UI 测试语义：`ask-inline-tool-status` 的 `frame.minY ≥ ask-bubble-user.maxY` 仍成立（✅ `testAskSemanticToolStatusOccupiesReplySlot`）。

#### 7.4.3 状态机（输入 → 展示）

输入（全部来自现有 store，✅）：`AskExecution.status/cancelRequestedAt/error`、该 execution 下 `activities`（`toolName`、`status`）、`proposals`、`transientRunningProposals`。

| 条件（按优先级自上而下匹配） | 文字（key，🔶 文案） | 图标 | 附加控件 |
|---|---|---|---|
| `cancelRequestedAt != nil` 且仍 active | `ask.private.stopping` ✅（现有，“正在停止…”） | `stop.circle` | 无 |
| `status == "queued"` | `ask.private.queued` ✅（现为无障碍文字；用作可见文案“排队中…”） | `clock` | 次级文字按钮“停止”（✅ 现有 `ask-execution-cancel-<id>`） |
| `status == "running"` 且存在 `activity.status == "running"` | `AskActivityPresentation.key(for: toolName)` ✅（白名单映射，已有 key：`get_brief`→`ask.chat.readingBrief`、`read_item`→`ask.chat.readingSource`、`propose_action`→`ask.chat.preparingProposal`、`web_search`→`ask.private.searchUnavailable`、其它 / 未知→`ask.chat.working`；见 `AskChatPresentationTests`） | 随工具：读取 `doc.text.magnifyingglass`、检索 `magnifyingglass`、通用 `sparkles` | 无（停止在输入栏槽位） |
| `status == "running"` 且无 running activity | 复用 `ask.chat.working` ✅（现有兜底文案；**不要新增 key**，也不要再回到三点） | `sparkles` | 无 |
| `status == "waiting_approval"` | **不显示状态行**（卡片本身就是状态） | — | 卡片脚部有“停止”文字按钮（✅ 现有行为迁移到卡片，见 7.8） |
| `status == "failed"/"cancelled"` | `ask.private.status.<status>` ✅（`interrupted` 有专用文案） | `exclamationmark.circle` | 无；**静态**，不流光 |
| `completed` | 不显示 | — | — |

附加规则：
1. **最短停留 700ms**（🔶）：文字变化若距上次变化 < 700ms，则排队等待，只显示最后一个，避免工具快速切换时闪烁。
2. **同一文字重复不触发动画**。
3. **多个 running activity**：取 `createdAt` 最新的一条（现状“最后一个”，保持）。
4. **失败的 activity**（`status == "failed"`）：沿用现有红字提示行（`web_search` → `ask.private.searchUnavailable`），但样式改为文档流内的小型警告行（`exclamationmark.triangle` + `Palette.failedForeground` 文字 + 无底色），**位置在该 activity 发生之后、状态行之前**。
5. **不显示** `AskActivity.title` / `args`（✅ 历史决定：不展示原始工具标题 / 参数 / 路径；`AskV2Wire` 的 activity 必需键里包含 `args` 但客户端 `AskActivity` 结构刻意不解码它）。

#### 7.4.4 动效与可访问性
- 文字切换：`.contentTransition(.opacity)` + `.animation(.easeInOut(duration: 0.2), value: key)`；图标用 `.contentTransition(.symbolEffect(.replace))`。
- 流光：`TimelineView(.animation(minimumInterval: 1/30, paused: reduceMotion))` 驱动一个 `LinearGradient` 遮罩（`Palette.inkSecondary` ↔ `Palette.ink`），或用 `phaseAnimator`。**Reduce Motion：静止（纯 `inkSecondary`），仅保留文字切换的淡入淡出**。
- VoiceOver：trait `.updatesFrequently`；文字变化时**不要**每次都播报；仅在“工具阶段变化”且距上次播报 > 2s 时用 `AccessibilityNotification.Announcement(text).post()`（🔶）。
- 识别符：容器 `ask-live-status`；文字 `ask-inline-tool-status`（✅ 沿用，保证老测试可迁移）。

#### 7.4.5 可测试性
- 纯函数 `AskLiveStatus.resolve(execution:activities:proposals:transient:) -> AskLiveStatus?`（`struct { key: String, symbol: String, isTerminal: Bool }`），脱离 SwiftUI 单测，覆盖上表每一行 + 优先级冲突。
- fixture：沿用 `UI_TEST_ASK_PHASE`：`waiting`（无工具）→ `ask.chat.working`；`tool` → “正在读取本篇日报”；新增 `queued`、`stopping`（见附录 C）。

#### 7.4.6 “实时”的真实边界与性能（务必读）
- 现状（✅）：工具活动仅通过 `GET …/ask` 快照里的 `activities` 数组到达；每个 SSE 帧触发一次全量 `refresh()`（6 路游标分页）。**若后端不发 activity 事件，状态行只能在“别的事件”到来或下一次重连 / 快照时才更新**，用户看到的是“很久才变一次”。
- 因此前端工作分两层：
  1. **本次必做**：状态行组件 + 状态机 + 最短停留，基于现有 `activities`；
  2. **本次尽量做、不依赖后端**：`AskConversationStore.patch(_:)` 增加对 `activity.*` 事件的**局部合并**（若后端将来发），**不触发整页快照**（见 §8.3）；
  3. 🧩 **需后端**：发 `activity.started/finished` 事件（§8.2），并在 `execution.running` 事件里带一个“当前动作”的**公开枚举**（不暴露原始工具名 / 参数）。
- 在 (3) 就绪前，**可以**在 `running` 期间每 3–5 秒做一次轻量快照轮询以刷新 activities（🔶，仅当 SSE 活跃且 `running` 时；加抖动；`scenePhase != .active` 时停）。需用户同意，因为会增加服务端请求（Q7）。

### 7.5 消息版式（需求 1）

#### 7.5.1 总则
| 角色 | 呈现 | 对齐 | 背景 |
|---|---|---|---|
| 用户 | 圆角气泡 | 右 | `accent` 填充（7.1.3） |
| 助手 | **文档式**：直接在页面上排版的 Markdown，无容器 | 通栏（左右 16pt） | 无 |
| 审批决定（`kind == "approval_decision"`，role=user） | 与用户气泡同款，但更紧凑 | 右 | 同上 |
| 系统提示 / 失败 | 小号灰字 + 图标，居左，无容器 | 左 | 无 |

#### 7.5.2 用户气泡
- 圆角：`RoundedRectangle(cornerRadius: 20, style: .continuous)`（🔶，现为 17）；最大宽度 = 内容列宽 × 0.82（🔶；现为 `Spacer(minLength: 32)`）；内边距 h14 / v10；文字 `typography.body(16)`；`.textSelection(.enabled)`（🔶，需确认与 contextMenu 不冲突，冲突则只保留 contextMenu）。
- 长按菜单：`复制`（✅ 现有“复制完整消息”key，沿用）；分享（🔶 可选）。
- 与上一条的间距：用户气泡上方 **24pt**（新一轮的开始），气泡内多行不裁剪。
- 附件（§7.7）：若消息带图片，缩略图网格在文字**上方**（同一气泡内或气泡上方独立排；🔶 推荐：图片在气泡上方独立、右对齐、圆角 14、最大宽 220，文字气泡在其下）。
- 发送中 / 未确认（`pending`）：气泡半透明 0.6（🔶），下方 11pt 灰字“发送中 / 尚未确认接收，可核对后重试” + 文字按钮“重试”（✅ 行为不变，仅换主题色）。

#### 7.5.3 助手文档
- 容器：`VStack(alignment: .leading, spacing: 0)`，`.frame(maxWidth: .infinity, alignment: .leading)`，水平 padding 16，**无背景 / 无圆角 / 无描边**。
- 内容：整条 `message.text` **一次性**交给 `MarkdownBodyView`（不再经 `AskBubbleSplitter` 切段）。
- **`MarkdownBodyView` 增加“聊天密度”（Density）**（默认值保持现状 → `MarkdownBodyTests` 不变）：

| 属性 | `.article`（现状，日报） | `.chat`（新，Ask） 🔶 |
|---|---|---|
| 正文字号 | `body(16)` | `body(16)`（相同；字号偏好仍生效） |
| 行距 | `lineSpacing(7)` | `lineSpacing(5)` |
| 块间距 | `Space.l`(16) | 12（段落间）；列表项间 6 |
| 标题 | 文章级 | h1 22 / h2 19 / h3 17，半粗体；上方额外 8 |
| 代码块 | 编辑风 `Palette.paper` 底 | `Theme.surface(for:mode:)` 底 + `Theme.cardStroke` 描边，圆角 12，等宽 13pt，**横向可滚动**；右上角“复制”小按钮（`doc.on.doc`，✅ 无需后端） |
| 引用块 | 现状 | 左侧 3pt 竖线（`Palette.inkTertiary`）+ 缩进 12 |
| 链接 | 正文色 + 下划线 + 外链小图标（✅ 用户明确“不要颜色区分”） | **相同**，不改 |
| 表格 | ❓ `MarkdownBlockBuilder` 未处理 `\|` 表格（推断，需验证） | 🔶 v1 兜底：把表格块渲染为等宽 `Text` 横向滚动；v2 再做真表格 |
| 图片 | 无 | 无（本次不渲染远程图片） |

  - 实现方式：给 `MarkdownBodyView` 加 `var density: Density = .article` 参数（或环境值 `\.markdownDensity`）；现有 `style: .plain` 调用点不改。
- 选择 / 复制：助手文档整体 `.textSelection(.enabled)`（🔶，SwiftUI `Text` 支持；`AttributedString` 链接点击行为保持）。
- 流式 / 打字机：**无**。助手 message 整条到达，用 0.25s 淡入 + 6pt 上移（Reduce Motion：仅淡入）。
- 一条用户消息可能对应**多条**助手 message（同一 execution 先后到达）：每条之间 16pt，**共享一个操作行**位于该轮最后一条之下（见 7.5.4）。

#### 7.5.4 回复操作行（`AskReplyActions`）
- 位置：每个**助手回合**（同一 execution 的连续助手消息）最后一条下方；与正文间距 4pt；左对齐，16pt 左边距（图标视觉对齐正文左缘：按钮内部 padding 抵消）。
- 何时显示：该助手 message 已到达（本身就是完整的）**且** 该 execution 不再 `running/queued`（避免工作中按钮抖动）；`waiting_approval` 时也显示（文字已完整）。
- 按钮（v1）：
  1. **复制**：`doc.on.doc` → 点击后复制 **原始 Markdown 文本**（`message.text`；若一轮有多条，复制整轮，条间空行分隔）→ 图标换成 `checkmark` 1.5s（`.contentTransition(.symbolEffect(.replace))`）+ `.sensoryFeedback(.success, trigger:)`。key `ask.action.copy` / a11y“复制回复”。
  2. **分享**（🔶 可选）：`ShareLink(item: text)`，`square.and.arrow.up`。
- 🧩 **v2（后端 / 产品未定义，默认隐藏）**：重新生成 `arrow.clockwise`、👍 / 👎 反馈、朗读（**不做**）。组件里保留 `AskReplyAction` 枚举与可见性开关，**不要渲染无实现的按钮**（H2 / K14 精神）。
- 尺寸：图标 17pt、点击区 44×44（用 `.contentShape(Rectangle())` + `frame(minWidth: 44, minHeight: 44)`，行高视觉紧凑可用负 padding 补偿）；颜色 `Palette.inkSecondary`；按下 `.pressable`（✅ `PressableButtonStyle`）。
- id：`ask-reply-actions-<messageId>`、`ask-action-copy-<messageId>`。

#### 7.5.5 时间线构建器（视图模型，纯函数）
- 新文件 `Features/Ask/AskTimeline.swift`：`enum AskTimelineItem: Identifiable, Equatable`，`struct AskTimelineBuilder { static func build(store state) -> [AskTimelineItem] }`。
- 项目类型：`.user(AskMessage)`、`.assistant(AskMessage)`、`.replyActions(turnID, text)`、`.question(AskQuestionModel)`、`.artifact(AskArtifact)`、`.note(AskTurnNote)`（失败 / 中断 / 活动失败）、`.status(AskLiveStatus)`、`.pending(AskPendingMessage)`、`.loadEarlier`。
- 构建规则：
  1. 取 `messages.suffix(visibleMessageCount)`（✅ `visibleMessageCount = 80`，“加载更早”按钮保持，样式改为文字胶囊）。
  2. 按 `seq` 排序（✅ 现状）。
  3. **轮次头**：沿用现有“该 execution 最后一条用户消息”锚定判定（✅ 现状逻辑，**逐行搬迁并保持测试覆盖**，不要重新发明）；`approval_decision` 消息不当作轮次头。
  4. 同一轮内的元素排序（🔶 推荐）：按 `createdAt`（`JSONDate.parse`）升序，同刻按“消息 < 提问卡 < 文件 < 备注”，再按 `seq`；`.status` 与 `.replyActions` 固定在末尾。**回退方案**：若发现时钟 / 排序造成与既有 UI 测试不一致，退回“轮次头 → 附属内容（卡 / 文件 / 失败备注）→ 助手消息 → 状态行”。
  5. `pending` 项接在最后（✅ 现状）。
- 单测：每个状态（空 / 仅用户 / 运行中无助手 / 运行中有助手 / 等待审批 / 已决定 / 失败 / 多 execution / 超过 80 条 / pending）各一例，**断言 id 序列**。

#### 7.5.6 间距与节奏（汇总，单位 pt）
| 位置 | 值 |
|---|---|
| 页面水平边距 | 16 |
| 用户气泡 上方（新一轮） | 24 |
| 用户气泡 → 助手文档 | 16 |
| 助手文档内段间 | 12（`.chat` 密度） |
| 助手消息之间 | 16 |
| 文档 → 操作行 | 4 |
| 操作行 → 下一轮用户气泡 | 8 + 24 |
| 文档 / 卡片 → 状态行 | 12 |
| 列表底部 → 输入胶囊 | 由 safeAreaBar 提供，另加 12 |
| 提问卡上下 | 16 |


### 7.6 悬浮胶囊输入栏与“发送 / 停止同槽”（需求 2）

#### 7.6.1 结构
```
┌──────────────────────────────────────────────────────────────┐   ← 胶囊（整体一个玻璃 / 实底容器）
│ [附件条：缩略图 / 文件 chip，横向滚动；无附件时不存在]            │
│ ( + )   多行文本区（占位符）                         ( ↑ / ■ ) │
└──────────────────────────────────────────────────────────────┘
        左：加号 40×40（7.7）                右：发送 / 停止 同一 40×40 槽位
```
- 外边距：左右 12pt，底部 = 安全区 + 8pt（键盘弹出时贴键盘上沿 8pt，由 `safeAreaBar`/`safeAreaInset` 自动处理）。
- 内边距：水平 6、垂直 6；最小高度 52（单行时视觉为标准胶囊）；圆角 26（单行 = 胶囊；多行保持 26，呈圆角矩形）。
- 文本区：`AskComposerTextView`（✅ 现有 UIKit 包装）的调整：
  - 字号 `typography.scaledSize(16)`，颜色由 `.label` 改为 `Palette.ink` 对应的 `UIColor`（走 token，不再用系统 `.label`）；字体沿用 `.systemFont(ofSize:)`，**与 `typography` 的字体策略保持一致**（若 `typography.body` 用了自定义字体，则这里也要取同一 `UIFont`）。
  - `textContainerInset` 由 (10,7,10,7) 调整为 **(10, 10, 10, 4)**（🔶 左侧留给加号，右侧留给槽位的贴边视觉）；以 UI 实测为准，要求单行时文字视觉垂直居中于 40pt 槽位。
  - 高度：最小 40（容器 52），**最多 6 行**后内部滚动（✅ 现为 `fontSize*6+20` 上限，保持该策略）。
  - 占位符：由 SwiftUI `Text` 叠加（✅ 现状）；`Palette.inkTertiary`；**沿用 `AskView.composer` 现有的占位符 key（读源码确认；详情页底栏另有 `ask.bar.placeholder`）**，仅在“单一智能体”阶段（§9）才新增通用占位符（🔶“问点什么…”）。
  - 回车键：多行 `UITextView`，回车换行（✅ 现状），发送靠按钮。
  - `accessibilityIdentifier = "ask-composer-field"`（✅ 保持）。
- 容器视觉：
  - 首选：`.glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 26, style: .continuous))`（❓ `interactive()` 是否可用需编译确认；不可用则去掉）。
  - **必加**：`Theme.cardStroke(for:)` 0.5pt 描边 + 投影 `radius 16, y 4, opacity 0.10`（暗色 0.30）。原因：胶囊与页面底色对比度仅 ≈1.1，不加描边在 editorial 暖纸底上会“看不见边”。
  - 辅助功能：开启“降低透明度”时系统自动退化为实底；开启“增强对比度”时描边加粗到 1pt（`@Environment(\.colorSchemeContrast)`）。
- 不要出现：麦克风、语音通话、`@` 提及、模型选择器、表情。
- 键盘 / 焦点：首次进入**不自动弹键盘**（若带 `initialQuestion` 则直接发送，不聚焦）；点击页面空白处收键盘（沿用 `KeyboardDismissObserver` 的“不拦截控件”策略，若 Ask 页已使用）；列表 `.scrollDismissesKeyboard(.interactively)`。

#### 7.6.2 editorial 与 plain 的细节差异（可选）
- 默认两种风格共用同一玻璃胶囊。若设计走查觉得 editorial 暖纸底上的玻璃偏“冷”，允许 **仅 editorial** 改用实底：`Theme.surface` 填充 + 描边 + 投影（视觉等价、无玻璃）。这是唯一允许的 `if style == .editorial` 分支，须在代码注释中说明理由。

#### 7.6.3 发送 / 停止 同槽位状态表（✅ 语义来自 K6 / H8）

输入：`draftTrimmed.isEmpty`、`attachments`（就绪数量）、`store.running`（✅ 仅 `status == "running"`）、`store.canSend`/现有发送条件、`store.inaccessible`。

| # | 条件 | 槽位内容 | 点击行为 | 可用 |
|---|---|---|---|---|
| 1 | 无文字、无附件、未运行 | `arrow.up`，底色 `inkTertiary` 弱化 | — | ✗ 禁用 |
| 2 | 有文字或有就绪附件（不论是否运行） | `arrow.up`，`accent` 填充 + `Palette.canvas`/`onAccent` 箭头 | 发送（✅ 沿用 `store.send()`；运行中发送 = 追加排队指令，现有行为） | ✓ |
| 3 | 正在上传 / 处理附件，且无其它可发送内容 | `arrow.up` 弱化 + 小转圈 | — | ✗ |
| 4 | **运行中（`store.running`）且文字 / 附件为空** | `stop.fill`，同尺寸同位置，`accent` 填充 | 取消**当前 running 的 execution**（✅ 沿用现有 stop 的 action，`ask-stop`） | ✓ |
| 5 | `store.inaccessible` / 离线不可发 | 同 1 | — | ✗ |

- 4→2：用户在运行中开始输入，槽位变成发送（仍可排队追加指令，✅ 现有能力保留）。**取消能力不丢失**：同一轮的状态行（7.4）在 `queued` 时仍有“停止”文字按钮，卡片脚部（7.8）在 `waiting_approval` 时也有；`running` 时用户清空输入框即回到停止。**这是对“同槽位替换”的刻意折中**，见 §12 Q4。
- 符号切换：`Image(systemName: slotSymbol).contentTransition(.symbolEffect(.replace))` + `.animation(.snappy(duration: 0.2), value: slotKind)`；填充色切换同一动画。Reduce Motion：直接替换无动画。
- 尺寸：40×40 圆，点击区 44×44（`contentShape(Circle())` + 外扩）。图标 17pt semibold。
- 触感：发送 `.sensoryFeedback(.impact(flexibility: .soft), trigger: sendCount)`；停止 `.sensoryFeedback(.impact(weight: .medium), trigger: stopCount)`。
- id：发送 `ask-composer-send`（✅ 保持）；停止 `ask-stop`（✅ 保持）。**两个 id 同时只存在一个**（UI 测试用“存在性”断言当前槽位状态）。
- a11y：label 随状态变：发送 / 停止（`ask.composer.send` / `ask.composer.stop`）；hint 说明“停止当前回复”。

#### 7.6.4 发送后的行为
1. 立即清空文本与附件条；用户气泡以 `pending` 形态入列（✅ 现状）并**动画滚到底**（7.10）。
2. 收键盘？**不收**（连续追问体验），除非用户拖拽列表。
3. 发送失败：✅ 沿用 `pending.unknown` + “重试”流程；附件失败见 7.7.6。
4. 草稿持久化：✅ 现有 `store.draft`；附件**不持久化草稿**（v1，退出页面即丢；🔶 提示用户）。

### 7.7 加号与上传（需求 3）

> **前提**：后端目前**没有任何**附件接口（✅ `AskAPIClient` 只有 enqueue 文本 / 取消 / 决定 / 回执 / 文件下载 / SSE）。因此本节分两层：A. 纯前端（选择、校验、压缩、预览、UI）可先做并用 fixture 验证；B. 上传与发送（🧩）依赖后端，**在 `capabilities.attachments`（新）为真之前，加号按钮不显示**（遵守 K14 的“不展示无实现的入口”）。

#### 7.7.1 入口与菜单
- 位置：胶囊左下 40×40 圆形按钮，`plus` 图标 20pt，`Palette.inkSecondary`，无底色（按下 `.pressable`）；id `ask-composer-add`。
- 点击：`Menu`（系统菜单）三项（v1 两项，相机为可选）：
  1. **照片**（`photo.on.rectangle`）→ `PhotosPicker(selection:, maxSelectionCount: remaining, matching: .images)`；
  2. **文件**（`doc`）→ `.fileImporter(allowedContentTypes: whitelist, allowsMultipleSelection: true)`；
  3. （🔶 可选）**拍照**（`camera`）→ 需 Info.plist `NSCameraUsageDescription` 与 `UIImagePickerController` 包装；v1 默认不做（Q5）。
- 达到数量上限时：菜单项置灰并附说明；加号本身仍可点。
- 运行中是否可加：可（与可发送语义一致）。

#### 7.7.2 限制（🔶 全部为建议值，待用户 / 后端确认；对照 §5 上传限制参考）
| 项 | 建议 | 理由 |
|---|---|---|
| 图片格式 | 输入：JPEG / PNG / HEIC / HEIF / WebP / GIF（静态取首帧）；**输出统一 JPEG**（带透明的 PNG 先铺白底；或保留 PNG 且仍满足体积） | 常见聊天应用普遍接受 JPEG/PNG/GIF/WebP；HEIC 需转码 |
| 图片尺寸 | 端上缩放至 **长边 ≤ 2048 px**（不放大） | 低于常见聊天应用上限（Claude 单边 8000，建议 > 20 张时 ≤ 3000），移动端省流量 |
| 图片体积 | 处理后 **≤ 5 MB / 张**：JPEG 质量从 0.85 起每次 −0.1，至 0.5 仍超则报错“图片过大” | 与 Claude API 单图 5MB 持平，低于 ChatGPT 20MB / Claude 10MB |
| 图片数量 | ≤ **4** 张 / 条 | 控制成本 |
| 文件类型白名单 | `txt`、`md`（markdown）、`csv`、`json`、`pdf`（🧩 仅当后端能读；否则先不含） | 与现有“文本 artifact 预览 ≤ 2MiB”能力同族，先保守 |
| 文件体积 | ≤ **10 MB** / 个 | 常见聊天应用上限远高于此（ChatGPT 512MB / Claude 500MB），本项目是私人日报助手 |
| 文件数量 | ≤ **3** 个 / 条；图片 + 文件合计 ≤ **5** | |
| 总负载 | ≤ 20 MB / 条 | 防止一次性上传过大 |
| 元数据 | **剥离 EXIF / GPS**（见 7.7.3，ImageIO 重新编码即不带） | 隐私 |

#### 7.7.3 图片处理管线（纯前端，必须在主线程之外）
```
PhotosPickerItem ─► Data/URL ─► CGImageSource
   ─► CGImageSourceCreateThumbnailAtIndex(
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,   // 应用方向
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: 2048)
   ─► CGImageDestination (public.jpeg, quality 0.85→0.5) ─► 临时文件 (Caches/AskAttachments/<requestId>/<uuid>.jpg)
   ─► AskAttachmentDraft(state: .ready, thumbnail: 小图 160px)
```
- 封装为 `actor AskAttachmentProcessor`（或 `nonisolated` async 函数），**不得**在主线程解码大图。
- 内存：用 `CGImageSourceCreateWithURL`/`Data` + 缩略图 API（不要先 `UIImage(data:)` 解全尺寸）。
- 失败分类（枚举 `AskAttachmentError`）：`unsupportedType`、`tooLarge`、`decodeFailed`、`limitReached`、`readDenied`；每种有本地化 toast / 行内错误，**不弹 alert**。
- 单测：用测试包内的小图 fixture（含 EXIF 方向、HEIC、PNG 透明、超大尺寸）断言：长边 ≤ 2048、体积 ≤ 5MB、无 GPS 元数据、方向正确。

#### 7.7.4 文件处理
- `fileImporter` 回调的 URL 是 security-scoped：`startAccessingSecurityScopedResource()` → 复制到 `Caches/AskAttachments/<requestId>/` → `stop...`；**不要**长期持有原 URL。
- 校验：用 `UTType` 与实际头部嗅探；仅扩展名不可信；拒绝目录 / 包；拒绝符号链接逃逸；体积以复制后实际大小为准。
- 文本类文件读取前不做内容渲染；仅显示 chip（图标 + 名称 + 大小）。

#### 7.7.5 附件条 UI（胶囊内顶部）
- 横向 `ScrollView(.horizontal)`，间距 8，左右 padding 8，上下 8；出现 / 消失用 `.transition(.opacity.combined(with: .scale(0.96)))`，高度变化带动画。
- **图片缩略图**：64×64，圆角 14，`scaledToFill` 裁剪；右上角删除按钮：18pt `xmark.circle.fill`（`Palette.ink` 圆 + `canvas` 叉），点击区 44×44 向外扩展；底部可选显示 ALT 无。
- **文件 chip**：高度 64、最大宽 200，圆角 14，`Theme.surface` + 描边；左 `doc.text`(24pt)，右两行：文件名（`label(13)`，中间截断）+ 大小（`label(11)` `inkSecondary`）；右上删除同上。
- 状态：`preparing`（缩略图占位 + 转圈）、`ready`、`uploading(progress)`（圆环进度覆盖缩略图）、`failed`（红色感叹号 + 点击重试 / 删除）。
- 键盘 / 内容变化时胶囊整体高度动画；附件条不参与文本区滚动。
- a11y：每个附件一个元素：label “图片，1.2MB” / “文件 report.pdf，3.4MB”；删除按钮 label “移除附件”。
- id：`ask-attachment-strip`、`ask-attachment-<n>`、`ask-attachment-remove-<n>`。

#### 7.7.6 发送与失败语义（🧩 后端；前端先定契约）
- 流程：选择 → 本地就绪 → 点发送 →（上传每个附件得到 `attachmentId`）→ `enqueue(text, requestId, attachmentIds)`。
- **幂等**：附件按 `requestId + 序号` 去重；重试不得创建重复附件（沿用“稳定 requestId、不换 UUID 盲发”原则）。
- 部分失败：任一附件上传失败 → 整条消息保持 `pending`（`unknown` 否），附件条里该项显示重试；用户可删除失败项后继续发送。
- 持久化：`AskPendingMessage` 目前是 `Codable` 且由 `AskPendingJournal` 落盘；**要给它加 `attachments: [AskPendingAttachment]`（含本地临时文件相对路径）并保持向后兼容解码**（旧 journal 无该键 → 空数组）。App 被杀后恢复：文件还在 Caches 则可继续，否则标记失败。
- 清理：发送成功 / 用户删除 / `revoke()`（撤权）/ 身份切换时删除 `Caches/AskAttachments/<requestId>/`；启动时清理超过 24h 的孤儿目录。
- 展示历史附件：🧩 `AskMessage` 需新增可选 `attachments`（名称、mime、bytes、`thumbnailURL`/下载端点）；**注意 `AskV2Wire.validate` 对 `message` 的校验只检查“必需键都存在”，不禁止额外键（✅ 见 `AskApprovalV2.swift`）**，所以新增字段对旧校验是安全的，但仍要加测试。
- 后台上传：v1 仅前台（`Task` + `URLSession` 默认），进入后台则标记为“待重试”，前台恢复后自动重试一次。

#### 7.7.7 后端依赖（汇总到 §8.2）
`POST /api/v1/ask/attachments`（multipart 或 先签名 URL 再上传）、`capabilities.attachments {maxImages, maxFiles, maxImageBytes, maxFileBytes, allowedMime[]}`（**限制以后端下发为准，客户端常量仅作兜底**）、消息里引用 `attachmentIds`、读取附件缩略图端点、服务端病毒 / 类型校验。

### 7.8 提问卡 / 审批卡（需求 6）

#### 7.8.1 目标
把 `AskInlineProposal`（灰气泡 + 两个文字链接 + 状态小字）重做为 **统一的“提问卡”`AskQuestionCard`**：
- 今天承载 **审批**（`AskProposal`，真实数据）；
- 明天承载 **选项问题 / 自由文本回答**（🧩 协议未定，先做组件与 fixture）。

#### 7.8.2 数据模型（视图模型，不改网络层）
```swift
struct AskQuestionModel: Identifiable, Equatable {
    enum Source: Equatable { case approval(AskProposal), choice(AskChoicePrompt) /*🧩*/ }
    enum Phase: Equatable {
        case pending            // 可作答
        case submitting         // 提交中（仅锁该卡）
        case recorded           // 决定已记录，等待智能体继续 / 业务执行中
        case succeeded, failed, skipped, expired, invalidated
    }
    let id: String                 // = proposal.id / prompt.id
    let source: Source
    let title: String              // proposal.summary ?? 本地化“暂不支持”文案
    let details: [String]          // proposal.effects
    let warnings: [AskApprovalWarning]  // + 本地追加的 losesAccess 警告
    let options: [AskQuestionOption]    // approval: [reject, approve]
    let allowsFreeText: Bool            // approval: false；choice: 取决于后端 🧩
    let expiresAt: Date?
    var phase: Phase
}
struct AskQuestionOption: Identifiable, Equatable {
    enum Role { case primary, secondary, destructive }
    let id: String          // "approve" / "reject" / 后端 optionId
    let label: String
    let role: Role
}
```
- 映射函数 `AskQuestionModel.make(proposal:store:brief:now:)` **完整复刻** `AskInlineProposal` 现有判定（✅ `statusKey` 的 8 条分支、`losesAccess`、`proposal.isV2`、`store.supportsApprovalV2`、`proposal.actionable(at:)`、`store.canDecide(_:at:)`、`store.decidingIDs`、`store.transientRunningProposals`、`proposal.businessSucceeded`），并用单测逐条锁定。**不得放宽任何“可决定”条件。**

#### 7.8.3 视觉（`pending` 态）
```
┌──────────────────────────────────────────────┐  圆角 20；填充 Theme.surface；描边 Theme.cardStroke 1pt
│ (🛡 28pt 圆形 accent@12% 底)  需要你确认            剩余 12 分钟 │  头：图标 + caption 文案 label(12) inkSecondary；右侧到期提示（≤5 分钟才显示）
│                                                │
│ 创建一个停用的测试频道，可以吗？                    │  标题：body(16) semibold，Palette.ink，完整显示不截断
│ • 仅自己可见，当前保持停用                          │  effects：body(14) inkSecondary，每条前 6pt 圆点
│ ⚠ 将失去对当前频道的访问                            │  warnings：失败色小标签行（图标 + 文本），底 failedForeground@8%
│                                                │
│ ┌──────────┐ ┌───────────────────────────┐ │
│ │  拒绝     │ │         同意               │ │  两个等宽按钮，高 48，圆角 14；间距 10
│ └──────────┘ └───────────────────────────┘ │  拒绝：secondary（Theme.canvas 填充 + 描边 + ink 字）
│                                                │  同意：primary（accent 填充 + canvas/onAccent 字）
│                                  停止本次请求   │  脚部：次级文字按钮（仅 waiting_approval），label(13)
└──────────────────────────────────────────────┘
```
- 水平外边距 16；内边距 16；元素纵向间距 12。卡片与上下元素间距 16。
- 头部图标：审批 `checkmark.shield`；选项问题 `questionmark.bubble`；文案 key `ask.question.header`（🔶“需要你确认”；选项问题用“想确认一下”）。
- **按钮**：必须是真按钮（`Button` + 自定义 `AskOptionButtonStyle`：高度 ≥ 48、`.contentShape(Rectangle())`、按下缩放 0.97 + 变深、`.disabled` 时 0.4 不透明度），**不要**使用无外观的纯文字。**不要**依赖 `.borderedProminent`（✅ 已评估：ink 主题暗色下近白底 + 系统白字对比不足）；沿用 `PrimaryButton`（✅ `Components.swift`）的“accent 底 + canvas/onAccent 字”配色，并抽成 `AskOptionButtonStyle(role:)`。
- 角色色：`primary` = accent 填充；`secondary` = 描边按钮；`destructive` = `Palette.failedForeground` 文字 + 描边（🔶 `operation` 为 `*.delete` / `*.unsubscribe` 时 **“同意”按钮** 改用 destructive 配色以提示风险；“拒绝”永远是 secondary，不再用红色 —— 拒绝是安全操作）。
- 顺序：左“拒绝”右“同意”（iOS 习惯主操作在右 / 下）；`ViewThatFits` 在 Dynamic Type ≥ `xxxLarge` 或文案过长时改为纵向堆叠（同意在上）。
- **不要对 `title/details/warnings` 加 `lineLimit` 或做任何正则裁剪**（✅ H5 / P3：长 prompt / tone 不硬截）。`target`（频道 / 跟踪名）仅在标题未包含该名称时，以 `label(12)` 次级行补充。
- `losesAccess`（✅ `["channel.unsubscribe","channel.delete"]` 且 `payload.channelId == brief.channelID`）：现状只在原生 alert 里显示 `ask.private.accessWarning`；**改为同时在卡内作为一条 warning 行常驻显示**，alert 里继续带上（行为不减）。

#### 7.8.4 状态与过渡
| Phase | 展示 |
|---|---|
| `pending` | 如上；按钮可用条件 = ✅ 现有全套（`supportsApprovalV2 && isV2 && status == pending && actionable(at:)` 且 `store.canDecide(...)` 且不在 `decidingIDs`）；`TimelineView(.periodic(from:.now, by:15))` 保留，保证到期自动变灰 |
| `submitting`（`store.decidingIDs.contains(id)`） | 被点按钮内显示 `ProgressView`，另一个按钮 0.4 透明且禁用；**只锁这张卡，不锁聊天**（✅ 历史决定） |
| `recorded`（`actionStatus ∈ {queued,running}` 或 `transientRunningProposals`） | 按钮区折叠（高度动画 0.25s），换成一行：`hourglass`/转圈 + `ask.v2.decisionRecorded` 或 `ask.private.status.running`；标题与 effects 以 `inkSecondary` 保留 |
| `succeeded`（`businessSucceeded`） | `checkmark.circle.fill`（成功色）+ `ask.private.businessCompleted`；折叠为紧凑一行 + 标题 |
| `failed` | `exclamationmark.circle.fill`（失败色）+ `ask.private.status.failed` |
| `skipped` | `minus.circle` + `ask.v2.skipped` |
| `expired` / `invalidated` | `clock.badge.xmark` / `xmark.octagon` + `ask.private.status.expired/invalidated`；整卡 0.6 透明 |
| 不支持（`!supportsApprovalV2 \|\| !isV2`） | 保持文案 `ask.v2.unavailable` / `ask.v2.legacyUnavailable`，**无按钮** |
- 过渡：`.animation(.snappy, value: phase)`；高度变化用 `withAnimation` 包裹状态更新点。
- **“已决定”卡折叠后仍保留在时间线里**（作为审计痕迹），不要消失。
- 随后的“同意 / 拒绝”用户消息（`approval_decision`）仍以用户气泡出现（✅ 事实消息，不隐藏）。

#### 7.8.5 交互与确认
- 点击“同意 / 拒绝”：**保持现有原生 `alert` 二次确认**（✅ K10；key `ask.private.approveConfirm/rejectConfirm`、按钮 `ask.private.approve/reject`、取消 `common.cancel`；`losesAccess` 时 message 带 `ask.private.accessWarning`）。是否对“非破坏性”操作去掉二次确认 → §12 Q6，**默认不改**。
- 触感：点击 `.sensoryFeedback(.selection)`；决定成功 `.success`；失败 `.error`（`.sensoryFeedback(.error, trigger:)`）。
- 同一轮多张卡：按 `createdAt` 排列，各自独立。
- 到期倒计时：`expiresAt` 距现在 ≤ 5 分钟显示“剩余 N 分钟”（`Text(timerInterval:)`/`.relative`）；> 5 分钟不显示以减噪（🔶）。
- 卡片出现时：`AccessibilityNotification.Announcement("需要你确认：<title>")`；滚动到可见（若用户在底部）。

#### 7.8.6 将来：选项问题与自由文本（🧩，前端先做组件 + fixture）
- **选项问题**（`AskChoicePrompt`）：标题 + 可选说明 + 2–6 个选项。≤ 3 个选项：纵向整宽按钮（主要在上）；> 3 个：纵向列表行（每行 52pt，右侧 `chevron.right`）。选中后卡折叠为“你选择了：XXX”。
- **自由文本**：卡底出现一个单行→多行输入（圆角 14、描边）+ 发送按钮（`arrow.up` 32pt）；`allowsFreeText` 为真才出现；占位符 “或者直接告诉我…”。自由文本答案走**专用回答接口**，不走主输入栏（避免被当作新的提问而让 Grok Bot 式“发新消息会关闭未决卡片”的语义出现歧义；该行为属 Grok Bot，✅ 官方文档；本项目后端语义 🧩 待定）。
- 两者都**必须**由后端新协议支撑（§8.2 `question.requested` / answer 接口）。在此之前 **生产路径不得渲染**，仅在 `#if DEBUG` fixture / SwiftUI Preview 中出现。

#### 7.8.7 id 与测试
- 保留：`ask-inline-proposal-<id>`（卡容器）、`ask-proposal-approve-<id>`、`ask-proposal-reject-<id>`、`ask-execution-cancel-<id>`（脚部停止）。现有审批相关 UI 测试应**无需改动**即可通过（除“气泡”相关断言）。
- 新增：`ask-question-<id>`、`ask-question-option-<id>-<optionId>`、`ask-question-text-<id>`。
- 单测：`AskQuestionModelTests`（映射 + 条件不放宽）；UI：`testApprovalCardShowsRealButtons`（按钮 `frame.height ≥ 44` 且 `isHittable`）。

### 7.9 空状态（需求 8）

#### 7.9.1 何时显示
仅当：`store` 已完成**首次成功刷新**（新增 `hasCompletedInitialRefresh`，§8.3）**且** `messages.isEmpty` **且** `pending.isEmpty` **且** 没有 `initialQuestion` 待发送。否则：
- 首次加载中 → 骨架（3 条灰色圆角条形，宽度 90% / 70% / 50%，流光；Reduce Motion 静止），**不要闪一下空状态**；
- 有 `initialQuestion` → 直接显示该用户气泡 + 状态行。

#### 7.9.2 布局（居中于“头部与输入栏之间”的可视区域）
```
              [ 章鱼 Lottie 80pt ]            id: ask-empty-mascot（⚠️ 不是 ask-agent-avatar）
        关于这篇日报，想了解什么？                 title2 / heading 22 semibold，居中，Palette.ink
     可以问我这期的重点、背景或值得跟进的线索        label(14)，inkSecondary，居中，最多 2 行
 ┌──────────────────────────────────────────┐
 │ ✦ 这篇日报最重要的 3 件事是什么？             │  建议胶囊 ×3，整宽（最大 360），高 48，圆角 24，
 └──────────────────────────────────────────┘  Theme.surface + 描边，左 sparkles 图标，ink 字 14pt
 ┌──────────────────────────────────────────┐
 │ ✦ 帮我梳理一下事件的背景和来龙去脉            │
 └──────────────────────────────────────────┘
 ┌──────────────────────────────────────────┐
 │ ✦ 有哪些值得后续跟踪的线索？                  │
 └──────────────────────────────────────────┘
```
- 标题 / 副标题文案 🔶：沿用现有 key `ask.private.empty`（“关于这篇日报，想了解什么？”）作标题，副标题新增；建议三条为**静态本地化模板**（不是模型生成，**不得**假装来自智能体的个性化推荐）。
- 点击建议：🔶 默认 = **填入输入框并聚焦键盘**（用户可改再发）；开关 `AskConfig.suggestionTapSends`（默认 false）。Muse / ChatGPT 的确切行为 ❓ 未核实（Q8）。
- 章鱼：复用 `AskAgentAvatar(size: 80)`；循环动画，Reduce Motion 静止第 0 帧；换色逻辑沿用。
- 键盘弹起（可视高度 < 480pt）：隐藏副标题与第 3 条建议、章鱼缩到 56pt；`ViewThatFits` 实现。
- 出现 / 消失：淡入 0.3s；用户发出第一条消息后整体淡出 0.2s（不要留残影）。
- 其它空态变体：
  - **加载失败**：同一居中布局，`InlineNotice`（error 样式）+ 次级按钮“重试”（✅ 现 `refresh()`）。
  - **无权访问 / 撤权**（`inaccessible`）：居中 `MessageStateView(.empty)` + “重试”（✅ 行为不变，主题化）。
  - **能力不可用**（`!supportsApprovalV2` 的旧服务端）：聊天可用，不影响空状态。
- 单一智能体阶段（§9）：标题改为“今天想了解什么？”，建议改为通用模板，且若带了日报引用则为该日报的模板。

### 7.10 滚动、键盘与“回到底部”

| 场景 | 行为 |
|---|---|
| 首次进入且有历史 | 直接定位到底部（`.defaultScrollAnchor(.bottom)`，无滚动动画） |
| 用户发送 | **无论当前位置**，动画（0.3s `.snappy`）滚到底，使新气泡位于输入胶囊上方 |
| 新助手消息到达 & 用户在底部 | 保持贴底（新内容把视图推上去） |
| 新助手消息到达 & 用户已上滑 > 80pt | **不抢滚动**；显示“回到底部”圆钮（带小圆点表示有新内容） |
| 提问卡出现 | 若在底部则滚到卡片完整可见；否则同上提示 |
| 键盘弹起 | 保持当前内容相对输入栏位置，贴底用户继续贴底 |
| 点击“回到底部” | 动画滚到底，清除提示 |
- 现状（✅）：使用 `ScrollViewReader` + `onChange` + 底部锚点 `Color.clear(1pt).id("ask-bottom")` + 胶囊“有新消息 · 回到底部”。**可以保留 `ask-bottom` 锚点实现，但推荐迁移**到 iOS 18+ 的 `ScrollPosition` + `onScrollGeometryChange(for: Bool.self)` 计算 `isNearBottom`（阈值 80pt）。无论哪种，**行为表必须满足**，且 `isNearBottom` 判定写成可单测的纯函数。
- “回到底部”圆钮：40pt 圆，玻璃（`glassEffect` in `Circle()`），`arrow.down` 15pt；位于输入胶囊正上方、右对齐（trailing 16、bottom 12 于胶囊之上）；出现 / 消失 `.transition(.scale.combined(with: .opacity))`；id `ask-scroll-bottom`（✅ 旧胶囊 id 以现有为准，迁移时同步更新测试）。
- `.scrollDismissesKeyboard(.interactively)`；列表 `.scrollBounceBehavior(.basedOnSize)`。
- 80 条窗口 + “加载更早”：保持（✅ `visibleMessageCount = 80`）；点击后保持滚动位置不跳（插入前记录首个可见 id，插入后 `scrollTo`）。

### 7.11 动效与触感（汇总）

| 事件 | 动效 | 触感 | Reduce Motion |
|---|---|---|---|
| 发送 | 用户气泡自底部上滑 + 淡入（0.28s spring） | `impact(soft)` | 仅淡入 |
| 助手消息到达 | 淡入 0.25s + 上移 6pt | 无 | 仅淡入 |
| 状态文字变化 | 交叉淡入 0.2s | 无 | 同 |
| 状态流光 | 1.6s 周期 | 无 | 关闭 |
| 停止 / 发送槽切换 | 符号替换 0.2s | 停止：`impact(medium)` | 直接替换 |
| 卡片出现 | 淡入 + 自下 8pt | `warning` 一次（需要用户注意）🔶 | 仅淡入 |
| 决定成功 | 按钮折叠 0.25s，状态行淡入 | `success` | 无动画 |
| 复制 | 图标替换 | `success` | 同 |
| 附件添加 / 移除 | 附件条高度动画 | `selection` | 无动画 |
| 回到底部 | 滚动 0.3s | 无 | 无动画 |
- 触感一律用 `.sensoryFeedback(_:trigger:)`；**不用** `UIImpactFeedbackGenerator` 手动调用，除非在 UIKit 包装里。
- 章鱼动画：头部常驻循环（✅ 现状），后台 / 窗口不可见暂停（✅ 现状）。

### 7.12 无障碍、暗色、本地化

**无障碍**
- 所有可点元素 ≥ 44×44；所有图标按钮有 `accessibilityLabel`（本地化）。
- VoiceOver 阅读顺序：头部 → 时间线（按轮次，用户气泡 → 助手文档 → 操作行 → 卡片 → 状态）→ 输入栏。助手文档不要 `.combine`（长文需要按段 / 标题导航）；用户气泡 `.combine`。
- Dynamic Type：全部走 `typography`；检查 `accessibility3` 下：卡片按钮纵向堆叠、头部封顶、附件条不溢出、胶囊 6 行上限按字号缩放。
- 动态内容：状态行 `.updatesFrequently`；卡片出现播报；复制成功播报“已复制”。
- 对比度：文字 ≥ 4.5:1；非文字边界（按钮描边、胶囊描边）≥ 3:1（增强对比度时）。

**暗色**
- 全部 token 化；Lottie 用 `AskOctopusTheme.palette(accent:traits:)`（✅ 已按 traits 取色）；`glassEffect` 在暗色自动适配；投影在暗色改为更低不透明度 + 更淡的上沿高光描边（`Palette.ink.opacity(0.08)`）。
- 验收：`rg -n "Color\\(red|Color\\(hex|#colorLiteral|UIColor\\(red" ReachNews/Features/Ask` 为空。

**本地化**
- 所有新增字符串走 `L10n.string(key, locale:)`；**zh-Hans 与 en 两份 `Localizable.strings` 都要有**（✅ `LocalizationCoverageTests` 会失败）；新 key 清单见附录 A。
- 不拼接句子；数量用 stringsdict 或 `String(format:)` 配合 key。

### 7.13 边界情形清单（实现时逐条自检）

1. 超长无空格字符串 / 超长 URL：助手文档内换行不溢出；代码块横向滚动；用户气泡 `fixedSize(horizontal:false, vertical:true)`。
2. 助手消息为空串或仅空白：不渲染该条，也不渲染其操作行。
3. 一条助手消息很长（> 20k 字）：`LazyVStack` 内按 Markdown 块切分渲染，避免一次性布局卡顿；操作行“复制”复制全文。
4. 同一 execution 先后出现多条助手消息：共享一个操作行（7.5.4）。
5. 执行失败且无任何助手消息：只显示一行失败备注（✅ 现有文案），不出现操作行。
6. 离线：沿用 `InlineNotice` + 重试；发送键禁用或走 pending（✅ 现状行为不改）。
7. 中途撤权（SSE `access.revoked` 或 403）：✅ `revoke()` 清空私有实体；**同时清空输入栏附件 / 临时文件**，并回到 7.9 的“无权访问”变体。
8. 切换账号 / 身份：`validateAskIdentity()` 清缓存；附件临时目录同时清理。
9. 前后台切换：✅ 现有 `scenePhase` 逻辑不变；Lottie 暂停 / 恢复；状态行流光暂停。
10. iPad / 横屏：内容列 ≤ 720pt 居中；胶囊同宽；头部居中。
11. 键盘 + 6 行输入 + 附件条同时存在：确保胶囊不超过屏幕高度的 40%（超过则文本区内部滚动、附件条可滚动）。
12. 草稿（`store.draft`）与建议点击互相覆盖：点击建议时若草稿非空，**追加**到末尾并换行，不覆盖（🔶）。
13. `initialQuestion`：进入后**立即**显示用户气泡（pending）与状态行，禁止先闪空状态（7.9.1）。
14. 超过 80 条 / 搜索：不做搜索；“加载更早”保留。
15. 复制内容含 Markdown 语法：复制原始 Markdown，不做渲染后转换（🔶；Q9 若用户要“复制纯文本”再加长按菜单）。


---

## 8. 数据 / 模型与流事件需求

本节告诉实现者：**前端可以立刻用的数据**、**store 允许的加法式改动**、以及 **必须等后端的契约**。不要在生产路径伪造后两类数据。

### 8.1 时间线构建器必须保持的锚定逻辑（✅ 搬迁，不重写语义）

现有 `AskView.executionContent(_:isLatest:)` 把执行附属内容插在「该 execution **最后一条用户消息**之后」。新的 `AskTimelineBuilder.build(...)` 必须用单测锁住同一套判定，不得凭直觉重排：

1. 消息按 `seq` 升序；窗口为 `messages.suffix(80)`，更早的靠「加载更早」按钮露出（✅ `visibleMessageCount`）。
2. **轮次头** = 同一 `executionId` 下、`role == "user"` 且 `kind != "approval_decision"` 的最后一条用户消息。审批决定消息是普通用户气泡，不当作轮次头。
3. 该 execution 的 proposals、artifacts、失败 activity 备注、执行失败 / 取消备注，都挂在这个轮次上（不要挂到别的 execution）。
4. `.status`（`AskLiveStatus`）在该轮**末尾**（§7.4.2）：只要 execution 仍 `running`/`queued` 或处于「停止中」，状态行都在已到达的助手消息 / 卡片 / 文件之后。
5. `.replyActions` 在该轮最后一条助手消息之下，且仅当 execution 不再 `running/queued` 时出现（`waiting_approval` 时仍出现，见 §7.5.4）。
6. `pending` 接在时间线最后（✅ 现状）。
7. `inaccessible` / 首次加载 / 错误 不走时间线，走整页状态（§7.9）。

输入全部来自现有 store 字段：`messages`、`executions`、`activities`、`proposals`、`artifacts`、`pending`、`transientRunningProposals`、`decidingIDs`、`running`、`canSend` 等。**不要为了排版去改这些字段的含义。**

### 8.2 前端对后端的需求表（工具状态、提问卡、上传、单一会话）

| # | 能力 | 前端现在能做什么 | 需要后端提供什么 | 未就绪时的前端行为 |
|---|---|---|---|---|
| B1 | 实时工具状态 | 用快照里的 `AskActivity`（`toolName` + `status`）驱动 `AskLiveStatus`；未知工具映射为 `ask.chat.working`，**永不展示** `title` / `args` / 路径 | 🧩 建议事件：`activity.started` / `activity.finished`（payload 至少：`id, executionId, toolName, status, createdAt, finishedAt`）。可选：在 `execution.running` 上带一个**公开动作枚举**（如 `reading_brief` / `reading_source` / `preparing_proposal` / `working`），不要下发原始工具标题或参数 | 状态行照常工作，但更新可能滞后到下一次「别的 SSE 事件」或全量 `refresh()`。是否在 `running` 期间做 3–5 秒轻量轮询见 Q7，**默认不做**，除非用户同意 |
| B2 | 审批卡 | 已有完整 v2 协议（`AskProposal`、`decide`、回执、15 分钟过期、无「始终允许」）。卡片只是换皮，**不放宽** `actionable` / `canDecide` / `supportsApprovalV2` | 无需为「同意 / 拒绝」新增协议。若将来要「始终允许」必须先改 `docs/ask-approval-backend-handoff.md`，本次不做 | — |
| B3 | 选项问题 / 自由文本卡 | 组件 `AskQuestionCard` + `AskQuestionModel` + DEBUG fixture / Preview | 🧩 建议：`question.requested` 事件 + `AskChoicePrompt {id, executionId, title, body?, options[{id,label}], allowsFreeText, expiresAt?}`；回答接口（例如 `POST …/questions/{id}/answer`，body 为 `optionId` 或 `text`，带幂等键）。语义需明确：用户在主输入栏发新消息时，未决提问卡是保持、关闭，还是并行 | 生产路径**不渲染**；仅 `#if DEBUG` fixture 与 SwiftUI Preview |
| B4 | 附件上传 | 端上选择、校验、缩放、预览、附件条、临时文件、`AskPendingMessage` 扩展（本地） | 🧩 `capabilities.attachments {enabled, maxImages, maxFiles, maxImageBytes, maxFileBytes, maxTotalBytes, allowedMime[]}`；`POST` 上传（multipart 或签名 URL）返回 `attachmentId`；`enqueue` 增加 `attachmentIds`；历史消息带可选 `attachments[]`（名称、mime、bytes、缩略图 / 下载端点）。限制**以后端下发为准** | `capabilities.attachments` 非真时 **不显示加号**（K14）。不要做假上传进度 |
| B5 | 回复操作：重新生成 / 反馈 | 组件预留枚举，默认隐藏 | 🧩 相应 API 与事件；未定义前不得露出按钮 | 隐藏 |
| B6 | 单一智能体 + 日报引用 | 前端抽象 `AskContextRef`、输入栏 / 消息 chip（§9） | 🧩 会话不再按 `briefID` 切分；提问时把日报作为引用提交；历史消息回放带引用 | 仍按现有 `briefID` 会话工作；chip 可先用本地 `Brief` 渲染，发送字段标 TODO，不伪造已提交的服务端引用 |

事件契约的约束（延续仓库既有原则）：

- 不要发明 token 流、阶段文案、结构化引用卡。
- 新事件必须能被 `AskEvent`（`id, conversationId, executionId, type, payload, createdAt`）容纳；`AskV2Wire.validate` 若扩展 kind，必须同步单测。注意：现有 `message` 校验是「必需键都在」，**不禁止额外键**，因此给 `AskMessage` 加可选 `attachments` 对旧校验是安全的，但仍要加测试。
- `activity` 的 wire 必需键已包含 `args`（✅ `AskV2Wire` kind `"activity"`），但客户端 `AskActivity` **刻意不解码 `args`**。局部 patch 时继续忽略 `args` / `title` 的展示，只把 `id/executionId/toolName/status/createdAt/finishedAt` 合入数组。

### 8.3 允许的 store / 模型加法（不要做减法）

`AskConversationStore`、`AskAPIClient`、`AskPendingJournal`、`AskV2Wire` 是高回归风险区。本次原则上只做下面这些**加法**，并配单测。任何「为了 UI 方便改语义」都需要单独评审。

| 改动 | 说明 |
|---|---|
| `hasCompletedInitialRefresh: Bool` | 供空状态使用：首次成功 `refresh()` 之前不闪空状态（§7.9.1）。`revoke()` / 身份切换时复位 |
| `patch` 增加 `activity.*` 局部合并 | 若事件到达，更新 `activities` **不必立刻全量 refresh**（refresh 仍可作校正，但不要每个 activity 事件都走 6 路分页）。失败时回退到现有「patch + refresh」 |
| `AskPendingMessage.attachments` | 可选数组，`Codable` 向后兼容（旧 journal 无该键 → `[]`）。含本地相对路径、mime、bytes、状态 |
| `AskAttachmentDraft` / `AskAttachmentError` | 视图层或小组件模型，不必进 Domain 也可；若要进 journal 则放到 Domain |
| `AskCapabilities` 增加可选 `attachments` | 解码容错：字段缺失 = 不支持。不要因此让 `AskV2Wire` 的 snapshot 校验突然变严（现有 snapshot 对 capabilities 只要求已有键；新增可选键前先读 `AskApprovalV2.swift` 再改测试） |
| `enqueue` 请求体可选 `attachmentIds` / `contextRefs` | 仅当对应 capability 为真才发送。旧服务端忽略未知字段与否**未经核实**（❓），故必须受开关保护 |
| 清除附件临时目录 | 在现有 `revoke()`、`validateAskIdentity()`、发送成功路径里**顺带**调用清理，不要改这些函数的对外语义 |
| 主题：停用并最终删除 `Palette.ask*` / `NeutralTokens.ask*` | 视图层先停用；删除时同步改 `AppearanceTokensTests` |

**不要改**：六个游标分页、`Idempotency-Key` / 稳定 `requestId`、取消与决定的核对 / 重试、`AskV2Wire` 的 required-nullable 精神、Lottie JSON、`AskOctopusTheme` 的对比度算法（可被头部 / 空状态复用）。

---

## 9. 单一智能体适配（前端预留，后端 🧩）

目标：今天的 UI 已经「长得下」未来「全 App 一个智能体、从日报提问时把该期日报当作链接 / 引用」；但**本次仍按 `briefID` 会话工作**，不切换数据源。

### 9.1 身份

- 整个 Ask 页只展示一个机器人身份：头部名字 + 章鱼（§7.3）。不要再在头部放日报标题或连接器。
- `AskView` 继续接收 `brief:` 作为**当前入口上下文**（Phase 1），不要过早删掉这个参数。可加可选 `context: AskContextRef? = nil`，默认由 `brief` 生成。

### 9.2 `AskContextRef`（建议）

```swift
struct AskContextRef: Identifiable, Equatable, Hashable {
    enum Kind: String { case brief /*, channel, artifact — 预留 */ }
    let id: String          // 稳定 id，如 brief.id
    let kind: Kind
    let title: String       // 展示用，来自本地 Brief.title
    var href: String?       // 🧩 服务端引用地址，现在可空
}
```

Phase 1（本次）：从日报进入时，`AskContextRef(id: brief.id, kind: .brief, title: brief.title)`。会话仍是 `AskConversationStore(briefID:)`。chip 是纯展示 + 可移除（见下），**发送请求暂不带该字段**（或仅在 capability 打开时带，默认关）。

Phase 2（🧩 后端就绪后，另一次任务）：`AppEnvironment` 改为单一 ask store（不再 `askStores[briefID]`）；`AskPendingJournal` 的分区键改为 identity（不再 × briefID）；`enqueue` 带 `contextRefs`；历史消息回放带引用。**本次不要提前拆 journal 分区，以免把现有会话草稿弄丢。**

### 9.3 Chip 出现的位置与交互

- **输入栏**：胶囊上方或文本区顶部一枚可移除 chip（图标 `doc.text`、标题单行截断、`xmark` 移除）。从日报进入时默认带上；用户移除后，本条消息不再关联该日报（Phase 1：移除仅影响本地 UI，因为请求还不带引用；产品文案不要承诺「已引用」）。id：`ask-context-chip`、`ask-context-chip-remove`。
- **已发送的用户消息**：若该条带引用（Phase 2），在气泡上方或下方显示只读 chip，点击回到该期 `BriefDetailView`（需有 `briefID`）。Phase 1 不在历史气泡上画 chip，避免伪造「服务端已记录引用」。
- **不要把 chip 放回头部**。来源（连接器）入口若保留，走 chip 长按菜单或点击 sheet（Q3），不要复活 `contextHeader`。

### 9.4 与入口的关系

- `BriefDetailView` 右上角按钮与底栏 `NativeSearchField` 行为保持：仍 `navigationDestination` 推入 `AskView(brief:…, initialQuestion:…)`。
- 将来单一会话后，入口语义变为「打开同一个 Ask，并附上该日报 chip」——视图层用 `AskContextRef` 表达即可，store 切换留给 Phase 2。

---

## 10. 给实现者的实施计划

> 建议在同一分支 `feat/brief-heading-track`（或从其拉出的 `feat/ask-chat-redesign`）上按里程碑提交。每一步都应可编译、有预览、有对应测试。**不要先做一次巨大的 AskView 重写再补测试。** 安全 / 幂等层（store、API、journal、V2 wire）只做 §8.3 的加法。

### 10.1 建议组件与文件

**建议新建（xcodegen 会自动纳入 `ReachNews/` 与 `ReachNewsTests/` 源文件，不必改 `project.yml` 的源列表；若加资源或 Info.plist 键再改）：**

| 文件 | 主要类型 | 职责 |
|---|---|---|
| `ReachNews/Features/Ask/AskTimeline.swift` | `AskTimelineItem`、`AskTimelineBuilder` | 纯函数时间线 |
| `ReachNews/Features/Ask/AskLiveStatus.swift` | `AskLiveStatus`、`AskLiveStatusLine` | 状态机 + 状态行视图 |
| `ReachNews/Features/Ask/AskQuestionCard.swift` | `AskQuestionModel`、`AskQuestionOption`、`AskQuestionCard`、`AskOptionButtonStyle` | 提问 / 审批卡 |
| `ReachNews/Features/Ask/AskReplyActions.swift` | `AskReplyAction`、`AskReplyActions` | 回复操作行 |
| `ReachNews/Features/Ask/AskComposerBar.swift` | `AskComposerBar`、发送 / 停止槽位 | 悬浮胶囊输入栏 |
| `ReachNews/Features/Ask/AskAttachmentStrip.swift` | `AskAttachmentDraft`、`AskAttachmentStrip` | 附件条 UI |
| `ReachNews/Features/Ask/AskAttachmentProcessor.swift` | `actor AskAttachmentProcessor`、`AskAttachmentError` | 图片缩放 / 转码、文件拷贝、EXIF 剥离 |
| `ReachNews/Features/Ask/AskEmptyState.swift` | `AskEmptyState` | 空状态（含大号章鱼） |
| `ReachNews/Features/Ask/AskHeader.swift` | `AskHeader` | 悬浮头部（名字 + 28pt 章鱼） |
| `ReachNews/Features/Ask/AskUserBubble.swift` | `AskUserBubble` | 用户气泡 + pending 脚注 |
| `ReachNews/Features/Ask/AskAssistantTurn.swift` | `AskAssistantDocument` | 通栏 Markdown 文档容器 |
| `ReachNews/Features/Ask/AskContextRef.swift` | `AskContextRef`、`AskContextChip` | 单一智能体预留 |
| `ReachNews/Features/Ask/AskConfig.swift` | `AskConfig` | 开关：`showsHeaderStatus`（默认 false）、`suggestionTapSends`（默认 false）等 |
| `docs/adr/0005-ask-follows-app-theme.md` | ADR | 说明 Ask 跟随 App 主题，部分取代 ADR 0001 |

**主要改动的现有文件：**

| 文件 | 改什么 |
|---|---|
| `AskView.swift` | 重写为「canvas + 时间线 + 悬浮头 + 悬浮输入栏」的骨架；删除 `contextHeader`；把 `executionContent` 逻辑迁到 `AskTimelineBuilder` |
| `AskInlineContent.swift` | `AskInlineProposal` / `AskReplyProgress` 的职责分别迁到 `AskQuestionCard` / `AskLiveStatusLine`；文件预览 (`AskFilePreview`) 可保留，仅换主题色 |
| `AskChatPresentation.swift` | 保留 `AskActivityPresentation`（工具名映射）。`AskBubbleSplitter` 在助手不再分泡后删除或仅留测试期的弃用包装，**同步改** `AskChatPresentationTests` |
| `AskComposerTextView.swift` | 颜色走 `Palette.ink` 对应 `UIColor`；字号 / inset 按 §7.6.1 调整 |
| `AskAgentAvatar.swift` | 增加 `size` 参数（默认 28；空状态 80；现有 32 的调用点改为显式传入或保留默认） |
| `MarkdownBodyView.swift` | 增加 `Density.article \| .chat`（默认 `.article`，现有调用不变） |
| `Tokens.swift` / `Theme.swift` | 停用并最终删除 `ask*` token；必要时补 `onAccent`（或放 `AppearanceStore`） |
| `AskConversation.swift` / `AskApprovalV2.swift` / `AskConversationStore.swift` / `AskAPIClient.swift` / `AskPendingJournal.swift` | 仅 §8.3 的加法 |
| `BriefDetailView.swift` | 通常不改入口；若芯片需要把 `Brief` 传入 `AskContextRef`，只加传参，不改详情页视觉 |
| `AppEnvironment.swift` | Phase 1 不改 `askStores[briefID]` |
| `AskUITestFixture.swift` | 增补 `queued` / `stopping` /（DEBUG）提问卡 fixture；附件 capability 默认关 |
| `zh-Hans` / `en` 的 `Localizable.strings` | 附录 A 的新 key，两份都要有 |
| `ReachNewsUITests/ReachNewsUITests.swift` | 按附录 B 更新断言 |
| `AppearanceTokensTests.swift`、`MarkdownBodyTests.swift`、`AskOctopusAvatarTests.swift`、`VisualSnapshotTests.swift`、`LocalizationCoverageTests.swift` | 见 10.3 |

**不要动：** `ReachNews/Resources/Animations/reach-octopus.json`、`AskWorkPanel.swift`（保持空文件即可）、非 Ask 页面（除主题 token 删除时的引用检查）。

### 10.2 建议实施顺序（里程碑）

**M0 — 准备工作（不改行为）**

1. 通读本文 §0、§2、§4.7、§8、§12；把 Q1、Q2、Q3、Q4、Q10 等开放问题列给用户。Q1 未确认前，仍按「需求 1 = 最新意志」实现助手通栏，但提交说明里写明冲突。
2. 跑一遍现有测试，记录基线（仓库曾记录候选 `732384c`：单元 358 / UI 29，均 0 失败；以你检出的 `d4c6ced` 实际结果为准）。
3. 新增 ADR 草稿 `docs/adr/0005-ask-follows-app-theme.md`（可先放在同一 PR）。

**M1 — 主题与无跳变（P0，需求 7）**

4. Ask 页背景改为 `Theme.canvas(for:mode:)`，与 `BriefDetailView` 同一调用。
5. 用户气泡 / 发送键 / 主按钮改用 `accent` + `canvas`/`onAccent`；写 `AskThemeContrastTests` 遍历 24 种组合（§7.1.3）。
6. 从 Ask 视图中移除 `Palette.ask*` 引用；`AppearanceTokensTests` 同步改（先停用，确认无引用后再删 token）。
7. 快照或手工验收四种「风格 × 亮暗」push 无跳变。

**M2 — 时间线纯函数 + 骨架（P0）**

8. 实现 `AskTimelineBuilder` + `AskTimelineTests`（§7.5.5、§8.1 的每一种状态各一例，断言 id 序列）。
9. 重写 `AskView` 骨架：去掉 `contextHeader`；列表用 `safeAreaBar`（或降级 `safeAreaInset`）给底部输入栏让位；顶部 `scrollEdgeEffectStyle(.soft)`。先让「旧气泡 UI」跑在新时间线上，确认测试不崩，再换皮肤。

**M3 — 头部、消息版式、操作行（P0，需求 1、4）**

10. `AskHeader` + `AskAgentAvatar(size:)`；名字 key `ask.agent.name`（Q2 未定前用建议值「可及」/「Reach」）；保留 `ask-agent-avatar` id，新增 `ask-header` / `ask-agent-name`。
11. `MarkdownBodyView` 的 `.chat` 密度；`AskAssistantDocument` 通栏渲染整条 `message.text`；删除对 `AskBubbleSplitter` 的生产调用。
12. `AskUserBubble`（右对齐、accent 底、pending 脚注）。
13. `AskReplyActions`（复制必做，分享可选；其它按钮隐藏）。
14. 文件条目改为文档流内的卡片 / 行（不再套 `askBubble`），`AskFilePreview` 换主题色，id 保持 `ask-file-<id>`。

**M4 — 实时状态行（P0，需求 5）**

15. `AskLiveStatus.resolve(...)` 单测锁住 §7.4.3 优先级表。
16. `AskLiveStatusLine`：无底色、无三点；id 保留 `ask-inline-tool-status`；废弃 `ask-reply-dots`。
17. `patch` 对 `activity.*` 做局部合并（事件暂时可能不会来，但路径要可测：用 fixture 塞事件）。
18. **不要**默认加 3–5 秒轮询（Q7）。

**M5 — 提问卡（P0，需求 6）**

19. `AskQuestionModel.make(...)` 单测：逐条复刻 `AskInlineProposal` 的 `statusKey` / `losesAccess` / `actionable` / `canDecide`，**不得放宽**。
20. `AskQuestionCard` + `AskOptionButtonStyle`（真按钮，高 ≥ 48）；保留原生 alert 二次确认（Q6 默认不改）。
21. 脚部「停止」迁到卡片，id `ask-execution-cancel-<id>` 保持。
22. DEBUG Preview / fixture 展示选项问题与自由文本，生产路径不走。

**M6 — 悬浮输入栏与同槽发送 / 停止（P0，需求 2）**

23. `AskComposerBar`：胶囊、描边 + 投影（或 `glassEffect`，编译确认）、`AskComposerTextView` 换色。
24. 发送 / 停止同槽，严格按 §7.6.3 状态表（含「运行中开始输入 → 槽位变发送」）；id `ask-composer-send` / `ask-stop` 互斥出现。
25. 触感与符号切换；无麦克风。
26. 加号按钮此时**先不要露出**（等 M8 的 capability）。

**M7 — 空状态、滚动、动效（P1，需求 8）**

27. `AskEmptyState`（80pt 章鱼用 `ask-empty-mascot`，**禁止**复用 `ask-agent-avatar`）；三条静态建议；`hasCompletedInitialRefresh` 防闪。
28. 滚动行为表（§7.10）：自己发送必滚到底；「回到底部」圆钮；阈值写成纯函数单测。
29. 按 §7.11 补进入动画与 Reduce Motion 分支。

**M8 — 上传（P1，需求 3，受 🧩 开关约束）**

30. `AskAttachmentProcessor` + 图片 / 文件 fixture 单测（长边、体积、无 GPS、方向、security-scoped 拷贝）。
31. `AskAttachmentStrip` + 加号 `Menu`；id `ask-composer-add`。
32. capability 为假时 UI 测试继续断言加号不存在；为真（DEBUG fixture）时才出现。
33. store / journal / enqueue 的附件字段按 §8.3 加法接入，**默认关**。

**M9 — 单一智能体预留（P1）**

34. `AskContextRef` + 输入栏 chip（Phase 1 本地展示，默认不随请求发出）。
35. 不要改 `askStores` 的分 key 方式。

**M10 — 收尾**

36. 本地化：附录 A 全部 key，zh-Hans + en；跑 `LocalizationCoverageTests`。
37. 按附录 B 更新 UI 测试与 fixture（附录 C）。
38. SwiftUI Preview：空 / 运行中 / 工具中 / 审批卡 / 已决定 / 失败 / 空状态 / 暗色 / editorial 与 plain，至少覆盖 §4.8 的 A–L 各一帧。
39. 无障碍走查（§7.12）+ 边界清单（§7.13）自检。
40. 删除死代码（`AskBubbleSplitter` 生产路径、无引用的 `ask*` token）。全量测试再交。

### 10.3 测试与 Preview 清单

**单元（新建或大改）：**

- `AskTimelineTests`：§8.1 各状态的 id 序列。
- `AskLiveStatusTests`：§7.4.3 每一行 + 优先级冲突 + 700ms 最短停留（可用一个纯时钟注入）。
- `AskQuestionModelTests`：映射与「可决定」条件不放宽。
- `AskThemeContrastTests`：24 种 tint × 模式 × 风格，用户气泡文字 ≥ 4.5:1。
- `AskAttachmentProcessorTests`：缩放、体积、EXIF/GPS、类型拒绝、数量上限。
- `AskChatPresentationTests`：删除或改写 `AskBubbleSplitter` 用例；保留 `AskActivityPresentation.key` 用例。
- 现有 store / API / 恢复 / 决策安全 / 文件取消 / V2 wire 测试：**应当继续全绿**；若你的加法导致失败，修的是加法，而不是放宽旧断言。

**需要同步修改的现有测试：**

- `AppearanceTokensTests`（ask token 对比度、`testAskBubblesInvertInDarkMode`）。
- `MarkdownBodyTests`（默认 `.article` 行为不变；另加 `.chat` 密度用例）。
- `AskOctopusAvatarTests`（JSON 与 keypath 不变；若加 `size` 参数，补充「空状态头像可用更大尺寸，但不改 id」）。
- `VisualSnapshotTests`（Ask 页背景与详情页一致；新布局的快照更新需人工看过再接受）。
- `LocalizationCoverageTests`（新 key 必须双语）。
- `ReachNewsUITests`：见附录 B。特别注意：`ask-composer-add` 在 capability 关闭时仍应断言**不存在**；`ask-agent-avatar` 的 label/宽度断言；`ask-reply-dots` / `ask-bubble-assistant` / `ask-assistant-part-*` 必须改掉。

**Preview（建议集中在 `AskView+Previews.swift` 或各组件文件底部，DEBUG only）：**

`empty`、`emptyDark`、`editorial`、`plain`、`running`、`tool`、`queued`、`stopping`、`waitingApproval`、`approvalRecorded`、`approvalExpired`、`failed`、`pendingUnknown`、`longMarkdown`、`attachmentsReady`（capability 开）、`dynamicTypeXXXL`、`reduceMotion`。Preview 使用现有 `AskUITestFixture` 或精简的 in-memory store，**不要打真网络**。

---

## 11. 验收标准清单

实现者在提审前逐项打勾。未勾且无说明的项视为未完成。🔶 项在用户确认前，按本文建议值做，并在 PR 里列出待确认数字 / 文案。

### 功能与布局

- [ ] **A-MSG-1** 助手消息通栏、文档式、无气泡；同一条 `message.text` 不再被切成多个气泡。
- [ ] **A-MSG-2** 仅用户消息（含 `approval_decision`）为右对齐气泡。
- [ ] **A-MSG-3** 每个助手回合下方有操作行；复制写入剪贴板的是原始 Markdown；无实现的按钮（重新生成 / 反馈 / 朗读）不出现。
- [ ] **A-HDR-1** `contextHeader`（日报标题 + 连接器）已移除；顶部为悬浮头：章鱼 Lottie + 机器人名字；导航栏无名为 “Ask” 的标题。
- [ ] **A-HDR-2** Lottie 仍是 `reach-octopus.json`，换色与 Reduce Motion / 后台暂停逻辑保持；JSON 文件未被修改（`AskOctopusAvatarTests` 通过）。
- [ ] **A-STS-1** 任何状态下都不再出现三点（无 `ask-reply-dots`）；运行中显示实时状态行，文案随 `AskLiveStatus` 变化；未知工具不泄露原始名称。
- [ ] **A-STS-2** 状态行在该轮末尾（用户消息之下、新助手消息之下）；`ask-inline-tool-status` 仍可用于测试。
- [ ] **A-CMP-1** 输入栏为悬浮胶囊（描边或玻璃 + 投影，对比度可辨）；无麦克风。
- [ ] **A-CMP-2** 发送与停止同一槽位按 §7.6.3 互斥替换；`ask-composer-send` 与 `ask-stop` 不同时存在。
- [ ] **A-QST-1** 审批为带真实按钮（高度 ≥ 44/48）的卡片；同意 / 拒绝条件与原来一致，不放宽；默认仍有原生 alert 二次确认。
- [ ] **A-QST-2** 选项问题 / 自由文本仅 DEBUG fixture / Preview 可见，生产路径不出现。
- [ ] **A-EMP-1** 空状态含大号章鱼（id `ask-empty-mascot`）、标题、副标题、三条静态建议；首次加载不闪空状态；`initialQuestion` 进入时直接出现用户气泡。
- [ ] **A-ATT-1** 加号仅在 `capabilities.attachments` 为真时出现；关闭时 UI 测试断言 `ask-composer-add` 不存在。
- [ ] **A-CTX-1** 单一智能体：输入栏可展示日报 chip（Phase 1）；不把引用伪装成已由服务端记录；不改 `askStores` 分区键。

### 主题、无障碍、运动

- [ ] **A-THEME-1** 从 `BriefDetailView` 推入 Ask，编辑 / 简洁 × 亮 / 暗 四种组合下背景无跳变（与详情页同一 `Theme.canvas`）。
- [ ] **A-THEME-2** 用户气泡 24 种组合文字对比度 ≥ 4.5:1（`AskThemeContrastTests`）。
- [ ] **A-THEME-3** `Features/Ask/` 内无硬编码十六进制 / `Color(red:)` / `UIColor(red:`。
- [ ] **A-A11Y-1** 可点区域 ≥ 44×44；图标按钮有本地化 label；Dynamic Type 到 `accessibility3` 时卡片按钮可纵向堆叠、头部封顶、胶囊不撑破屏。
- [ ] **A-A11Y-2** Reduce Motion：无流光、无弹性位移；Lottie 停在第 0 帧；状态文字仍可切换。
- [ ] **A-I18N-1** 新 key 在 zh-Hans 与 en 均有；`LocalizationCoverageTests` 通过。

### 安全、兼容、测试

- [ ] **A-SAFE-1** 发送 / 重试仍用稳定 `requestId`；取消、决定、回执核对路径行为不变；`revoke()` 仍清空私有实体，并清附件临时文件。
- [ ] **A-SAFE-2** 不展示工具原始标题 / 参数 / 路径；不伪造 token 流或引用卡。
- [ ] **A-TEST-1** 既有 store / V2 / 恢复 / 决策安全测试全绿；单元 + UI 测试数量不低于基线失败数为 0。
- [ ] **A-TEST-2** 附录 B 中将失效的 id 已全部迁移；`ask-agent-avatar` 不被空状态大头像占用。
- [ ] **A-API-1** iOS 26 的 `glassEffect` / `safeAreaBar` / `scrollEdgeEffectStyle` 若编译失败，已用 §7.2 的等价降级，且几何与对比度仍满足规格。

### 明确不在本次验收范围

麦克风 / 语音、重新生成 / 反馈、始终允许、工作面板、改 Lottie JSON、后端实现、单一会话的 store 合并、生产路径的选项 / 自由文本提问。

---

## 12. 需要用户确认的开放问题

实现可以按括号内的**默认**先做，但带 🔶 / ⚠️ 的项请用户尽快拍板。Q1、Q2、Q10 建议在大量视觉开发前确认。

| # | 问题 | 默认（规格已采用） | 备选 |
|---|---|---|---|
| **Q1** ⚠️ | 需求 1（助手通栏无气泡）与历史决定 R1–R6（双方气泡、自然分泡）冲突，是否确认以需求 1 为准？「不要独立工作面板」「不要顶部处理状态」是否仍成立？ | 以需求 1 为准；工作面板不恢复；状态行放在回复位，不放头部 | 若仍要助手气泡，则 §7.5 作废，需重新规格 |
| **Q2** 🔶 | 头部机器人显示名？ | zh-Hans「可及」，en「Reach」（key `ask.agent.name`） | 用户指定其它名字；**不能是 “Ask”** |
| **Q3** | 去掉头部连接器后，来源入口如何处理？ | Ask 页不再提供；用户从日报详情页看来源 | 放在日报引用 chip 的点击 / 长按里 |
| **Q4** | 运行中用户开始输入时，发送 / 停止同槽如何处理？ | 槽位变为发送（可排队追加）；停止仍可通过清空输入或（queued / 审批时）行内按钮到达 | 始终把停止做成第二键（违背「同槽」）；或运行中禁止输入 |
| **Q5** 🔶 | 加号菜单是否包含「拍照」？ | v1 不做（避免相机权限） | 增加，并补 `NSCameraUsageDescription` |
| **Q6** | 审批卡是否还要原生 alert 二次确认？ | **保留**（K10） | 仅对 `*.delete` / `*.unsubscribe` 保留，其它一键提交 |
| **Q7** | `running` 期间是否每 3–5 秒轻量轮询 activities，以弥补缺少 activity 事件？ | **否**（等 B1 事件契约） | 是，仅前台 + 有抖动 |
| **Q8** 🔶 | 空状态建议点击后是填入输入框，还是直接发送？ | 填入并聚焦（`suggestionTapSends = false`） | 直接发送 |
| **Q9** 🔶 | 操作行「复制」复制原始 Markdown，还是渲染后的纯文本？ | 原始 Markdown | 另加「复制纯文本」菜单项 |
| **Q10** 🔶 | 附件限制（长边 2048、图 5MB、文件 10MB、图 ≤4、文件 ≤3、合计 ≤5、总负载 20MB、文件白名单 txt/md/csv/json，pdf 视后端）是否同意？ | 按此做客户端兜底，**以后端 capability 为准** | 用户 / 后端给出另一组数字 |
| **Q11** 🔶 | editorial 暖纸底上，输入胶囊用玻璃还是实底？ | 先共用玻璃（或 SDK 降级的实底 + 描边）；若走查偏冷，仅 editorial 改实底 | 两种风格都用实底 |
| **Q12** 🔶 | 空状态三条建议的最终文案？副标题文案？占位符是否沿用现有 key？ | 见 §7.9.2 草案；占位符 Phase 1 沿用现有 composer 占位符 | 用户给文案 |
| **Q13** | 用户气泡是否跟随主题色（默认 tint=ink 时仍接近现在的近黑 / 米色）？ | 是（§7.1.3） | 用户气泡永远近黑 / 米色，只让按钮跟 tint |
| **Q14** | Phase 1 输入栏日报 chip 默认带上，是否允许用户移除？移除后是否需要提示「本条将不关联该日报」？ | 允许移除；不承诺服务端引用（因为尚未发送该字段） | 不可移除；或移除时弹确认 |
| **Q15** | 是否要在头部加状态副标题（Muse 式，默认关的 `showsHeaderStatus`）？ | 关闭 | 打开 |

---

## 附录 A. 新增 / 调整的本地化 key

实现时以代码里实际采用的 key 为准，但**必须双语都写**。下列为建议清单；能复用现有 key 的不要新建（例如 `ask.chat.working`、`ask.private.stopping`、`ask.v2.allow`、`ask.private.reject`、`ask.private.empty`）。

| Key | zh-Hans 建议稿 🔶 | en 建议稿 🔶 | 备注 |
|---|---|---|---|
| `ask.agent.name` | 可及 | Reach | Q2 |
| `ask.question.header` | 需要你确认 | Needs your confirmation | 审批卡头部 |
| `ask.question.header.choice` | 想确认一下 | A quick question | 仅 fixture |
| `ask.question.freeText.placeholder` | 或者直接告诉我… | Or type your answer… | 仅 fixture |
| `ask.question.remainingMinutes` | 剩余 %d 分钟 | %d min left | 到期 ≤5 分钟 |
| `ask.empty.subtitle` | 可以问我这期的重点、背景或值得跟进的线索 | Ask about the key points, background, or threads worth following | |
| `ask.empty.suggestion.1` | 这篇日报最重要的 3 件事是什么？ | What are the 3 most important takeaways? | |
| `ask.empty.suggestion.2` | 帮我梳理一下事件的背景和来龙去脉 | Help me unpack the background of this story | |
| `ask.empty.suggestion.3` | 有哪些值得后续跟踪的线索？ | What is worth following up on? | |
| `ask.action.copy` | 复制回复 | Copy reply | 若已有等价 key 则复用 |
| `ask.action.copied` | 已复制 | Copied | VoiceOver 播报 |
| `ask.action.share` | 分享 | Share | 可选 |
| `ask.composer.send` | 发送 | Send | 槽位 a11y；复用已有则不建 |
| `ask.composer.stop` | 停止当前回复 | Stop the current reply | |
| `ask.attachment.photos` | 照片 | Photos | |
| `ask.attachment.files` | 文件 | Files | |
| `ask.attachment.remove` | 移除附件 | Remove attachment | |
| `ask.attachment.tooLarge` | 文件过大 | This file is too large | |
| `ask.attachment.unsupportedType` | 不支持的文件类型 | This file type isn’t supported | |
| `ask.attachment.limitReached` | 已达到附件数量上限 | Attachment limit reached | |
| `ask.attachment.decodeFailed` | 无法读取这张图片 | Couldn’t read this image | |
| `ask.scroll.toBottom` | 回到底部 | Scroll to bottom | 圆钮 a11y |
| `ask.context.remove` | 移除引用 | Remove reference | chip |

现有必须继续使用的 key（不要改文案除非用户要求）：`ask.v2.allow`、`ask.private.reject`、`ask.private.approve`、`ask.private.approveConfirm`、`ask.private.rejectConfirm`、`ask.private.accessWarning`、`ask.v2.decisionRecorded`、`ask.v2.skipped`、`ask.v2.unavailable`、`ask.v2.legacyUnavailable`、`ask.private.businessCompleted`、`ask.private.status.*`、`ask.private.stopping`、`ask.private.queued`、`ask.chat.working`、`ask.chat.readingBrief`、`ask.chat.readingSource`、`ask.chat.preparingProposal`、`ask.private.searchUnavailable`、`ask.private.empty`、`ask.private.inaccessible` 以及composer / 详情页底栏现有占位符。

---

## 附录 B. Accessibility id 迁移表

| 现有 id（✅） | 处理后 | 相关测试（摘） |
|---|---|---|
| `ask-view` | 保持 | 多处 |
| `ask-composer-field` | 保持 | 多处 |
| `ask-composer-send` | 保持；与 `ask-stop` 互斥 | 多处 |
| `ask-stop` | 保持；仅槽位为停止时存在 | 停止相关 |
| `ask-composer-add` | capability 关：**继续不存在**；开：出现 | `testPrivateAskInlineApprovalFilesAndMultipleBubbles` 等须按开关分支 |
| `ask-bubble-assistant` | **删除**；助手改为 `ask-assistant-<messageId>` | `testPrivateAskDarkAccessibilityLongMessageLayout` 等 |
| `ask-bubble-user` | 改为 `ask-bubble-user` **保持也可**（用户仍是气泡）；若改名须同步测试 | 多处，含位置断言 |
| `ask-assistant-part-*-*` | **删除**（不再分泡） | `testPrivateAskInlineApprovalFilesAndMultipleBubbles` |
| `ask-reply-dots` | **删除**；用 `ask-live-status` + `ask-inline-tool-status` | `testAskReplyDotsUnderLatestUserMessageWithoutTopStatus` 需改名并断言「无三点、有状态文案」 |
| `ask-inline-tool-status` | **保持**（文字仍用此 id） | `testAskSemanticToolStatusOccupiesReplySlot` |
| `ask-agent-avatar` | **保持**于头部 28–32pt 图标；空状态大图用 `ask-empty-mascot` | `testQuestionUsesKeyboardSendOnly`：宽度仍 ≤ 40；label 断言改查 `ask-agent-name`（头部整体 combine 后图标可 hidden） |
| `ask-inline-proposal-<id>` | 保持（卡容器） | 审批测试 |
| `ask-proposal-approve-<id>` / `ask-proposal-reject-<id>` | 保持 | 同上 |
| `ask-execution-cancel-<id>` | 保持（改挂卡片脚部 / queued 状态行） | 同上 |
| `ask-file-<id>` / `ask-file-preview` | 保持 | 文件测试 |
| `ask-brief-sources` | 随 `contextHeader` 删除；若 Q3 选择保留入口，新 id 另行约定 | 来源相关断言需改或删除 |
| （新）`ask-header`、`ask-agent-name` | 头部 | |
| （新）`ask-reply-actions-<id>`、`ask-action-copy-<id>` | 操作行 | |
| （新）`ask-question-<id>`、`ask-question-option-<id>-<optionId>` | 卡片（审批仍同时保留旧 id） | |
| （新）`ask-attachment-strip`、`ask-attachment-<n>`、`ask-attachment-remove-<n>` | 附件 | |
| （新）`ask-scroll-bottom` | 回到底部圆钮（若旧胶囊有 id，迁移时同步） | |
| （新）`ask-context-chip`、`ask-context-chip-remove` | 引用 chip | |
| （新）`ask-empty-mascot` | 空状态章鱼 | **禁止**与 `ask-agent-avatar` 共用 |

导航栏断言「不存在 `staticTexts["Ask"]`」必须继续成立。

---

## 附录 C. Fixture 与预览数据

沿用 `AskUITestFixture` / `UI_TEST_ASK_PHASE`（✅ `chat` / `waiting` / `tool`）：

| Phase | 期望 UI |
|---|---|
| （默认 / 空） | 空状态（首次 refresh 完成后） |
| `waiting` | 用户气泡 + 状态行文案 `ask.chat.working`，无三点 |
| `tool` | 状态行「正在读取本篇日报」（`ask.chat.readingBrief`），id `ask-inline-tool-status` |
| `chat` | 审批卡 `ui-proposal`，summary「创建一个停用的测试频道，可以吗？」，effects「仅自己可见，当前保持停用」，真按钮同意 / 拒绝 |
| （建议新增）`queued` | 状态行排队文案 + `ask-execution-cancel-<id>` |
| （建议新增）`stopping` | 状态行 `ask.private.stopping` |
| （建议新增，DEBUG only）`question-choice` / `question-text` | 选项卡 / 自由文本卡 Preview，不进默认 UI 测试生产路径 |

附件：默认 fixture **关闭** `capabilities.attachments`；另做一条 DEBUG 启动参数打开它，供加号与附件条测试。

---

## 附录 D. 参考来源（供查阅，不是对比结论）

- 仓库基线：`tangsong404/reach-news`，`feat/brief-heading-track` @ `d4c6ced`。
- 仓库文档：`docs/adr/0001-two-visual-languages.md`、`docs/ask-client-plan.md`、`docs/ask-approval-v2-client-plan.md`、`docs/ask-approval-backend-handoff.md`、`docs/ask-client-verification.md`、`docs/hig-audit.md`。
- Grok Bot 公开文档：`docs.x.ai/grok-bot/` 下 overview、chat-and-collaboration、how-grok-bot-works、approvals-security-and-privacy。
- Muse：Meta 帮助中心与 Newsroom 介绍、官方 App 导览。
- ChatGPT / Claude 帮助中心中与上传限制、输入栏加号相关的公开说明。
- Apple：iOS 26 `glassEffect`、`GlassEffectContainer`、`safeAreaBar`、`scrollEdgeEffectStyle`（签名以 Xcode 26 SDK 为准，❓）。

视觉像素以用户截图 / 真机和 §7 为准；上列文档不足以确定的细节均已在正文标 ❓。

---

*本文档只描述「要求、现状、与 UI 参考的差异、以及应如何修改」。它不授权修改仓库代码，也不授权 commit / push / PR。*
