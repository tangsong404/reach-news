# 目标

日报详情页的正文有两处需要改动。

1. **正文链接可辨**：当前正文里的行内链接能点，但与正文同色（全局 tint 是近黑色 `Palette.ink`），在纸色底上等于看不见。
   用户实机试用后明确：**不要蓝色着色**，改为**下划线 + 外链图标**（SF Symbols `arrow.up.forward.app`），文字保持正文色，点击行为不变（仍用系统浏览器打开）。
   **每条链接后面都要跟一个图标**，不是整段只有末尾一个。
2. **小标题后面跟「follow」按钮**：小标题本身**不加下划线、不可点**，保持普通标题样式；按钮文字为 **follow**，**紧跟标题文字之后**（不是贴在小标题整块的右边，也不是加号图标）。点该按钮**直接进入频道创建页**，不弹窗、不需要二次选择。
   创建页沿用事件模式：标题取小标题文字，提示词预填跟踪该事件的模板，二者均可修改后按普通频道提交。
   **去掉「查看原文」**：本轮不再提供跳转原文的入口，也不再需要把标题与素材做匹配（用户已明确取消该功能）。

3. **账号头部接入真实数据 + 修复用户名不显示**：用户实机发现「我的」页用户名是空的。账号头部改读后端真实字段（`GET /api/v1/me` 的 `name` / `email` / `tier` / `avatarUrl` / `capabilities`），套餐按服务端实际取值建模（实测有 `admin` / `free` / `ultra`，**无 `pro`**），未知档也原样显示不映射成 ultra，头像用 `avatarUrl`（`null` 时缺省），并支持 `POST /api/v1/me/avatar` 上传。

3b. **账号卡片与个人页**（用户实机反馈）：
   - 账号卡片**加大**（头像与字号放大），并减少卡片上方与顶部栏之间的空白。
   - 套餐标识做成**标签样式**（胶囊/圆角底），按档位配色：`admin` 紫、`ultra` 金、`free` 中性灰。
   - 去掉「我的」页里的「连接信息」入口；改由**点账号卡片进入个人页**承载。
   - 个人页提供：**切换昵称、修改头像（含删除头像）、修改密码、退出登录**。
   - **换绑邮箱入口去掉**：服务端没有换绑邮箱接口，用户也不要求。
   - 后端已就绪（`PATCH /api/v1/me`、`POST /api/v1/me/password`、`DELETE /api/v1/me/avatar`），这三项从「置灰占位」改为**真实可用**；错误按服务端 code 与中文 message 展示。
   - 改密码成功后**不踢回登录页**：实测服务端采用方案 A（其他设备失效、当前 token 保留）。

5. **收藏修复**：当前「我的 → 收藏」只从首页已加载的日报里筛选（`store.briefs`），
   收藏过的日报一旦不在当前加载范围内就凭空消失，空态因此误报。
   改为**收藏页自己按 ID 拉取**：用 `GET /api/v1/briefs/:id` 逐条取回，不依赖首页列表。
   同时补齐：加载中、单条失败可重试、下拉刷新、取消收藏即时移除。

6. **偏好增加风格与主题色**：
   - 风格：**两套**（编辑风 / 简洁风），只改变观感基调，不改信息结构。

- Preferences 增加**亮色 / 暗色 / 跟随系统**三种外观模式；切换后当前页面立即生效并持久化。编辑风/简洁风与主题色继续独立保留。
   - 主题色：提供若干可选强调色，换色后主要操作与强调元素随之变化。
   - 两者都持久化在本机，重启与切换账号后保持。

4. **注册页与登录改造**：按 `api-changes-invite-registration.md` 与 `api-changes-account-and-email.md` 增加邀请码注册（昵称/邮箱/密码/确认密码/邀请码），注册成功直接进 App；登录改为接受邮箱或昵称；两者都消费 `user` 与 `capabilities`。
   - **图形验证（hCaptcha）**：进注册页先调 `GET /api/v1/auth/captcha` 取 `{ enabled, siteKey }`；`enabled` 为真时必须先完成人机验证拿到 token，再随注册提交 `captchaToken`。实测生产已启用，所以这是主流程而非可选分支。
   - **邮箱验证码**：是否必需取决于管理员是否配了 SMTP。客户端按「可能需要」处理：点发送验证码 → `POST /api/v1/auth/email-code`（`purpose: "register"` + captchaToken）→ 拿到后随注册提交 `emailCode`；若返回 `mail_not_configured`(503) 则不提交该字段。
   - **错误必须逐项可读**：`code_too_frequent`(429，带 `retryAfterSeconds`，做倒计时)、`code_hourly_limit`、`captcha_required`/`captcha_failed`、`code_mismatch`/`code_expired`/`code_too_many_attempts`、`mail_not_configured` 等，优先展示服务端中文 `message`。

