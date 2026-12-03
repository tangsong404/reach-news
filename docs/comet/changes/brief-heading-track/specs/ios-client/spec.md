# iOS 客户端完整规格

本 capability 描述重构后 iOS 客户端在归档时应具备的完整行为。数据来自 `reachapi.niuma.art` 的 `/api/v1`，界面依据 `design/mockups/v2.html`，行为约束来自 `docs/client-contract.md`、`docs/adr/` 与 `GLOSSARY.md`。

## 领域模型

客户端在与服务端边界处一次性完成归一化，内部只使用本节的类型与命名。术语严格遵循 `GLOSSARY.md`：`items` 在日报 payload 里是**条目**（`Entry`），`itemId` 指向的是**素材**（`Material`），两者不可混称。

- `Channel`：`id`、`name`、`prompt`、`tone`、`schedule: Schedule`、`enabled: Bool`、`connectorIDs: [String]`、`lastBriefAt: Date?`、`kind: ChannelKind`、`published: Bool`、`owner: ChannelOwner`、`subscribed: Bool`、`subscriptionColor: String?`、`subscriptionID: String?`、`createdAt`、`updatedAt`。
- `ChannelKind`：`.channel` / `.follow`。`follow` 显示「跟踪」徽标。服务端已无 `preset`；解析到 `preset` 或任何未知值时一律降级为 `.channel`。`kind` 只区分「用户频道」与「跟踪」，与订阅无关，可写性判定不得使用它。
- `ChannelOwner`：`.creator` / `.subscriber`，表示当前用户相对该频道的身份。
- `Channel` 的派生判定（唯一正确写法）：`canEdit = owner == .creator`、`canSubscribe = published && owner != .creator && !subscribed`、`canUnsubscribe = subscribed`。
- `subscriptionColor` 可为 `null`（未订阅）或空字符串（订阅时未给颜色）；两者在客户端都按「未设置」处理，不显示空色点。
- 订阅是「用户 × 频道」上的一条关系，不是频道对象，也不是一种 `kind`；订阅频道的 `id` 就是原频道的 `id`，列表中不出现副本条目。
- `Schedule`：周一到周日各可配零到多个 `HH:MM`；未配置的星期视为无触发。所有时刻按 `Asia/Shanghai` 解释。
- `Brief`：`id`、`channelID`、`title`、`summary: String?`、`body: BriefBody?`、`sections: [BriefSection]`、`memorySummary`、`createdAt: Date`。
- `BriefBody`：`paragraphs: [BriefParagraph]`。`body` 为精写成稿，可为 `nil`。
- `BriefParagraph`：`segments: [BriefSegment]`。
- `BriefSegment`：`.text(String)` 或 `.link(text: String, url: URL, itemID: String?)`。`itemID` 只用于定位原文，不参与业务判断。
- `summary` 是这一期给读者的描述，可为 `nil`；`memorySummary` 是运行记忆，**不在任何界面展示**，两者不可混用。
- 频道展示名一律用 `name`：服务端已移除 `title` / `description` / `displayTitle`，客户端不得读取或回退到这三个字段。
- `BriefSection`：`title`、`entries: [Entry]`。
- `Entry`：`title`、`summary`、`materialIDs: [String]`。
- `Material`：`id`、`title`、`url: URL`、`publishedAt: Date?`、`metadata`、`content`。`content` 只解析不展示。
- `Run`：`id`、`state: RunState`、`trigger`、`startedAt: Date?`、`finishedAt: Date?`、`missedReason: MissedReason?`、`createdAt`。
- `AskTurn`：`id`、`role: .user/.assistant`、`message`、`createdAt`。
- `CursorPayload`：`briefs: [CursorBrief]`、`channels: [CursorChannel]`；`CursorChannel.enabled` 为 `Bool`。

## 字段归一化

DTO 层一次完成，UI 与 Store 只见归一化后的类型：

- `/cursor` 与 `/ask` 历史的 `snake_case` 字段名转为 camelCase。
- `/cursor` 的 `enabled: 1 | 0` 转为 `Bool`。
- 所有时间戳按 UTC ISO 8601 带毫秒解析为 `Date`；展示时转 `Asia/Shanghai`。不存储格式化字符串。
- `missedReason` 归一化为 `.noMaterial` / `.queueTimeout` / `.resumeWriting` / `.unknown(String)`；未知值保留原始字符串，不丢弃。
- `error.code` 归一化为 `.unauthorized` / `.tooManyAttempts` / `.invalidConnector` / `.notFound` / `.invalidInput` / `.busy` / `.badRequest` / `.internalError` / `.presetsRemoved` / `.notPublished` / `.ownChannel` / `.subscriberReadOnly` / `.unknown(String)`。
- `not_found` 的两义不参与判断：资源是否存在由发起请求的路径和调用点决定，不由 `code` 推断。`presets_removed` 与普通 `not_found` 必须区分：前者是「旧接口已停用」，后者是资源缺失。
- `body`：`null`、字段缺失、`paragraphs` 为空数组三种情况一律归一化为 `nil`，走同一降级路径。
- `body.paragraphs[].segments[]`：`type` 为 `text` 取 `text`；为 `link` 且 `url` 可解析为合法 URL 时建链接片段，否则降级为纯文字；其他未知 `type` 按 `text` 处理，不丢内容。
- `summary`：`null`、字段缺失、空字符串三种情况一律归一化为 `nil`。

## 应用外壳与导航

- 三个标签：**日报**、**频道**、**我的**。每个标签各自的 `NavigationStack`。
- 标签栏与导航栏使用 iOS 26 系统能力（`TabView` / `NavigationStack` 的默认材质）呈现半透明玻璃效果，内容从其下方滚过；不手写毛玻璃材质。
- 导航栏品牌区：品牌图形 + 「Reach News」字标，居中；图形使用 `logo-mark-ink`（纸底）与 `logo-mark-paper`（深底）对应资源。
- 外观有亮色 / 暗色 / 跟随系统三种模式，由 `.preferredColorScheme` 在根视图统一施加；两套配色都来自同一组成对 token（见「设计 token」）。

## 日报流

日报页本身就是完整历史，没有独立的「全部」页。

- 元信息行：当天日期与星期、频道总数、已加载期数、右侧「最新优先」。
- 搜索框常驻顶部，按日报标题过滤已加载内容；输入即筛，无内容时显示空结果说明。
- 筛选按钮显示当前已应用维度数量；有筛选时按钮为深色激活态。
- 列表按 `createdAt` 倒序、按日期分组：今天、昨天使用相对词，更早使用「M月d日」。分组标题为小号大写风格标签加一条分隔线。
- 每行为紧凑行：标题（两行以内）、`summary`（非空时，一到两行截断）、频道标识点 + 频道名、时区时刻。不再显示分组数与素材数。
- `summary` 为 `nil` 或空字符串时不留空洞，行内直接进入元信息。
- 频道标识色由 `channelId` 稳定映射到 steel / moss / clay / plum 四色之一，保证同名频道跨屏一致。
- 滚动到底部自动加载下一页；加载中显示底部加载指示；到达边界显示无更多内容。
- 下拉刷新从接口重取最新一页并按 ID 合并。
- 新内容标注：进入页面与下拉刷新时按 `lastSeenAt` 拉 `/cursor?since=`；响应中出现的日报 ID 标记为「新」，并在行上给出标记。

## 筛选面板

从底部升起，覆盖在日报流之上。

- 时间：单选「全部时间 / 本周 / 本月 / 近三个月 / 自定义范围」；选择自定义范围时展示开始与结束日期字段。
- 频道：多选，列出全部已加载频道，每项带标识点。
- 页脚：「重置」与「显示 N 期」。`N` 为当前条件下已加载且符合筛选的期数，随选择实时更新。
- 应用筛选后，若所选范围的起点早于已加载边界，客户端继续请求后续页直到覆盖范围起点或到达数据边界，再呈现结果；不得只对已加载的 N 期做局部筛选。
- 已应用筛选以摘要行呈现，可逐个移除。

## 日报详情

- 头部：标题与 `M月d日 HH:mm`；**不显示分组数与素材数**（它们来自 `sections`，在读者端已不可见）。`summary` 非空时展示在标题下方、正文之前，为空时整块不渲染。
- **正文优先**：`body` 非空时渲染段落与行内链接。段落之间按正文间距排版，行高与行宽按长文阅读设置；不渲染成列表，不使用等宽字体。
- 正文 `segments[].text` 是 Markdown，按 CommonMark 渲染：小标题、列表、粗体、行内代码、引用块、代码块与链接都要正确呈现，界面上不出现字面的 `##`、`-`、`**`、``` 等标记。
- 用成熟 CommonMark 实现解析，不自研正则、不只处理部分语法；渲染范围严格限定 `body`。当前用 Foundation 自带的 `AttributedString(markdown:options:)`（`interpretedSyntax: .full`），不引入第三方依赖；块级样式（标题字号、列表标记、代码块底纹、引用竖线）由视图按 `presentationIntent` 施加。
- 渲染器覆盖：块级（标题 h1–h6、段落、无序/有序列表、引用块、围栏与缩进代码块、分隔线）与行内（粗体、斜体、行内代码、链接、删除线）。
- 代码块等宽显示并保留换行与缩进；不使用语法高亮。
- `title`、`summary`、`sections[].items[].title` 与 `.summary` 一律纯文本：即使含 Markdown 标记也原样显示，不解析。
- `link` 片段渲染为可点文本，点击用系统浏览器打开 `url`；`url` 缺失或非法的片段降级为纯文字，不产生死链。
- 正文里的行内链接必须与正文**视觉可辨**，但**不使用颜色区分**：链接文字保持正文色，加下划线，并在**每条链接文字之后**各跟一个外链图标（SF Symbols `arrow.up.forward.app`）。图标随链接文字同行，字号小于正文，颜色取次要文字色。点击仍用系统浏览器打开其 `url`。该样式由属性构建逻辑产出，可单测断言。
- 正文小标题（h1–h6 块）保持普通标题样式：**不加下划线、不可点击**；在标题文字**之后紧接着**一个文字为 **follow** 的按钮（不是加号图标，也不贴在小标题整块的右边）。
- 点击「跟踪」按钮**直接进入频道创建页**，不出现弹窗、动作层或任何中间选择步骤。
- 「跟踪」按钮对所有小标题都出现，不依赖素材数据、不查询素材、不做标题↔素材匹配。
- 创建页使用事件模式：名称为该小标题文字，提示词为跟踪该事件的预填模板，两者均可由用户修改后按普通频道提交。
- 事件不是新的后端实体或频道类型：它仍是一个普通频道，只是创建时预填了名称与提示词。
- 不提供「查看原文」入口；相关匹配逻辑与类型不得保留为死代码。
- 从频道页的 `+` 正常新建时，名称与提示词为空，不出现任何预填内容或事件模式痕迹。
- **正文缺失**：`body` 为 `nil` 或字段缺失时，标题与描述照常显示，正文区显示一句「本期无可读正文」的说明；不回退到分组渲染，页面不出现分组列表，也不报错。
- **读者端不渲染 `sections`**：详情页没有分组标题、条目卡与「本期采集」入口。`sections` 仍照常解析并保留在模型中（供后台核对与将来使用），但不进入这个界面。
- 页面结构固定为「标题 → 描述（非空时）→ 正文」，三段之外不追加其他区块。
- `body` 与 `sections` 是两件事：正文可只引用部分素材，`sections` 是本期全量条目。读者可读性由正文承担，不用 `sections` 补正文或反推正文内容。
- 运行状态不在此页以装置形式出现：`published` 只呈现日报本身。

## 追问胶囊

- 位于日报详情右下角，静止态为深色胶囊，含气泡图标与「追问」。
- 向下或向上滚动时收起为圆形图标，停止滚动后恢复为胶囊。
- 点击进入追问页。无障碍标签在两种形态下都读作「追问」。

## 追问

- 近单色工具风：与编辑风不同的背景、气泡与输入区 token 组。
- 导航栏：返回圆钮、两行标识（「本期日报」/「基于归档摘要」）、更多圆钮。
- 历史按游标分页加载，按日期插入日期分隔标签；用户回合右对齐深色气泡，助手回合左对齐浅色气泡。
- 输入栏：圆形加号按钮、圆角输入框、麦克风按钮。
- 发送后等待服务端同步返回并直接呈现回答；不显示「正在思考」、不逐字输出、不使用流式。回答到达前输入框保持可用状态与已发送消息的呈现即可，不额外造等待语汇。
- 请求失败时在会话内以可重试样式呈现失败的那一轮，不丢失已输入内容。
- 稿件中的「引用的素材 · N 条」内嵌卡按稿子留位，卡内标注「功能开发中」，并说明引用与归属数据待服务端支持。卡片不填入素材，也不表示这些素材是回答的依据。
- 「展开素材 X」依赖服务端的引用关系，标注为功能开发中。
- 不提供「看这期分组」快捷动作：读者端不再展示分组，该动作已移除。

## 删除频道

- 频道编辑页底部提供「删除频道」，使用警示色；只有 `owner == "creator"` 的频道入口存在。
- 点击后弹出二次确认，说明日报与素材会保留、但频道不再出现。
- 确认后调用 `DELETE /api/v1/channels/:id`。
- 成功（`200 { id, deleted: true }`）：从本地列表移除该频道并返回频道列表。
- `404`（别人的频道或已删除）：按已删除处理，同样移除本地条目并返回，不显示错误。
- `409`（有运行在跑）：提示该频道正在运行，等待结束后再删；不做任何本地删除。
- 其他错误：呈现归一化原因，保留当前页面。
- 订阅频道不渲染删除入口：服务端对订阅者的 `DELETE` 返回 `404`（按不存在处理，不泄露频道存在），客户端不把用户导向必然失败的路径。

## 时区

服务端新增只读 `GET /api/v1/settings`，返回 `{ timeZone }`；配置缺失或非法时回退 `Asia/Shanghai`。

- 启动取得时区后，客户端所有「时刻」展示与日期分组都按该时区解释，不再硬编码 `Asia/Shanghai`。
- 频道列表副行显示「按 {时区} 触发」，取服务端返回值；服务端配置变化后界面随之变化。
- 采集时间表编辑页的时间解释同样使用该时区。
- 请求失败或字段缺失时回退 `Asia/Shanghai`，不因时区接口失败阻断主流程。
- 不提供时区写入口（服务端也没有写接口）。

## 我的

页面内容自上而下：账号头部，然后是收藏、偏好、连接信息三个入口。

- 账号卡片：左侧圆形头像（尺寸明显大于普通列表行），右侧三行文字，行尾右向箭头；整卡可点，进入个人页。卡片上方与顶部栏之间不留过多空白。
- 第一行为当前登录用户名，第二行为邮箱，第三行为套餐标识。三者均来自服务端真实字段，不再使用本地占位常量。
- 启动与登录后调用 `GET /api/v1/me` 取当前用户：`name`、`email`、`tier`、`avatarUrl`、`channelCount`、`capabilities`。
- 套餐标识按服务端 `tier` 原样呈现，做成**标签样式**（胶囊底 + 小字），按档位取色：`admin` 紫、`ultra` 金、`free` 中性灰。**不存在 `pro` 档**：早期沟通出现过，最终取消，代码与接口里都没有，客户端不得引入。
  - 实测依据：`bot` 账号 `/api/v1/me` 返回 `tier: "admin"`。客户端必须原样显示，不得把未知或管理员档位映射成 `ultra`。
- `email` 可能为 `null`（实测 `bot` 账号即返回 `null`）。此时第二行显示缺省占位而不是空白行，也不得显示成 `null` 字样。
- 能力一律读 `capabilities`，不硬编码档位与数值的对应关系：`ask` 决定是否显示追问入口，`channelLimit` 决定自建频道上限（`null` 表示不限），`briefImages` 决定是否预留配图位置。档位变化无需重新登录，下次取 `/api/v1/me` 即新值。实测 `admin` 档 `channelLimit` 为 `null`，此时不显示任何上限提示。
- 头像使用 `avatarUrl`：非空时以 `https://reachapi.niuma.art` 拼接加载（该端点公开、无需 Bearer）；为 `null` 或加载失败时显示缺省头像，不出现空白圆或破图。
  - 实测依据：`GET /api/v1/users/:id/avatar` 在未设置头像时返回 `404 { code: "avatar_not_found" }`，客户端必须按「没有头像」处理，不能当成错误或崩溃。
- 头像上传走 `POST /api/v1/me/avatar`（multipart，字段名 `avatar`，仅本人），成功后用返回的 `avatarUrl` 刷新头部；`avatar_too_large`、`avatar_unsupported_type`、`avatar_empty` 按对应原因提示。
- 点账号卡片进入**个人页**，承载以下操作：
  - **修改头像**：从相册选择图片，走 `POST /api/v1/me/avatar`（真实可用）。
  - **退出登录**：保留既有行为，清 token、资料、能力与头像缓存后回登录页。
  - **切换昵称**：`PATCH /api/v1/me`，成功后头部与个人页立即更新。
  - **修改密码**：`POST /api/v1/me/password`，需先取 `purpose: "change-password"` 的邮箱验证码随请求提交；成功后不踢回登录页（服务端保留当前 token）。
  - **邮箱只读**：服务端没有换绑接口，个人页只展示不提供入口。
- 「我的」页**不再有「连接信息」入口**，其职责并入账号卡片与个人页。
- 「我的」页的用户名必须在冷启动时也可见：会话恢复后应立即取 `/api/v1/me`，不能依赖登录时写入的本地缓存；取不到时显示占位而不是空行。
- 收藏日报列表：仅存于本机，不同步服务端，不改变服务端任何状态；可取消收藏并进入对应日报详情。
- 偏好：界面语言选择。**不再提供 Base URL 编辑**——服务地址固定为 `https://reachapi.niuma.art`。
- Preferences 增加**亮色 / 暗色 / 跟随系统**三种外观模式；切换后当前页面立即生效并持久化。编辑风/简洁风与主题色继续独立保留。

- 连接信息：当前服务地址、更换凭证入口；更换凭证复用连接页的 `/health` + `/api/v1/channels` 双验证，通过后才覆盖 Keychain。
- 空收藏时只给空态标题与一句下一步说明，不展示任何服务端缓存内容。

## 注册与登录

登录与注册是两条入口；注册成功后直接进入 App，不需要再登录一次。

- 登录 `POST /api/v1/login` 的 `username` 同时接受**邮箱或昵称**；两者都唯一，不会一个标识对应两个账号。邮箱大小写不敏感。
- 登录页**不提供 Base URL 输入**：服务地址固定，用户无需也不能改。
- 登录响应含 `token`、`expiresAt`、`user{id,name,email,tier,avatarUrl}` 与 `capabilities`。客户端保存 token 与过期时间，并把 `user`、`capabilities` 供账号头部与能力判断使用。
- 登录失败仍是 `401`，且不区分「用户不存在」与「密码错误」；客户端不据此给出不同提示。
- 登录页提供进入注册页的入口；注册页字段依次为**昵称、邮箱、密码、确认密码、邀请码**，邮箱旁注明「暂不需要验证」。
- 注册 `POST /api/v1/register`（公开、无需 Bearer）成功返回 `201`，响应形状与登录完全一致；客户端直接使用返回的 token 进入 App。
- 注册失败按服务端 `code` 给出对应提示，不复用笼统的网络错误文案：邀请码相关 `invite_not_found` / `invite_used` / `invite_revoked`；昵称 `nickname_required` / `nickname_too_long` / `nickname_taken`；邮箱 `email_required` / `email_invalid` / `email_taken`；密码 `password_required` / `password_too_short` / `password_confirm_required` / `password_mismatch`。
  - 实测：服务端已返回**中文 `message`**（如「邮箱格式不正确」「昵称不能为空」「密码至少 8 位」「两次输入的密码不一致」）。客户端优先展示服务端 `message`，本地文案只作为 `message` 缺失时的兜底，避免两份文案漂移。