# 范围

## 目录结构

### 新建

- `ReachNews/Features/Me/AccountDetailView.swift`：账号卡片点进去的个人页，承载切换昵称、修改头像（含删除）、修改密码、退出登录。
- `ReachNews/Features/Auth/RegisterView.swift`：邀请码注册页（昵称、邮箱、密码、确认密码、邀请码），按服务端 code 逐项提示。
- `ReachNews/Domain/UserProfile.swift`：当前用户与能力模型（`name` / `email` / `tier` / `avatarUrl` / `capabilities`）。
- `ReachNewsTests/RegistrationTests.swift`：覆盖注册请求编码、错误码到提示的映射、注册成功直接建立会话。
- `ReachNews/Features/BriefDetail/BriefHeadingActions.swift`：小标题右侧「跟踪」按钮，以及事件预填内容（标题与提示词）的生成。
- `ReachNewsTests/BriefHeadingTests.swift`：覆盖事件预填标题与提示词的生成。
- `ReachNews/State/SavedFeedStore.swift`：收藏页自己的数据源，按 ID 拉取日报并缓存，支持单条重试与刷新。
- `ReachNews/State/AppearanceStore.swift`：风格与主题色的偏好读写，供全局取用。
- `ReachNews/Design/Theme.swift`：两套风格与主题色的 token 定义与解析。
- `ReachNewsTests/SavedFeedTests.swift`：覆盖收藏按 ID 拉取、单条失败隔离、取消收藏后的移除。
- `ReachNewsTests/AppearanceTests.swift`：覆盖风格与主题色的持久化与默认值。

### 修改

- `ReachNews/Features/Me/MeView.swift`：收藏页改为使用 `SavedFeedStore`；偏好页增加风格与主题色选择。
- `ReachNews/Data/APIClient.swift`：新增 `POST /api/v1/register`、`GET /api/v1/me`、`POST /api/v1/me/avatar`、`GET /api/v1/users/:id/avatar`。
- `ReachNews/Data/DTO/DTOs.swift`：登录响应解析新增 `email` / `tier` / `avatarUrl` 与 `capabilities`；新增注册与 me 的 DTO。
- `ReachNews/State/SessionStore.swift`：登录接受邮箱或昵称；新增注册成功后的建会话路径；恢复会话后拉 `/api/v1/me`。
- `ReachNews/State/ProfileStore.swift`：用户名/邮箱/套餐/头像改读真实字段，删除本地占位常量；套餐改 `free` / `ultra` 两档。
- `ReachNews/Features/Me/AccountHeaderView.swift`：卡片加大；套餐改为标签样式并按档位配色；整卡可点进个人页；头像按 `avatarUrl` 加载，`null` 与加载失败都回退缺省头像。
- `ReachNews/Features/Me/MeView.swift`：移除「连接信息」入口，改由账号卡片进入个人页。
- `ReachNews/Design/Components.swift`：新增套餐标签组件（胶囊 + 按 tier 取色）。
- `ReachNews/Features/Connection/ConnectionView.swift`：登录页增加进入注册页的入口。
- `ReachNews/Features/BriefDetail/MarkdownBodyView.swift`：小标题右侧渲染「跟踪」按钮（标题本身不加下划线、不可点）；链接改为下划线 + 外链图标（`arrow.up.forward.app`）。
- `ReachNews/Features/BriefDetail/BriefBodyView.swift`：把「跟踪」回调传下去。
- `ReachNews/Features/BriefDetail/BriefDetailView.swift`：承载「跟踪」跳转到创建页。
- `ReachNews/Features/Channels/ChannelCreateSheet.swift`：支持事件模式入参（标题与提示词预填），普通新建行为不变。
- `ReachNews/Features/Channels/ChannelListView.swift`：创建页的既有调用点保持行为不变。
- `ReachNews/Design/Components.swift`：若链接图标样式需要复用，放在这里。
- `ReachNews/Resources/zh-Hans.lproj/Localizable.strings`、`ReachNews/Resources/en.lproj/Localizable.strings`：新增动作名称、事件提示词模板与相关键，两侧保持对齐。