- 校验失败不消耗邀请码：密码打错可重试，邀请码仍有效。
- 创建频道超出档位上限时服务端返回 `403 channel_quota_exceeded`；客户端按「已达上限」提示并引导删除旧频道或联系管理员，不当成网络错误。订阅他人频道不占配额。
  - 实测：`free` 档第 1 个频道返回 `201`，第 2 个返回 `403 channel_quota_exceeded`，`message` 已含可读说明，可直接展示。
  - 实测：建频道时缺少连接器返回 `400 connector_required`，与配额错误是两件事，不要混为一谈。
- 注册页不提供头像上传（服务端刻意如此）；头像在「我的」页设置。
- **退出登录**：入口在个人页，点击后先弹居中确认卡。退出时除清除 token 与过期时间外，必须一并清除 `/me` 拉取的用户资料、能力状态与头像缓存，界面回到登录页，不残留上一账号的任何头部信息；重新登录另一账号后不得显示旧账号数据。
## 频道列表

频道页是同一条滚动列表，按当前用户与频道的关系分三段呈现，顺序固定为「我的频道」「订阅的频道」「发现更多」。

- 头部大标题「频道」与副行「N 个频道 · 按 {时区} 触发」，`N` 为「我的 + 订阅的」总数，不含「发现更多」。
- 导航栏右侧常驻 `+` 新建入口；菜单只保留「新建频道」，不再有「从模板新建」。
- **我的频道**：`owner == "creator"` 的项。卡片形态与既有编辑风一致：标识点、名称、`follow` 显示「跟踪」徽标、`enabled` 开关、提示词两行截断、状态 chip、时间表描述、连接器名。
- 我的频道中 `published == false` 的项照常显示与编辑；界面不提供公开 / 取消公开入口（`published` 只有管理员能改）。
- **订阅的频道**：`owner == "subscriber" && subscribed` 的项。卡片只读：显示订阅色点、名称、创建者频道的时间表与连接器、日报最近时刻，并带「订阅」只读标记；不渲染 `enabled` 开关、编辑、立即运行与删除入口。
- **发现更多**：来自 `GET /api/v1/channels?discover=1`，只列出 `subscribed == false && owner != "creator"` 的项。默认折叠，展开后每项显示名称、方向摘要与「订阅」按钮，并显示可订阅数量。
- 「发现更多」数据在进入频道页时与默认列表并行加载，与刷新、下拉刷新一起重取；单次请求失败只让该段显示行内提示（折叠时也可见），不影响「我的」与「订阅的」两段。
- 三段均为空时（既没有频道也没有可订阅项）显示空态：「频道由管理员开通，或先订阅一个公开频道」。
- 开关切换即时生效：先本地翻转，调用 `PATCH /api/v1/channels/:id` 提交 `enabled`；失败则回滚并提示原因。只有我的频道有开关。
- 状态 chip 三色区分：运行中（`queued`/`collecting`/`writing`）用绿色系；`missed` 用中性灰；`failed` 用警示色。「未启用」在关闭状态显示为中性 chip。
- 时间表描述：把 `schedule` 渲染为「周一、三、五 08:00」「每天 07:30」「每周二 09:00」这类人读短语。
- 运行状态轮询只作用于屏幕内可见行：每 60 秒对可见频道逐个 `GET /api/v1/runs` 或 `GET /api/v1/channels/:id/runs` 取最近一条运行；页面不可见即停。订阅频道同样可轮询其运行状态（读取不区分身份）。
- 点击我的频道卡进入编辑页；点击订阅频道卡进入只读详情页。
- 频道标识色由 `channelId` 稳定映射；订阅频道优先使用 `subscriptionColor` 对应颜色，映射不上时回退本地色板，再回退按 `channelId` 的稳定色。

## 订阅频道

订阅频道的一切写入只发生在「订阅关系」上，频道本身对订阅者只读。

- 订阅：`POST /api/v1/channels/:id/subscribe`，请求体 `{ "color": "…" }`，`color` 取当前色板选中的颜色值（≤32 字符）。`201` 与 `200`（幂等重复）都视为成功：该频道从「发现更多」移到「订阅的频道」，不产生重复条目。
- 改订阅色：`PATCH /api/v1/channels/:id/subscribe`，请求体只含 `color`；成功后直接使用响应里的完整 channel DTO 刷新列表与详情，不重新拉整页。
- 取消订阅：`DELETE /api/v1/channels/:id/subscribe`，成功后该频道从「订阅的频道」移除，其日报立即从日报流、日报详情与频道筛选中消失；频道与已发布日报在服务端不删除。
- fork：`POST /api/v1/channels/:id/fork`，点击后弹出二次确认，说明「复制成我的频道，并取消当前订阅」；确认后按原名 fork（不额外填名），成功后新频道以 `owner == "creator"`、`published == false` 进入「我的频道」并进入编辑页，原订阅同时消失。
- 订阅色语义：客户端复用既有 12 色调色板。订阅时提交所选颜色的色值字符串；读取时把 `subscriptionColor` 与色板色值比对，命中即用该色，未命中或为空字符串时回退到本地色板（`ChannelColorStore`），再回退到按 `channelId` 的稳定色。服务端不维护色值枚举，客户端也不假设它返回的一定是合法色值。
- 订阅色为空字符串或 `null` 时按「未设置」处理，不渲染空色点，也不把空字符串显示在界面上。
- 编辑、保存、删除、立即运行在订阅频道上一律不渲染入口；服务端拒绝（`403 subscriber_read_only`）只作为兜底错误文案，不作为交互路径。

## 订阅频道详情

- 只读页面，进入后不提供导航栏「保存」。
- 展示：订阅色点与名称、频道方向（提示词）、口吻、采集时间表、连接器名、最近日报时刻。
- 时间表与连接器只读呈现。
- 动作放导航栏菜单（`ellipsis.circle`）：fork 成我的频道、取消订阅；取消订阅需二次确认，说明频道与历史日报不会删除。
- 改颜色是页面内的普通行（标题 + 色点 + 色名 + 行尾箭头），不是底部按钮。
- 页面不使用底部通栏按钮。
- 顶部在动作失败时给出行内提示，呈现归一化原因，保留当前页面。

## 错误映射（订阅相关）

- `403 not_published`：「该频道尚未公开」。
- `409 own_channel`：「这是你自己的频道」。
- `403 subscriber_read_only`：「订阅频道只读，可 fork 后修改」。
- `404 presets_removed`：「旧接口已停用」。
- `400 invalid_input`（颜色超长或缺字段）：「颜色最多 32 个字符」。
- 以上均走统一错误归一化与本地化键，视图内不散落 switch。

## 新建频道

- 频道页 `+` 菜单只有「新建频道」一项，进入新建页；不再有「从模板新建」。
- 字段：名称（必填）、频道方向（必填）、口吻、采集时间表、连接器（多选，至少一个）、标识色。
- 连接器为空时在提交前提示「请至少选择一个连接器」，不提交会必然 `missed` 的频道。
- 提交调用 `POST /api/v1/channels`，请求体 `{ name, prompt, tone, schedule, connectorIds }`。
- 成功后新频道作为 `owner == "creator"` 进入「我的频道」，并按所选标识色写入本地色板。
- 创建流程不请求任何预设接口；`GET /api/v1/presets` 与 `/presets/:id/instantiate` 已下线，客户端不得再调用。

## 频道编辑

- 整页一次保存：导航栏「取消」「编辑频道」「保存」。只有 `owner == "creator"` 的频道进入此页。
- 字段：名称（单行）、提示词（多行）、口吻（单行）、采集时间表（星期多选 + 时间点 pill 增删）、连接器（只读列表）。
- 字段只用标签 + 控件，不写解释性小字。
- 保存调用 `PATCH /api/v1/channels/:id`，只提交被改动的字段。
- 服务端返回 `409 busy` 时：顶部出现警示样式提示「频道正在运行，暂时无法保存。结束后可修改，已填写的内容不会丢失。」，表单内容全部保留，用户可稍后重试。
- 其他错误按错误归一化呈现原因，同样保留输入。

## 运行状态

客户端按三分法呈现运行：

- `queued` / `collecting` / `writing`：轻量进行中指示，无可用动作。
- `published`：不显示运行装置，只呈现日报。「重新生成」仅在存在日报时可出现（ADR 0004 允许的形式）。
- `missed`：中性色，文案「本次未产出日报」。`no-material` 与 `queue-timeout` 都不提供重试。
- `failed`：警示色，文案「运行失败，素材已保留」。
- `cancelled`：服务端没有路径会进入该状态，客户端不实现取消按钮。

## 空态与错误

- 无频道且无可订阅项：说明频道由管理员开通，或先订阅一个公开频道；不提供无效的「新建」入口以外的假入口。
- 频道 `connectorIDs` 为空且 `enabled`：提示「未配置连接器，运行将不会产出日报」。订阅频道不显示该提示（连接器由创建者决定）。
- 断网：直接提示「当前无网络」，不展示任何缓存内容；页面为空态而非降级内容。
- 未授权（401）：提示凭证失效并引导回到连接页重新输入。
- 请求失败：显示错误原因与重试入口，保留页面上已有的可交互状态。

## 鉴权与连接