### 明确不建

- 不做「查看原文」：不提供跳转原文入口，也不再把小标题与素材做标题匹配（用户已取消该功能）。
- 不请求「小标题到素材」的关联数据，不改后端返回结构。
- 不做「事件」这种新的频道类型或新的后端实体；事件仍是一个普通频道，只是创建时预填内容。
- 不改日报列表、频道列表等其它页面（日报详情见第 1、2 条）。
- 不引入 `pro` 档：文档明确它已被取消。
- 不做邮箱验证（服务端明确不验证）。
- **退出登录**：复用既有「我的 → 连接信息」中的退出入口，但接入新会话后必须同时清掉 `/me` 拉取的用户资料、能力状态与头像缓存，回到登录页；不得残留上一个账号的头部信息。
- 注册流程内不提供头像上传（服务端刻意如此）。

# 非目标

- 不改 `android/**`。
- 不改订阅与运行逻辑。
- **API 地址固定**：移除登录页与偏好里的 Base URL 输入，地址固定为 `https://reachapi.niuma.art`。
- 不改正文的 Markdown 解析规则与分块逻辑（只为小标题增加右侧「跟踪」按钮）。
- 不改分页、轮询与错误映射。

# 验收示例

- 正文里的行内链接在纸色底上视觉可辨（有颜色区分或下划线），点击仍由系统浏览器打开其 `url`。
- 正文小标题**不显示下划线、不可点击**，保持普通标题样式；标题右侧显示一个「跟踪」按钮。
- 点击标题右侧的「跟踪」按钮**直接进入频道创建页**，不出现任何弹窗或选择步骤。
- 界面上**不存在**「查看原文」入口，也不再为它做标题与素材的匹配。
- 「跟踪」按钮在任何小标题上都出现（不依赖素材数据），点击后创建页的名称与提示词均已预填。
- 创建页的名称等于该小标题文字，提示词等于跟踪该事件的预填模板。
- 预填的标题与提示词都可被用户直接修改，提交后按普通频道创建。
- 普通入口（频道页的 +）新建频道时，名称与提示词仍为空，不出现任何预填内容或事件模式痕迹。
- 不再有任何标题↔素材匹配逻辑；相关代码与类型应删除，不留下死代码。
- 中文与英文本地化键集完全一致，新增键两侧同时存在，界面无硬编码文案。
- 单元测试覆盖事件预填的标题与提示词生成；不再有匹配相关测试。
- 正文链接不再使用颜色区分：链接文字为正文色，带下划线，并在文字后显示外链图标（SF Symbols `arrow.up.forward.app`）；点击仍由系统浏览器打开。
- 「我的」页冷启动后用户名可见：会话恢复后立即取 `/api/v1/me`，取到前显示占位而不是空行。
- 套餐标识显示服务端 `tier` 原值（实测含 `admin`），客户端与界面均不出现 `pro`，也不把管理员档映射成 ultra。
- `email` 为 `null` 时显示缺省占位，不出现空白行或字面 `null`。
- 头像请求返回 404 `avatar_not_found` 时按「没有头像」显示缺省图形。
- 追问入口、建频道上限按 `capabilities.ask` 与 `capabilities.channelLimit` 决定；`channelLimit` 为 `null` 时不限。
- 头像按 `avatarUrl` 加载；`null` 或加载失败显示缺省头像，不出现空白圆或破图。
- 登录页可进入注册页；注册成功直接进入 App，不再调用登录接口。
- 注册失败按服务端 code 给出逐项提示（邀请码、昵称、邮箱、密码四类），不使用笼统网络错误文案。
- 创建频道超出上限时按 `channel_quota_exceeded` 提示「已达上限」，不当成网络错误。
- 单元测试覆盖注册请求编码与错误码到提示的映射。
- 退出登录后回到登录页，且「我的」页不再残留上一账号的用户名、邮箱、套餐与头像；重新登录另一账号时不显示旧账号信息。
- 收藏一条日报后，即使把首页列表滚动到别处或重进 App，收藏页仍能找到它（不再依赖首页已加载内容）。
- 收藏页按需拉取时显示加载态；单条拉取失败显示可重试的提示，不整页报错。
- 收藏页支持下拉刷新；取消收藏后该项立即从列表移除，全部取消后显示空态。
- 偏好的风格切换在两套之间生效且持久化；主题色切换后强调元素随之变化且持久化。
- 风格与主题色只影响观感，不改变任何信息结构与交互位置。
- 本机用 tree-sitter 静态解析全部 `.swift` 无新增 `ERROR` 节点；CI 结果出来前，构建与测试相关结论记为 `not-run`，不记为通过。