后端以账号密码换取短期会话凭证；旧的长期 Bearer Token 已全部失效。

- 首次启动无会话进入登录页：顶部是品牌图形 + 「Reach News」字标，下面直接是账号与密码字段；服务地址固定，不可编辑。
- 登录调用 `POST /api/v1/login`，请求体为 JSON `{username, password}`。
- 成功后保存 `token` 与 `expiresAt` 到 Keychain 与本机偏好，进入主界面。
- 失败时给出归一化原因且**不写入任何凭证**；凭据错误不区分「用户不存在」与「密码错误」。
- 密码只在提交时使用，成功后立即从内存清空；不落盘、不写日志。
- `429 too_many_attempts`：显示锁定提示并禁用提交按钮，**不自动重试**，冷却结束前不放行；冷却期内的提交直接拦在本地。
- 会话 7 天有效；启动时若已过期则丢弃并回登录页。
- 任何请求收到 401：清本地凭证并回登录页，不自动重试。
- 退出登录调用 `POST /api/v1/logout`；无论返回值如何都立即清本地凭证。
- 所有 `/api/v1` 请求带 `Authorization: Bearer <会话凭证>`；不访问 `/admin/*` 与 `/admin/api/*`。
- 「我的」页展示当前地址、凭证是否已保存、到期时间，并提供退出登录。

## 分页

- 参数 `?cursor=<offset>&limit=<n>`；`limit` 固定使用 20 或显式正整数，永不为 0、负数或超过 100。
- 客户端从不传负 `cursor`，也不把负值持久化。
- 深分页不稳定因此只用于向后滚动；「是否有新内容」与去重一律靠 ID 集合与 `lastSeenAt`，不靠偏移。

## 轮询

- 无 SSE / WebSocket / 推送可用，全部靠轮询。
- 进入日报页拉一次 `GET /api/v1/cursor?since=<lastSeenAt>`；停留期间每 60 秒一次；下拉刷新额外触发；离开页面即停。
- 请求总是带 `since`；无历史基线时以 1970 年作为起点全量拉取。
- 推进 `lastSeenAt` 时取响应中最大的 `created_at`，不用本地当前时间。
- 响应中 `channels` 视为配置被改动，触发频道列表刷新。

## 持久化

- 不缓存日报与素材内容。两个 Store 分开：`AppSettings.lastSeenAt`（轮询基线，几十字节元数据）与内容 Store 严格分开命名与存放。
- 收藏仅存本机、不同步服务端、不改变服务端状态。
- 界面语言与 Base URL 存本地偏好。

## 界面文案与动作位置

遵循苹果的交互理念，界面默认只给「标题 + 交互组件」。

- 不为标题、字段、按钮配解释性小字；用户能从标签与控件本身理解的部分一律不加辅助文案。
- 表单字段用标签加控件即可，不写「这个字段决定什么」「如何填写」之类的引导语。
- 仅以下情况保留文字：不可逆操作前的二次确认说明；服务端拒绝与校验失败的错误原因；空态需要用户知道下一步做什么。
- 不使用底部通栏大按钮作为页面主操作。主操作放导航栏（如「保存」「完成」），或作为列表行、行尾箭头、开关、分段控件等 iOS 惯用控件。
- 破坏性操作走导航栏菜单或行内入口加二次确认。
- 整宽按钮仅用于单一任务的一次性确认（如登录页提交）。

## 设计 token

两套 token 并存，按界面归属选用，视图内不写字面色值：

- 编辑风（日报、频道、我的）：`canvas` #FBFAF7、`paper` #F1EFE9、`surface` #FFFFFF、`ink` #14140F、`ink2` #53514A、`ink3` #8B877E、`line` 黑 10%、`chip` #F2F0EA。
- 追问风（追问页）：`askBackground` #F6F5F2、`askSurface` #FFFFFF、`askBubble` #EFEDE8、`askUser` #121211。
- 状态：`running` #EAF0EC / 前景 #3D6B5C、`missed` #EFEDE7、`failed` #FAF0EC / 前景 #A5452A。
- 频道标识：12 色调色板（azure #2F6F9E、emerald #2E7D5B、ember #B05A2A、magenta #8C3B63、violet #6A4FA0、amber #B08615、teal #1F7A76、brick #9C2F2F、olive #4A5D23、indigo #2E4E8F、walnut #7A5C3E、graphite #4A4A55）。同一色板同时承载订阅色：订阅时提交色值字符串，读取时比对，未命中按「未设置」回退。
- 圆角：8 / 12 / 16。数字使用压缩体（Barlow Condensed 族或系统 condensed 宽度）。

每个中性 token 都是**亮/暗成对**的（承载在 UIKit 动态色上，随 `preferredColorScheme` 解析），视图里仍只写语义名：

| token | 亮 | 暗 |
| --- | --- | --- |
| `canvas` | #FBFAF7 | #121210 |
| `paper` | #F1EFE9 | #1F1F1B |
| `surface` | #FFFFFF | #262622 |
| `ink` | #14140F | #F2EFE7 |
| `inkSecondary` | #53514A | #B5B1A6 |
| `inkTertiary` | #8B877E | #97938A |
| `line` | 黑 12% | 白 12% |
| `lineStrong` | 黑 20% | 白 20% |
| `chip` / `field` | #F2F0EA | #31312B |
| `askBackground` | #F6F5F2 | #14140F |
| `askSurface` | #FFFFFF | #1F1F1A |
| `askBubble` | #EFEDE8 | #31312B |
| `askUser` / `askUserText` | #121211 / #F7F6F4 | #EDE9DF / #17170F |
| `running` 底/前景 | #EAF0EC / #3D6B5C | #1B2A23 / #8FD3B5 |
| `missed` 底/前景 | #EFEDE7 / #53514A | #2A2823 / #B5B1A6 |
| `failed` 底/前景 | #FAF0EC / #A5452A | #2E1E19 / #E79C80 |

- 强调色（`ThemeTint`）同样成对：`ink` 走 `Palette.ink`，azure/emerald/ember/violet/teal 在暗色下取同色相提亮一档，保证在暗底上可见。
- 频道标识 12 色板不参与亮暗切换：它同时是订阅色的取值来源，色值字符串必须与服务端存的一致。
两套风格各有一组底色（同样成对给出亮/暗），这是切换风格时最直观的差异：

| 风格 | `canvas` | `paper` | `surface` |
| --- | --- | --- | --- |
| 编辑风（暖纸、衬线） | #F5EFE2 / #17140F | #EBE3D2 / #1E1A14 | #FFFCF4 / #262219 |
| 简洁风（纯白、无衬线） | #FFFFFF / #0C0C0C | #F2F3F5 / #171717 | #FFFFFF / #1F1F1F |

- 字形也按风格切换：编辑风用 `.serif`、字重 semibold；简洁风用无衬线、字重 medium。根视图统一施加 `.fontDesign`，详情页标题与正文小标题另有显式字体（`Theme.headingFont(size:style:)`）。
- 页内列表行底色取 `Theme.surface(for:)`，不再固定为白，否则两套风格的层级差看不出来。

## 风格与主题色的作用范围

两套偏好各有明确边界：既不能有页面「没跟上」，也不能把语义色当装饰色用。

**风格（编辑风 / 简洁风）覆盖**：页面画布、卡片与列表行底色、卡片描边、字形（衬线 / 无衬线）、标题字重、表单输入框底色。适用于日报流、日报详情、频道列表、频道编辑与新建、订阅详情、连接器选择、我的、个人页、偏好、收藏、登录与注册。

**风格不覆盖**：追问页（刻意保持近单色工具风）、hCaptcha 页、状态色（运行中 / 错过 / 失败）、频道标识色、套餐徽标配色、警示红。

**主题色（强调色）覆盖**：主按钮、空态与错误态的操作按钮、开关打开态、筛选按钮激活态与勾选、订阅按钮、时间表星期选中态、颜色选择的选中圈、收藏图标、追问胶囊，以及系统控件（导航栏按钮、标签栏选中、Picker、Alert 确认按钮，由根视图 `.tint` 统一施加）。

**主题色不覆盖**：正文与小标题文字、链接（链接保持正文色 + 下划线 + 外链图标）、状态色、频道标识色、套餐徽标、破坏性操作的红色、追问页气泡与底色、品牌图形。

主题色只改「强调」，不改信息结构与交互位置；换色后所有选中态与主操作必须一起变化，不能只变其中一部分。

## 本地化

- 界面文案全部走本地化键，`zh-Hans` 全量覆盖新界面，`en.lproj` 与中文键集完全对齐。
- 跟随系统语言；缺失译文回落中文。
- 术语使用 `GLOSSARY.md` 的词表：频道、日报、分组、条目、素材、运行、采集时间表、口吻、连接器、错过、失败、追问、收藏、偏好。

## 功能开发中约定

稿件中出现、但当前服务端未提供数据支撑的位置，先按稿子做出界面，并在该位置显示「功能开发中」，同时不展示伪造数据：

- 追问页的引用素材卡与「展开素材 X」快捷动作。

这些位置不承担任何验收结论，也不得填入替代数据来掩盖服务端缺口。频道新建入口的保存动作在 `GET /api/v1/connectors` 可用后已落地，不再属于本节。

## 测试策略

- 单元测试覆盖：DTO 解码（含 `/cursor` snake_case 与整数 `enabled`、频道五个订阅字段、空字符串 `subscriptionColor`）、时间解析与时区展示、`missedReason`/`error.code` 的未知值保留、四个订阅错误码归一化、分页参数构造拒绝负值与越界、`lastSeenAt` 取最大 `created_at`、筛选与去重逻辑、频道可写性三判定（`canEdit`/`canSubscribe`/`canUnsubscribe`）、订阅与取消订阅与改色与 fork 的请求方法与路径、频道编辑只提交改动字段、`409 busy` 不丢输入。
- 本轮的正文与摘要另需覆盖：`body` 的三种状态（有正文 / `null` / 字段缺失）、`paragraphs` 为空数组、`link` 缺 `url` 时降级为纯文字、未知 segment `type` 按纯文字处理、`summary` 为 `null` 与空字符串、以及「无论是否有正文都不渲染 `sections`」。
- Markdown 渲染另需覆盖：`## 小标题`、无序列表、有序列表、`**粗体**`、`*斜体*`、行内代码、引用块、围栏代码块与链接，各自解析为对应视图而非字面标记；覆盖一期里同时出现多种语法；并确认 `title` / `summary` / `sections` 中的同种标记不被解析。
- 样本取自 `Fixtures/*.json`，必须覆盖：`lastBriefAt: null`、`connectorIds: []`、`owner: "subscriber"` 的订阅项、`subscriptionColor: ""`、`published: false` 的自建频道、`missed` + `no-material`、`failed`、多分组、条目引用多条素材；另需覆盖带 `body` 的日报、`body: null` 的日报、`summary: null` 的日报。
- UI 测试以可访问性标识驱动，覆盖日报流的搜索与筛选、频道卡开关、订阅卡无编辑入口、订阅按钮把项从「发现更多」移入「订阅的频道」、编辑页 `409` 提示；UI 测试不打真实网络，使用可注入的固定响应。
- 构建与测试证据来自 GitHub Actions 的 iOS 任务；Android 任务只需 `assembleDebug` 继续通过。

## 非支持能力

客户端不得假装具备以下能力，界面相应位置保持缺失或明确不可用：

- 公开或取消公开频道：`published` 只有管理员能切换，`POST /channels` 传入 `published: true` 会被忽略；客户端不提供公开开关。
- 订阅者修改频道、触发运行或删除频道：服务端分别返回 `403 subscriber_read_only` 与 `404`，客户端不渲染这些入口。
- 追问接入 LLM（`answer` 是确定性拼接）。
- 为 `missed` 运行提供重新生成（ADR 0004）。
- 枚举或选择连接器（`/admin/api/connectors` 需管理员鉴权）。
- 取消运行（服务端无路径进入 `cancelled`）。
- 依赖 `PUT` 等未实现方法的方法错误区分（服务端回 404）。
- 在读者端展示 `sections` 分组、条目卡或「本期采集」入口；`sections` 不进入这个界面。
- 把 `sections` 当作正文的脚注或字幕，或用它反推正文应当写什么。
- 对 `body` 以外的字段做 Markdown 解析：`title`、`summary`、`sections` 的标题与摘要一律纯文本。
- 在正文里渲染 HTML：正文只按 CommonMark 处理，不引入 HTML 渲染。
- 读取频道的 `title` / `description` / `displayTitle`（服务端已移除）。

## 范围约束

- 本轮只交付 iOS。
- `android/**` 不做任何改动，仅要求 `assembleDebug` 继续通过。


### 最新 UI 修订

- 退出登录先显示确认弹窗，用户确认后才清理会话。
- 登录页主登录区域垂直居中；移除 Connect to Reach News 与 Enter/keychain 辅助说明；注册入口使用下划线。
- follow 入口显示为小铃铛图标；点击先弹确认，确认后进入创建页。
- Filter 面板不显示 N briefs 数量辅助文字。
- Preferences 删除与控件重复的 language/style 辅助文字；两套风格差异扩大，主题色选择立即作用于当前页。
- 每条链接后的外链图标与该链接下划线相邻，不集中在段尾。
- follow 与小标题最后文本片段同行流式排列，标题换行时允许按钮随最后一行流动。

### 最新 UI 修订（第五轮）

- **统一确认卡**：所有需要二次确认的入口，一律使用**屏幕中央的圆角矩形卡片**，卡片内含问题文字与确认按钮（可带取消）。不使用系统 `confirmationDialog` / action sheet，也不使用对话气泡样式。卡片垂直居中，不贴顶、不偏上。适用于退出登录、日报小标题 follow 确认及其它所有确认入口。
- **登录页品牌区**：登录页重新显示品牌图形与「Reach News」字标；仍不显示「Connect to Reach News」副标题与 Enter/keychain 等解释性辅助文案。
- **小标题换行**：日报详情页的小标题文字按容器宽度换行，不横向溢出、不被裁切；长标题折行时 follow 按钮与最后一行同行。
- **收藏入口**：日报详情页导航栏右侧提供收藏按钮，未收藏为 `bookmark`、已收藏为 `bookmark.fill`；点击即切换并持久化到本机收藏，随即出现在「我的 → 收藏」。列表行不再新增收藏入口。
- **暗色 token**：暗色模式给出一组成对的画布 / 纸面 / 卡片 / 分隔线 / 正文 / 次要文字取值，保证层级之间对比度可辨；强调色与状态色在暗底上可见。亮色 token 不变。

### 最新 UI 修订（第六轮）

- **二次确认用原生 alert**：所有确认入口（退出登录、小标题 follow、取消订阅、fork、删除频道、收藏）统一使用 SwiftUI `.alert`：屏幕正中、系统圆角、无气泡尖角。不使用 `confirmationDialog`（iPhone 从底部升起、iPad 贴触发点并带箭头），也不使用自定义卡片。
- **follow 位置**：铃铛紧跟小标题最后一个文字（单行贴该行文字之后；折行时贴最后一行文字之后），并有可见的按钮外观（浅底圆角容器 + 描边），不使用 HStack 把按钮推到块最右。
- **收藏按钮**：详情页导航栏的收藏图标使用当前主题色（`appearance.tint` 解析出的强调色）；未收藏为 `bookmark`、已收藏为 `bookmark.fill`；点击先弹原生确认（收藏 / 取消收藏），确认后切换，并反映到「我的 → 收藏」。
- **两套风格必须明显不同**：编辑风用衬线字形（`.serif`）、暖纸底色与更重的标题；简洁风用无衬线、纯白底与更平的层级。差异来自字形、底色与标题字重字号，不能只改底色。


## 已确认：内嵌分组设置与文字大小（本轮优先于历史冲突描述）

- 删除首页频道数和日报数整行，不留空位，品牌仍在搜索上方。
- 我的页及个人资料/外观与阅读/昵称密码编辑等子页使用 Inset Grouped List：分组标题在卡片外，相关行放同一卡，行首固定图标栏、主标题、右侧值或控件对齐，不添加截图里的无关业务。
- 我的页个人资料头部不套普通设置卡；收藏仍是文章列表，但统一背景、标题和行内字体角色。
- 所有“偏好”可见入口及标题改为“外观与阅读”；外观、风格、主题色、文字大小按分组呈现，语言可单独归类，不重复控件标签的解释文案。
- 新增文字大小较小/标准/较大三档，默认标准，本机持久化、重启保留，仍尊重系统 Dynamic Type；覆盖阅读和普通界面文字，不强行缩放系统导航栏/图标。
- 新增“帮助与关于”入口，可进入同名简洁占位页并返回，不编造帮助内容或创建无响应入口。
- 同一主题内字体按角色统一；清除全局 serif 残留。编辑风与简洁风通过底色、标题字重大小区别（不打包字体，用户选择 B）。
- 验收：真实模拟器我的/个人页/外观与阅读/昵称密码编辑截图与导航；三档即时切换、重启保留、系统大字号下无水平溢出；保留既有文章导航回归。
- 不改 Android、后端协议、账号操作和收藏数据语义，不新增截图里的论坛功能。


## 最新确认：滑条与中等密度

- 文字大小改为原生连续Slider，90%–115%，默认100%，即时生效并持久化，继续尊重系统Dynamic Type，兼容此前三档存储。
- 删除文字预览区，不再出现预览文案或卡片。
- 设置及子页普通设置行约52pt总高度（不叠加44pt内容最小高度和系统padding），组间距收紧；AX字号允许自然增长。
- 其它密集页面（首页/频道）适当放松辅助文字与内容间距，统一中等密度，不改布局信息结构。
- plain页面标题Bold、小标题Semibold、正文Regular；编辑风仍更强，不打包字体。
- 用户资料整体放回圆角卡片并补亮暗适配细边框。
- 验收原生滑条拖动/持久化、无预览、首页/频道/我的/外观与阅读/账号截图以及文章点击回归。


## 最新确认：主页面统一与精简入口

- Me仅Account/账户与Settings/设置两组：前者用户卡带边框，后者收藏/外观与阅读/帮助与关于；移除Reading Support碎组。
- Me右上crown订阅计划入口，原生alert显示暂未开放并关闭；个人资料Plan行删除，用户卡tier徽标保留。
- 帮助与关于新增检查更新入口→真实版本与构建号子页；无后端接口时明确暂不可检查，不请求虚构接口或伪报最新。
- 设置与子页进一步收紧空白，卡片采用与其它页面一致的中等圆角；AX允许撑高。
- 频道页删除数量/triggered时区行；首页日期改小号日期与延伸分隔线，随滚动。
- Reach News/Channels/Me使用统一字号字重和左侧对齐基准，首页品牌保留图形。
- 详情底部Ask不含发送图标，仅输入法发送键提交；空白不发送，右上Ask保留。
- 验收真实模拟器主页面/设置/检查更新/订阅alert及键盘发送；更新比较待后端契约，不伪称完成。


## 最新确认：首页时间与采集Skill迁移