## 用户实机反馈后的 UI 修订

- 退出登录必须有二次确认，确认后才执行退出。
- 登录页：整个登录区域垂直居中；移除「Connect to Reach News」及底部 Enter/keychain 等解释性辅助文案；注册入口「No account yet…」使用下划线样式。
- 小标题后的 follow 按钮改为小铃铛图标；点击后弹出确认弹窗，确认后才进入频道创建页。
- Filter 面板移除「N briefs」这类数量辅助文案。
- Preferences：language/style 不再重复输入控件本身已经表达的提示文字；两套风格视觉差异扩大，主题色选择后当前设置页立即生效。
- 外链图标：每条链接后的图标放在其下划线视觉上方/相邻，不得只在整段末尾显示。
- follow 必须紧跟小标题最后一个文本片段，并允许随标题换行，不得用 HStack 把按钮挤到整块最右侧。

## 用户第五轮实机反馈（统一确认样式与配色）

- **统一确认样式**：所有二次确认都不要系统 `confirmationDialog` / action sheet / 对话气泡形式，统一为**屏幕中央的圆角矩形卡片**，内容为问题文字 + 确认按钮（可带取消）。卡片垂直居中，不能贴顶或偏上。适用范围包括退出登录、小标题 follow 确认，以及任何其它确认入口。
- **登录页品牌区恢复**：登录页顶部重新显示 Reach News 的 logo 图形与「Reach News」字标（此前整块被移除）。仍不恢复「Connect to Reach News」副标题与 Enter/keychain 等解释性辅助文案。
- **小标题溢出**：详情页小标题文字横向溢出容器、戳出边界，需要按容器宽度正常换行；长标题多行时 follow 按钮跟随最后一行。
- **收藏入口缺失**：「我的 → 收藏」列表还在，但界面上没有任何地方可以收藏日报（详情页与列表都没有入口）。需要在日报详情页导航栏提供收藏按钮（已收藏 / 未收藏两态可辨），点击即切换并立即反映到「我的 → 收藏」。
- **暗色模式配色**：暗色下画布 / 纸面 / 卡片 / 分隔线 / 正文 / 次要文字之间对比度不足，组件之间看不清。需要重新给出成对的暗色 token，保证层级可辨、正文与次要文字可读、强调色与状态色在暗底上可见。

## 用户第六轮实机反馈（原生确认框、铃铛位置、收藏确认、风格差异）

- **确认框回到原生**：所有二次确认改用 SwiftUI 原生 `.alert`——屏幕正中、系统圆角、**没有气泡尖角/箭头**。删掉上一轮的自定义卡片，也不再使用会贴边或带箭头的 `confirmationDialog`。
- **铃铛位置**：必须紧贴小标题**最后一个文字**的右侧——单行时跟在这一行文字后面，多行折行时贴最后一行文字之后，不得停留在整块最右侧。并且要有**看得出的按钮外观**（底色或描边），让人知道可以点。
- **收藏按钮**：图标取当前**主题色**，不再是固定中性色；点击时先弹原生确认框（收藏 / 取消收藏），确认后才切换。
- **风格差异**：编辑风与简洁风的差异必须一眼可见——字形（衬线 / 无衬线）、底色与卡片层级、标题字重与字号都要区分开，不能只把底色微调几个色阶。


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