- 首页移除日期分组标题/分割线，每个日报行右下时间：不足60秒刚刚，60秒起不足3600秒N分钟前，3600秒起不足86400秒N小时前，否则日期（跨年带年份）。未来时间夹取刚刚；页面停留定期更新。
- GET /collector-skills替代/connectors获取分页目录；POST/PATCH频道仅写collectorSkillIds稳定ID，不再写connectorIds/connectors/iconUrl。
- 解析collectorSkillIds/collectorSkills/collectionStatus，显示失效来源和暂停原因，保留已失效绑定供修改，不影响历史日报阅读。
- 无可用Skill允许enabled:false草稿；启用至少一个有效来源。更换绑定不自动启用，用户明确选择才提交enabled:true。
- 处理collector_migration_required/collector_skill_required/invalid_collector_skill/busy错误，展示服务端message。
- collector iconUrl相对API origin（不是/api/v1重复拼接），SVG静态安全渲染，不发送Bearer；null/404/失败默认图标，按完整URL哈希变更更新。
- 不改历史日报正文/订阅/账号契约，不造更新接口。依据后端2026-11-28已发布的collector-skills和collector-icons文档。
- 单测覆盖时间边界/跨年/未来、DTO兼容、写请求无旧字段、草稿与无效来源；真实模拟器检查行右下时间、来源选择与停用状态及文章导航回归。


## 最新确认：登录头像收藏与频道分类修复

- 首页继续分割列表，不做圆角卡片。
- 登录品牌放大居中，账号提示用户名或邮箱/Username or email，移除管理员分配字样。
- 头像上传前纠正方向缩放压缩，匹配JPEG mime与扩展名并控制<2MB；成功立即更新本地显示，再刷新服务端资料/失效旧缓存；显示可读实际错误，不声称消除所有网络失败。
- 收藏频道名根据channelID补全，不依赖首页加载、无空字符串兜底。
- 频道页顶部我的/已订阅/发现切换栏替代小字分组；发现不额外折叠；列表不显示missed/no brief this run和内部Skill绑定提示，编辑可用普通来源选择文案。
- 验收图片大图压缩/方向/超限测试、头像成功后相同URL刷新与失败不覆盖、收藏缺name补取、模拟器登录品牌与分类切换及首页导航保留。


## 最新确认：Mine/Discover两栏与完整发现卡

- Mine合并创建与已订阅频道，两栏仅Mine/Discover，订阅者只读权限不变。
- Discover卡接近普通卡大小，统一宽度字号padding，保留名称/方向摘要/发布者/订阅按钮，不显示时间和采集来源，留白适度。
- 发布者须真实API字段；当前已读后端channel DTO未提供，暂隐藏该行并在报告列接口缺口，不猜用户名或显示owner关系为发布者。
- 收藏入口只Saved/收藏，不显示数量。
- 模拟器验证两栏、Mine两类权限、发现完整卡尺寸/无来源、订阅后移入Mine；发布者字段待真实接口。

## 本轮连接器展示（2026-12-01 提案，最终确认后实施）

本节覆盖旧的“无时间/无连接器/显示发布者/订阅后移出Discover”等相冲突描述，未涉及行为保持接手时实现，不据历史规格恢复已撤回的改动。订阅计划入口固定为用户定义的银行卡creditcard，busy固定文案保留。

### 图标与详情

每个连接器显示真实iconUrl小图标，小圆角方形、横向错位重叠、细边界分层。紧凑预览最多露出4个；无图或失败默认图，不显示彩色空框。日报图标组放发布时间下方；点击原生半屏列表展示全部本期连接器图标和名称，导航栏完成关闭。来源为空则不留空洞/解释文案。亮暗和Dynamic Type保持可读、无水平溢出。（提案验收C1/C2）

### 日报契约

日报独立connectors数组包含稳定id、name、可空iconUrl、deleted，与频道旧connectors字段不是同一模型。所有日报读取端点与cursor briefs摘要均需兼容；缺字段/null/空数组按无来源，按id稳定去重。不从频道当前collectorSkillIds/collectorSkills回填历史来源；频道改源不改变旧日报来源。deleted=true仍保留图标和历史名称，无法恢复的历史ID按接口名称显示且默认图，不猜测。（C2/C6/C7）

### 频道预览

新建/编辑草稿连接器选择即时更新共享图标预览；查看订阅与频道列表使用频道当前collectorSkills/collectorSkillIds。仍保留原选择器，不给订阅者编辑权限；没有图标或已失效绑定保留默认展示而不静默丢ID。（C3）

### 列表与订阅

Mine/Discover均呈标题、方向描述、依schedule与服务器时区格式化的触发时间、连接器叠放图标；无schedule不编造时刻。不展示发布者姓名/头像，但兼容DTO可继续解析creator。Mine仍含创建和订阅两类权限；Discover仅别人的公开频道，排除owner.creator。订阅后仍留Discover且按钮“取消订阅”；原生alert取消不发请求，确认成功同步两列表，失败保留状态与既有错误处理，不盲目重复写请求。（C4/C5）

### 历史来源与图标

相对iconUrl按API origin解析，沿公开无Bearer安全SVG展示边界、默认图和刷新规则。不因deleted隐藏历史图标，不在选择器复活/执行已删连接器；客户端本轮不实现删除/导入/执行管理。?v不是永久版本仓库，内容及ETag可更新，不承诺历次图标快照。（C6/C7）

### IPA试用后的修订（最新决定优先，待本轮最终确认）

紧凑图标外框缩为22pt、最多4个，详情点击区域仍44pt；展开来源列表采用相应小图标。Discover恢复只显示他人公开且未订阅频道，订阅后隐藏，不提供启停、不按enabled排序。Mine订阅频道卡右下Unsubscribe/取消订阅并原生二次确认，取消成功移出Mine并恢复Discover；失败保留关系。自建卡右下是启用/关闭文字动作，不再在标题行显示开关；仅Mine自建enabled=false稳定置底，启用自建与订阅项保持原相对顺序，订阅项不按enabled分组。

编辑内容表单移除启用行，右上与删除同一菜单提供启用/关闭，立即单独提交enabled、不携带其它未保存草稿，成功更新启用状态且保留其它输入，失败保留原状态和原busy固定文案。新建仍保留启用控件，移到全部字段之后表单最底部，不使用固定底部大按钮；保留停用草稿和启用来源校验。本修订覆盖上节“已订阅留在Discover”等旧决定，不扩展至首页、银行卡或其它撤回修复。验收D1–D7见brief。

### 公开连接器图标缓存（用户Build补充）

按完整URL（包含origin与?v）共享缓存验证后的SVG，合并相同URL并发读取；共享无账号HTTP磁盘缓存遵循ETag/Cache-Control重验证，不将?v视为永久历史版本。图标请求不带Bearer/Cookie，不存凭证。404/非SVG/非法内容清对应缓存并回默认图；网络失败允许保留已验证缓存图。缓存大小有界，新的URL独立读取，不按Skill包版本复用错图。

### 2026-12-02 视觉收紧与个人卡片（待最终确认，覆盖旧尺寸/位置）

紧凑连接器外框由22缩至16pt、最多4个叠放，详情入口44pt可点区域与现有缓存/本期来源语义不变。Mine/Discover统一标题、描述、底部元信息层级，schedule与图标组成紧凑元信息区，按钮保持右下；按实际内容自然高度，统一间距内边距，不靠大minHeight占位。长标题/描述、状态与标签/AX可自然换行不挤压按钮，不删除必要运行失败提示或字段。

个人卡片头像仍左侧，名字/邮箱/Pro标签纵向左对齐，标签放邮箱下方，最右独立chevron.right，整卡可点与命中范围不变。Pro字色和底色为更淡的克制金色、边框弱化、增加圆角，亮暗可辨；不改tier原值/权限，不顺带改admin/free、头像大小/账号数据操作。Discover过滤、Mine按钮与停用置底、编辑菜单即时启停保留草稿、新建底部启用保持最新决定。首页、银行卡入口、busy固定文案及后端不改；以真实短/长/多图/亮暗AX和个人卡片截图核对后交付IPA。（提案E1–E5）

### 日报来源链接与发现查看（2026-12-02新增，待最终确认）

日期和16pt来源图标组合为紧凑元信息组，减少日期/图标/正文可见留白，同时保留可用触控范围及缓存。连接器半屏列表行可点击在本行下展开本期链接，最多同时展开一个；依sections.connectorId与连接器稳定ID匹配，按itemIds去重顺序读取当前brief可见素材title/url，显示标题/域名并按用户Build补充通过原生SFSafariViewController内嵌打开合法http(s)，不注入API凭证；正文其它链接保持原行为。空/缺归属不猜，失败逐项重试；不跨run、不按名字/域名/频道配置猜、不恢复正文sections分组布局。

Pro标签仅减小纵向高度成为更扁的淡金圆角小标签，邮箱下与右箭头不变，admin/free和账号权限不变。频道相关时间表星期统一Mon/Tue/Wed/Thu/Fri/Sat/Sun（无句点）短标签、不含每周全拼包装；时间/时区/星期顺序及写入值不变，整周每天短文案保留，首页日期不改。

Discover卡允许查看只读频道详情，右上直接Subscribe；未订阅时无虚假订阅标记/写频道动作，成功同步Mine并移出Discover、失败保留原态与真实原因。订阅后既有取消确认等权限规则不变。保留其余最新布局、启停/排序/过滤、首页、银行卡、busy和后端边界；按F1–F6真实核验后交付新IPA。

### 他人频道只读来源与紧凑列表（2026-12-02新提案，待确认）

Discover列表及未订阅详情不显示颜色圆点，订阅后Mine/订阅详情恢复现有配色区分。他人频道详情不论订阅状态均可点连接器预览打开只读图标/名称清单，无绑定/选择/编辑入口，无本期日报链接或包内脚本/配置暴露；空配置必要空态。连接器列表plain+显式行insets压缩分组空白，普通标题行44pt总高而不叠系统padding；展开链接间距收紧，AX/长名自然增长不裁字，频道只读清单不显示无意义展开箭头。

Pro仅圆角降4pt、字号12pt/纵padding0，继续淡金邮箱下/右箭头与Dynamic Type，不改admin/free。正文http(s)链接统一原生SFSafariViewController，与来源链接一致不注入API凭证；保留阅读位置、下划线/颜色/外链图标及解析，其他页面不改。上述G1–G6覆盖旧颜色圆点/系统外部浏览器/Pro尺寸描述；其余最近订阅启停排序缓存星期、首页银行卡busy后端边界不变，实际测试截图与IPA为准。

### 频道详情连接器摘要（Build144用户补充）

他人频道详情订阅前后均按新建页布局：上方名称/数量SelectorRow，下方独立小图标组；1–2个显示实际名称，超过2个本地化数量，零个显示未配置。点击摘要只读查看绑定清单，无编辑选择。缺失连接器用稳定ID作名字回退，图标失败默认；其余布局与权限不变。

## 私人异步Ask 2026-12-03（待完整Shape确认）

本节替代旧Ask同步answer/确定性占位/无归属共享历史/整轮输入锁等全部冲突描述；不改变已交付的非Ask功能。用户选定当前目录及分支，沿原Run修订Ask，不新建所有者或改后端/数据库/部署。原生alert、克制文案、无底部通栏按钮、安全内嵌Safari等最新项目约定优先于来源文档示意。

### 会话与权限

按当前mobile Bearer主体与具体briefID唯一私人持久会话，首次GET仅惰性创建会话不创建模型任务；同篇恢复/新brief独立。绝不加载/迁移无作者旧sessions/asks、不按频道owner猜用户、不对新契约不兼容fallback旧answer。Store及下载观察以token/origin/身份/brief generation隔离，换账号/401/404/access.revoked停止观察并遮蔽消息/活动/提案/文件、清临时未导出副本，旧响应不回填。404不可枚举，不当空历史；单artifact404先核对会话区分缺文件和失权。已由用户主动导出的文件不声称能远程收回。（K1/K7/K12）

### 快照与事件观察

独立建模conversation/messages/executions/activities/proposals/artifacts/events；消息按seq、实体按ID合并。messages/events与四类实体各自数字cursor/hasMore，limit最多100，首次升序全分页完成后定位最近，不把首100当最近。rowid游标只读新增，旧实体状态靠event局部更新与重连从0分页全快照校正；使用事件水位/generation避免旧快照覆盖新事件。SSE专门传输当前Bearer、Accept text/event-stream；解析UTF8分片/CRLF/多行data/注释/有限帧，id可跳号、重复幂等，access.revoked无id也处理。25秒正常EOF/切后台/断网不等于失败或cancel，退避重连after/LastEventID、前台补快照。JSON events轮询仅是同新协议降级，不重发POST/批准。消息只从完整message.created出现，活动/提案/附件partial payload补作用域并拉完整preview，不假造token流或阶段自然语言。（K2/K5/K7）

### 发送、排队与停止

POST message+稳定requestId，202仅表示持久接收，合并真实user message/execution，不造本地assistant。文本非空<=20000字符、requestID<=128；同key同文本reused不重复执行，改内容409、queue_full429明确处理。发送期间可编辑下一草稿，持久接收仅清对应原草稿；失败保留，未知先快照按requestId核对再同key安全重试，不自动换UUID。running不锁输入/FIFO排队，不声称实时steering或关键词授权；initialQuestion重入不重发。执行queued/running/completed/failed/cancelled，cancelRequestedAt派生停止中；默认Stop仅当前running，queued在面板逐项取消，无bulk暗示。取消必须POST execution cancel并等待真cancelled，关流/离开页不取消，interrupted不重放，已批准完成操作不宣称回滚。（K3/K4/K6）

### 聊天

入口保留日报右上Ask/键盘发送；顶部Ask导航、关联日报标题/日期/本期历史图标与真实短状态、待确认计数，点击回日报或工作面板。长标题不挤导航。用户右/助手左，阅读优先/可复制/安全Markdown链接原生Safari，无宿主路径/秘密/思维链/原始JSON；本地发送状态不冒充模型话。持续多行输入+独立Send/Stop，触控44pt、键盘安全区/亮暗/AX/ReduceMotion。底部用户才自动跟随，上读保锚并新消息/回底入口，返回恢复不创建新任务。空态仅说明具体日报关联和下一步，不伪历史，不加重复辅助小字；无无功能+、语音或上传控件。（K4/K8/K13/K15）

### 工作面板

顶部原生近全高sheet分段活动/待确认/文件，关闭不停止；活动真实可读标题/status/time，详情仅实际安全摘要/公开字段/错误，不从tool名推断查过实时来源，不刷屏读出每个event。消息、活动、业务成功独立。工作面板和聊天确认入口指向同proposalID，pending计数只统计有效项。（K8/K10/K15）

### 确认

七种operation固定：channel.create/edit/delete/subscribe/unsubscribe、follow.create/cancel。展示proposal固定preview的target稳定ID/名、before/after逐changes、sources、schedule/timeZone、enabled、quota、warnings中相关字段；新target.id可null、实际id看result。create默认为private+disabled仍需显式呈现；启用必须提案给非空来源与时间表；禁止前端或模型补userId/published/tier/legacyID等授权值。跟踪来源限本篇，取消只暂停自有follow留历史，不混delete/撤订。订阅不赋编辑权，不暴露他人prompt/config。

详情导航/行内批准拒绝+原生alert，实际仅HTTP proposal decision approve/reject；自然语言“好”不授权，不另发channel API，不提供始终允许/全批。只锁该卡，15min过期与invalidated不可执行；preview读取不重算，改参数新提案新确认。pending/approved/rejected/expired/invalidated与result权威，approved和execution.completed不等于业务成功，未知先读快照核对，双击/重复只一次效果；权限/配置版本/来源审批/时区/配额/busy以服务端重验。批准当前brief源撤订/删除可200成功后404，先确认成功再退出失权态，不当失败重发。当前preview未提供creator/public不可猜，文档要求该子项列联调字段缺口；当前brief.channelID可可靠生成失权警告。（K9/K10/K11）

### 文件

只展示注册artifact ID快照及实际name/mime/bytes/time/execution，不列所有私人临时工作文件。仅固定会话/files/:artifactId授权路径mobile Bearer取bytes，2MiB限制/文件名安全化，UTF8纯文本预览与系统分享保存；HTML亦为文本不执行WebView。原文件修改不改注册快照，不泄漏宿主路径/未注册文件、不传需Bearer URL给Safari、不对任意模型URL带凭证。失权遮蔽/取消下载/清未导出临时文件，明确文件缺失不可用而非无限加载。（K7/K12）

### 引用与能力边界

本篇历史来源继续brief.connectors/同run归档素材，已删历史可显示不可执行，不从频道当前配置推断。新API无结构化Citation/message parts/问题options，首版只显示真实助手Markdown链接、明确ID定位/原日报入口和按execution关联的文件提案，不造引用卡或把旧全素材当每条回答依据；未读取原文不说已读全，truncated明确。来源工具、包/脚本/Shell/账号凭据、实时再查均不存在；search_not_configured明确不可用，不伪进度/结果、不借连接器替代、不禁整聊。无上传/语音/模型选择/跨日报主聊/公开分享/远控/新事件模型或市场，无空壳。（K13/K14）

### 交付与依赖

用户2026-12-03确认新接口已部署，覆盖来源API/UI旧未部署状态；后端临时SQLite/模型桩519通过仍不是客户端或生产已验证。先隔离协议/身份/分页/SSE/幂等/停止/审批/文件/滚动和真实UI截图CI，用户后续明确选择先交付客户端、真实联调明确未做，故本轮完成隔离验证/截图/CI/IPA即可交付；真实双用户、线上SSE和业务权限配额联调保留未做，不以凭证阻塞客户端交付，不能把用户部署确认当客户端验收、不自行部署。保护首页/银行卡/busy固定文案和最新频道/来源/账号成果；不重跑旧成功当新候选通过、不未经授权merge/归档。完整来源覆盖与K1–K16验收存brief，客户端阅读方案为docs/ask-client-plan.md。（K16）

## Ask会话气泡与行内操作（2026-12-03用户纠正，待确认）

本节R1–R6替代上述私人Ask中工作面板、顶部处理中、助手平铺文字等呈现要求。后端新契约/安全/恢复保持。

### 会话承载与审批/文件（R1）

无工作面板入口或活动/待确认/文件分段。以executionId将提案、附件和执行取消/终态放到关联用户消息后的会话位置；重入恢复、按实体ID幂等，不产生第二份授权。待确认卡直接有批准/拒绝按钮、摘要和完整固定diff详情入口；操作仍原生alert+原proposal HTTP decision。过期/失效/停止后禁用、提交中只锁该卡、未知先核对、实际result及源撤订失权反馈、全部七类型权限不变。附件直接会话结果卡预览/系统导出，纯文本HTML/鉴权/撤权取消与临时清理不变；排队取消仍逐消息而非bulk，不丢失活动失败/执行终态。

### 气泡（R2）

用户右助手左，两侧真实文本都有气泡；不再助手无底色整页打印。助手长消息按自然段或完整Markdown内容块稳定拆分多个子气泡，单段过长可按完整句子分组，围栏代码/列表等不截断语法。后端message ID/seq/text不改、恢复去重按原实体，拆分仅渲染，复制可取得完整原文；无逐字假流/延迟逐泡假助手，不新增付费调用。

### 回复中与工具同位状态（R3/R4）

最新用户消息下的助手回复位置显示动态三点，不在顶栏显示处理中/确认数。只在真实待处理/运行状态无工具时显示，终态消失；后发排队不能暗示实时steering，旧运行执行可保留轻量内联状态及Stop。真实running活动在原三点位置语义化说明正在做什么，白名单映射已知get_brief/read_item/read_file/write_file/list_files/present_file/list_channels/propose_action；未知活动泛化，web_search尚未配置不得伪称搜索数据。无原始日志/参数/内部路径/思维链，无虚构工具进度。ReduceMotion静态点、读屏状态克制，气泡/卡片/链接AX可读。

### 新建频道导航与范围（R5/R6）

频道+和日报跟踪等所有新建频道入口隐藏tabBar，回一级页恢复；不改创建逻辑/草稿。R1–R4只调整Ask呈现，不撤销K1–K16其余新协议、安全、幂等、恢复、审批、附件、无凭据无连接器工具/无搜索空壳边界。沿原Run当前分支实施；真实联调按用户选择明确未做，新增UI回归/亮暗AX长文截图和CI后交付新IPA，不merge/归档/生产写。

## 审批闭环交接与顶部头像占位（2026-12-03待确认）

### 后端交接（V1）

用户要求将模型授权暂停—决定—继续的后端变更写为文档。docs/ask-approval-backend-handoff.md区分当前HTTP直接apply/不恢复模型与建议持久waiting_approval/结构化决定/固定toolCall恢复，明确安全/幂等/拒绝/过期/撤权/源失权例外、事件和snapshot/版本及测试。禁止客户端自动发普通“同意”凑模型继续、不截掉重复模型文本假装后端已暂停。文档不是后端实现或部署授权，不改生产。

### 顶部头像（V2/V3）

Ask会话导航栏principal的Ask文字替换为本地约32pt原生动画头像占位，可被后续用户提供正式动画替换；中性圆形小脸/柔和呼吸，不复制Muse商标角色、不做远程生成或工作面板入口。装饰动画不表达模型实际状态，真实三点/工具状态仍在消息下。减少动态效果、非active/离屏静止，AX合并为一个本地化“智能体”，不逐帧播报，返回导航/暗色大字不受遮挡。

### 边界与验证（V4）

当前只交付后端建议文档与头像占位；审批卡简洁化/旧详情页取消及模型继续协议后续按后端契约一起接，不在旧API伪造新能力。头像UI实际验证无Ask文字、有头像、返回和气泡输入可用，亮暗/AX/ReduceMotion按真实检查记录；打包校验后交付新IPA。不改后端/状态权限/新建页无底栏决定，不merge归档。

## Approval v2客户端（2026-12-03正式契约，待确认）

本节以用户指定ask-approval-v2-api.md、ask-approval-v2.schema.json和fixtures/ask-approval-v2.json为正式来源，替代旧handoff建议中不符实际的新实体/decisionStatus/恢复字段及旧HTTP200直接批准语义。P1–P8完整方案阅读视图位于docs/ask-approval-v2-client-plan.md。仅客户端离线实现，v2明确尚未部署、production仍v1；旧“Ask已部署”不覆盖v2。不得生产调用/真实模型/部署或后端源码改动。

### P1 协议门槛

解析snapshot.protocolVersion与capabilities，只有2及approvalContinuation=true启用v2授权。askPromptEditable不是mobile后台权限，不增加编辑后台prompt。对旧v1保留普通私人文本会话，但隐藏/禁用不支持的新版审批并给必要原因，不向旧decision提交新请求、不把200 Proposal解成202 receipt。未知协议fail closed，不回退无作者共享历史或201 answer。

### P2 实体与真实结果

按完整Schema建Message.kind/proposalId/decision，execution.waiting_approval/waitingRequestId/resumeReason/leaseUntil，Proposal.toolCallId/summary/target/effects/warnings(code,message)/version/decision/actionStatus/appliedAt。必填nullable与可省略字段明确区分。waitingRequestId非空/appliedAt非空/approved均不是正在等待或成功判断。完整ActionResult为decision/status/result及可省略reason/accessLost，ActionOutput只允许正式七类结果；legacy裸结果可保留历史展示但无toolCallId不批准、无新版成功推断。MinimalReceipt/MinimalResult为独立安全类型，不解成Proposal也不回填私有实体。

### P3 紧凑会话审批

删除“查看变更”及独立整页diff。正常助手气泡承载server summary、实际effects和warnings，简短且不重复目标/字段；prompt/tone完整新值与清空语义不硬截、不正则隐藏风险，长目标自然换行。轻量同意/拒绝，保留原生最终确认及必要副作用提示，无工作面板。pending可点，提交只锁该卡；过期/停止/失效不可批。202显示已记录/待继续，真实actionStatus=succeeded且结果一致才称成功；拒绝、过期、failed、skipped分开。保留头像和消息下状态，不改参数或直接业务API。

### P4 决定幂等与冻结回执

身份×conversation×proposal持久保存requestId/decision/expectedVersion，body/header同值，版本正安全整数、key非空≤128无控制字符；只发送这些字段，不传userId/toolCallId/executionId/payload。202完整DecisionReceipt可含null execution/decisionMessage及终态code，不能仅按HTTP成功显示批准。首次有效决定胜出，显示receipt真实decision非本地选项；approval.decided与message.created按id/seq合并一个真实user决定气泡，不自动发普通“同意”。超时先快照/receipt核对后同key绑定安全恢复；409冲突/版本变化明确，不换key盲发。receipt为冻结副本，按Proposal.version和execution更新时间/已知状态合并，旧queued不覆盖已成功新结果，随后全snapshot校正。

### P5 等待/恢复/停止

waiting_approval不显示思考三点或running工具，审批待答；queued恢复如实等待，真实running才工作。waitingRequestId终态仍可存在，按status判断。Stop/取消支持waiting（不把等待当running），停止已决定queued保留decision但显示skipped，已完成结果不被停止覆盖。普通消息持续输入并排队，不越过未决授权、不承诺实时steering。审批卡只挂原execution一次，决定消息由后端user.kind识别，恢复的回复状态在最新相关决定下，不重复卡/附件；模型真实续答正常展示，不客户端截回复伪暂停。

### P6 SSE与全量校正

六独立游标从0到hasMore=false；rowid只新增不能同步状态。新增execution.waiting_approval/resumed，approval.requested/decided/action_started/succeeded/failed/skipped完整或patch payload按Schema处理，完整Proposal按version，短patch仅改明确字段，action_started仅临时UI提示。action_succeeded中Proposal|MinimalReceipt独立判型，审计proposal.*不机械推断成功。非持久access.revoked无id立即清私有可读态，不当Event游标；失权后末尾持久事件不保证可读，改专用receipt核对。正常25秒EOF/断线/后台重连不重发消息决定；全snapshot与事件竞态/冻结receipt不能回退状态。

### P7 失权最小结果

决定前在受保护outbox留同身份最小句柄（conversation/proposal/request/version），无summary/preview/正文；普通404或revoked立即清私有消息卡片附件、取消下载，只允许固定receipt GET核对已有请求。最小DTO只显示安全结果/必要ID，不恢复日报访问、不拉snapshot/files/decision或模型、不重放未知动作。源撤订成功显示真实成功+失权；receipt不可得保持待核对，不猜成功，换账号迟到receipt不回填，主动导出副本不可远程撤回。

### P8 检查与发布边界

将三份正式来源作为测试依据，13fixture独立用例不串生产链，覆盖waiting/approve queued/succeeded/reject skipped/expire/stop/revoke/source失权/reuse/conflict/version conflict，59事件及负例、nullable、旧新类型、乱序/分页/旧receipt回退均补检查。Schema定义不是服务端权限替代；不安装依赖、不把旧validator称原生2020。正式后端示例数据为合成，554/554后端测试不等于iOS通过或部署。以离线API/Store/UI与实际紧凑卡/决定气泡/等待停止三点/恢复回复/失权截图CI/IPA交付，v2未线上联调明确保留，生产切换与部署另行授权。不改头像/无底栏新建/其他频道账号、生产/merge/归档。

## 正式章鱼头像（O1–O3，与P1–P8用户已确认一起交付）

用户提供reach-octopus.json，sha256 5a3281d212be2353f748be3d65141924e82106404f1b8612181094b0b69144fd，1979行已完整读取。以此同一章鱼形状/时间线替换顶部临时头像；Lottie5.7.4、512²、30fps、0–90约3秒，基础shape/hold与Bezier，无外部assets/fonts/背景层。拷贝本地资源，不修改只读附件或近似重画角色；标准Lottie固定包版本4.6.1（含许可证/正式SPM资源），aspectFit约32pt、透明留边，不裁触手、不造新底圆。

身体5个Color keypath分别Right Hang Tentacle.Fill、Left Arm.Fill、Head.Head Fill、Left Bottom Tentacle.Fill、Far Right Tentacle.Fill；Face.Eye L.Eye Fill/Face.Eye R.Eye Fill/Face.Mouth.Mouth Stroke为3个五官Color keypath。前缀Octopus。按AppearanceStore当前accent解析实际亮暗色映射body，face按body亮度选深/浅对比，不**.Color整图同色染没眼口；主题即时更新但不改path/时间/alpha。读取JSON本地无运行网络。

保留装饰身份非模型状态、减少动态效果frame0、后台离屏暂停/恢复循环、单AX“智能体”和导航返回/大字布局。静态结构/颜色对比单测与实际Lottie加载/8 keypath/亮暗主题UI截图、CI/IPA联合P1–P8验证；不把静态JSON检查当渲染通过。不改后端/生产、v2部署仍另授权；用户明确要求V2与章鱼一起并确认，沿原Run合并Build。

### 范围边界与验证

用户确认后端已部署，覆盖来源文档旧“尚未部署”状态；不等于Agent完成真实接口联调。首页日报列表及时间不改；账号/收藏失败布局/昵称密码行高、银行卡入口/busy固定文案、Android和后端不改。不将当前CI旧成功套新候选，实际核验DTO/来源去重/空值/历史删除/订阅状态与确认、真实模拟器截图及构建结果；生产联调缺凭证须明确未做。（C8）
