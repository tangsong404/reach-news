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


## 最新确认：Mine/Discover两栏与完整发现卡

- Mine合并创建与已订阅频道，两栏仅Mine/Discover，订阅者只读权限不变。
- Discover卡接近普通卡大小，统一宽度字号padding，保留名称/方向摘要/发布者/订阅按钮，不显示时间和采集来源，留白适度。
- 发布者须真实API字段；当前已读后端channel DTO未提供，暂隐藏该行并在报告列接口缺口，不猜用户名或显示owner关系为发布者。
- 收藏入口只Saved/收藏，不显示数量。
- 模拟器验证两栏、Mine两类权限、发现完整卡尺寸/无来源、订阅后移入Mine；发布者字段待真实接口。

## 2026-12-01 用户决定与本轮连接器展示提案（待最终确认）

### 已明确的优先决定

- 订阅计划入口使用银行卡 `creditcard`；频道保存 busy 使用既有固定文案。它们是用户决定，覆盖历史 crown/服务端 busy 文案描述，不能再据旧条目判失败或改回。
- 上轮越界代码与测试补丁已全部撤回，本轮不得恢复或顺带修复冷启动资料、收藏失败布局、昵称密码行高等历史问题。
- 本轮仅涉及日报详情、频道新建/编辑/查看订阅的预览、频道列表。用户已撤销最初第4条，首页日报列表及其时间布局不改。
- Discover 排除自己创建的频道；别人的已订阅公开频道不因订阅而消失，按钮变“取消订阅”，原生 alert 确认后才取消。Mine 仍合并创建与订阅，订阅者只读权限不变。
- 频道列表展示标题、描述、触发时间和连接器，移除发布者用户名/头像；覆盖旧“无时间、无来源、显示发布者、订阅后移出Discover”要求。不删除 DTO 中供协议兼容保留的 creator 数据。
- 用户提供日报连接器 API 文档并于本次明确“已部署”，覆盖文档第3行“尚未部署”的旧状态。未进行客户端真实账号接口联调，不将用户部署说明冒充本 Agent 的联调证据。

### 视觉与交互提案

- 共享小圆角方形连接器图标，横向错位重叠、细边界分层，紧凑预览最多露出4个；不画成参考图中的彩色空框。
- 日报详情图标组放在发布时间下方；点击打开原生半屏列表，展示本期全部连接器图标与名称，完成按钮在导航栏。无来源时整组隐藏，不添加解释小字。
- 新建/编辑预览取当前草稿所选连接器并即时更新，查看订阅和列表取频道当前连接器；保留原有来源选择流程与权限。
- 日报详情只用日报自己的 connectors；不可用频道当前 collectorSkillIds/collectorSkills 猜测历史来源。缺字段或空数组兼容为无来源。
- 图标缺失/失败用默认图标；deleted=true 的历史来源不隐藏；历史不可恢复来源名称按接口值（可能是ID）显示，不猜测名称。
- 触发时间用频道既有 schedule 和服务端时区，展示人类可读时间表；无时间表不编造时刻。订阅/取消失败保留原状态并使用既有错误处理，不自动重复有副作用请求。

# Scope

## Source coverage

边界：用户本轮文字与叠放参考图（包括后续取消首页、排除自建决定），以及 `/var/lib/dsh/reach-news/docs/api-changes-brief-connectors.md` 全文的客户端展示契约。后端软删除实现和历史测试报告仅作背景，不授权修改后端/生产数据。下列 C1–C8 是提案条目标签，非已由 Runtime 分配或已验收的 ID。

| 来源条目与位置 | 读取状态 | 需要保留的内容 | Spec 位置 | 提案验收 | 覆盖状态 | 理由或替代关系 |
|---|---|---|---|---|---|---|
| 用户叠放参考图及第1条 | complete | 独立小图标、多图重叠；详情时间附近最多露出4个并可展开 | 本轮连接器展示/图标与详情 | C1、C2 | covered | 具体位置与半屏方式待本轮最终确认 |
| 用户第2条 | complete | 新建/编辑/查看订阅的连接器预览 | 本轮连接器展示/频道预览 | C3 | covered | 草稿即时更新、只读页面不增加写操作 |
| 用户第3条与“自己的不显示” | complete | 列表标题描述/触发时间/连接器、无发布者头像姓名、已订阅保留Discover、取消二次确认、排除自建 | 本轮连接器展示/列表与订阅 | C4、C5 | covered | 覆盖旧卡片无来源/无时间和订阅后移出发现 |
| 用户原第4条与“写错了不用管” | complete | 首页保持原样 | 本轮连接器展示/范围边界 | C8 | superseded | 用户明确取消，不顺带改首页 |
| API文档5–30行 | complete | 日报 connectors=id/name/iconUrl/deleted；按本期来源、不回退频道；null/空/历史ID默认图；deleted仍显示 | 本轮连接器展示/日报契约 | C2、C6 | covered | 用户提供完整客户端契约 |
| API文档32–40行 | complete | 日报列表/频道日报/单条/cursor均携带；保持权限、分页、正文；无秘密字段 | 本轮连接器展示/日报契约 | C6、C8 | covered | 解析层统一兼容，不扩大首页展示范围 |
| API文档42–46行 | complete | 软删除保留历史可读图标，已删不重新选用/执行；后端终止与同名导入规则 | 本轮连接器展示/历史来源 | C7 | background | 客户端保留历史展示；不实现删除/执行/导入管理，不改后端 |
| API文档48–52行 | complete | 后端测试结果为历史证据；图标不存历次版本、URL需正常刷新 | 本轮连接器展示/图标 | C7 | covered | 不把后端测试当客户端通过，不将?v当永久不可变资源 |
| API文档3行与用户“已部署” | complete | 用户确认已部署；真实联调仍需实际执行结果 | 本轮连接器展示/验证 | C8 | superseded | 文档旧部署状态被用户明确更新 |

### 本轮提案验收（未批准、未执行）

- C1：1/2/4/超过4个来源时图标独立、错位叠放、不溢出；紧凑位置最多露出4个，亮暗/动态文字大小可用。
- C2：日报详情发布时间下方展示本期来源，点击展开全部图标名称；空/缺字段隐藏、换频道配置不改变日报来源、已删历史来源仍展示。
- C3：新建/编辑所选来源即时反映到预览；订阅详情只读预览正确；保持原选择器与权限。
- C4：Mine/Discover卡显示标题描述、schedule触发时间与连接器，均不显示发布者用户名头像；保留原主动作和紧凑密度。
- C5：Discover排除自建、已订阅仍留在发现；取消有原生确认，取消确认框不发请求，确认成功更新Mine与Discover，失败保留状态。
- C6：日报各解码入口和cursor携带本期connectors；缺/null/空兼容、按稳定ID去重、不从频道回填；图标请求沿公开无Bearer边界。
- C7：图标null/404/损坏默认；deleted不隐藏历史；旧未知历史ID保留；图标URL刷新而不承诺历史版本快照。
- C8：首页、银行卡入口、busy固定文案、账号/收藏/行高、Android与后端不改；记录实际单测/UI/构建与截图，未执行或真实联调缺失不算通过。

最终确认前不写项目实现；本轮为共享数据模型与共享展示组件的紧密相关修改，保持单一需求，不创建并行子change或新worktree。

## 2026-12-01 IPA 试用后的新修订（待确认，尚未实施）

- 用户反馈图标过大；提案将紧凑叠放图标的外框从32pt缩为22pt，保留最多4个、叠放层次与详情44pt可点区域，展开列表图标相应缩小。
- 用户改变决定：Discover不再展示已订阅内容，已订阅仍在Mine，卡片动作是Unsubscribe/取消订阅，继续原生二次确认；Discover仍排除自建。
- 编辑页不再在内容表单显示enable/disable channel；入口移到右上角与删除同一菜单。新建页保留启用控件，移到表单最底下（不是底部固定大按钮）。
- Mine自建频道的启用/关闭按钮放卡片右下，与Subscribe/Unsubscribe同一操作位置，不再放标题行右侧。
- 用户纠正：Discover没有启用/关闭的用户操作概念，不按enabled排序，保持后端顺序；只显示未订阅的他人公开频道。
- Mine只把自建且enabled=false的频道稳定置底，其余（启用自建和订阅频道）保持原相对顺序；订阅频道不因后端enabled值参与停用分组，也不给启停权限。
- 编辑页菜单启用/关闭立即单独提交enabled，保留其它未保存草稿、不顺带提交字段，失败恢复状态并保留原busy固定文案。
- 本轮依旧不改首页、银行卡入口、busy固定文案、后端或此前撤回功能。
- 用户在Build中补充连接器图标缓存：完整URL（含?v与origin）键控，复用已验证SVG与并发请求；共享公开HTTP磁盘缓存正常重验证（ETag/Cache-Control），不绑定账号、不带Bearer/Cookie。缓存不是历史图标版本仓库；404/非法响应清除对应缓存并显示默认图，短暂网络失败可保留已验证的缓存图。

### 本次修订验收

- D1：共享图标紧凑外框22pt，叠放最多4个，详情点击区域仍至少44pt；浅暗真实截图无大图占位或遮挡。
- D2：Discover只含未订阅他人公开频道，无启停按钮/按enabled排序；订阅成功移入Mine并从Discover隐藏。
- D3：Mine订阅卡右下Unsubscribe，原生确认取消不发请求、确认成功移除Mine并恢复Discover；失败保持关系与卡片。
- D4：自建卡右下启用/关闭动作，标题行不再有开关；自建未启用稳定置底，其余原相对顺序不改，订阅频道不参与停用分组。
- D5：编辑表单无启用行，菜单与删除同处且启停立即单独提交；未保存的名称/描述等不提交也不丢失，失败/忙碌提示沿用原决策。
- D6：新建启用控件位于全部表单字段后最底部、不固定通栏，禁用草稿和有效来源校验保持。
- D7：不改本期日报连接器契约、首页、银行卡入口、busy固定文案、后端与其他撤回功能；获取本轮真实CI/截图/IPA，未执行与取消如实记录。

# Open questions

无未决项。Q1用户选择立即生效；Q2用户明确Discover不做启用排序，已纠正为只置底Mine自建停用项。完整修订已确认并进入Build。

## 2026-12-02 视觉收紧与个人卡片修订（待最终确认）

用户原意：图标仍过大，频道卡片“空的太空、挤的太挤”；Pro字样颜色淡一点、圆角一点，标签重新放邮箱下方，个人卡片最右补一个右箭头。

- E1：紧凑连接器图标外框由22pt进一步缩到16pt，最多4个错位叠放；图标缓存与历史来源语义不变，日报详情图标入口仍保留至少44pt点击区。展开列表按小图标搭配名称，不放大成大方块。
- E2：Mine与Discover频道卡采用一致的标题、描述、底部元信息层级；时间与小图标合并为紧凑元信息区，操作仍在右下。去掉时间与图标各占一整行造成的空洞；统一内边距/纵向间距，按实际内容自然高度，不加大minHeight。长标题、长描述、多个状态/标签与AX大字可自然换行，避免挤压按钮、水平溢出和大块空白。仍显示既有必要状态，不删除运行失败提示，不删业务字段。
- E3：个人卡片保持头像在左；用户名、邮箱、Pro标签纵向左对齐，Pro位于邮箱下方；最右独立chevron.right，整卡可点与命中区域不变。长邮箱正常截断/适配，不挤出标签或箭头。
- E4：Pro采用更淡、克制的金色文字与浅底，边框弱化、圆角增加；亮暗均可辨，不变tier原值或权限。不顺带重新设计admin/free或头像大小、账号字段与账号操作。
- E5：Discover仍隐藏已订阅/自建且无启停排序；Mine订阅右下取消需原生确认，自建右下启停、仅自建停用置底；编辑菜单即时启停保留草稿、新建最底启用全部保留。首页、银行卡计划入口、busy固定文案、后端与撤回功能不改。实际查看短/长内容、多个图标、亮暗/AX以及个人卡片截图后交付新IPA；旧CI不冒充本候选验证。

本轮为同一视觉主题的相关小改，不新建change/worktree。用户文字已完整处理，16pt与元信息区组合已确认，沿原Build134实施。

## 2026-12-02 日报来源链接与频道查看修订（待最终确认）

本轮完整覆盖用户五点，不修改后端或生产数据，不猜测连接器归属。已只读核对后端 `buildSectionsFromItems` 明确在 sections 输出 connectorId 与条目 itemIds；素材读取端点按brief/run与用户可见性校验，返回title/url。客户端当前忽略connectorId，需新增可空解析并保留兼容。

- F1：收紧日报详情日期→连接器图标及图标→正文的可见留白；日期与图标放同一紧凑元信息组，图标入口仍保留可用触控区域，不挤压正文、不改16pt图标尺寸和缓存。不通过减掉点击范围来伪装间距改善。
- F2：连接器半屏列表每行可点，在该行下方展开该连接器对应的本期素材链接（标题+域名），再点收起；同一时刻展开一个。通过sections.connectorId严格匹配连接器稳定ID，按itemIds去重按出现顺序读取当前brief下素材；不是匹配来源名、URL域名或频道当前配置。只列该日报引用素材，不扫描其他run、不恢复整页sections分组渲染。用户Build中更新：连接器展开链接用原生SFSafariViewController在App内打开合法http(s) URL；不携带API Bearer，正文其它链接仍沿用原行为。加载、无归属/空来源、逐项失败可重试明确显示；无归属的旧数据不乱归类，不把采集器列表本身当已知链接。
- F3：仅Pro标签减小纵向padding/高度做成更扁小标签，继续淡金色、圆角、位于邮箱下和右箭头；不改用户名邮箱头像布局与tier权限，不顺带改admin/free。
- F4：频道列表、创建/编辑时间表、订阅/发现频道详情等频道时间表周标签统一简短的Mon/Tue/Wed/Thu/Fri/Sat/Sun（用户明确不要句点），去掉每周全拼包装，保留时间与时区语义、星期顺序和原写入值；本轮不改首页日报日期或相对时间，整周仍可用既有“每天/Every day”短文案。
- F5：Discover未订阅他人公开频道卡片可点击进入只读频道详情，右上直接Subscribe/订阅；不出现编辑/删除/启停等创建者操作，不因未订阅虚显已订阅。订阅成功同步Mine并从Discover隐藏，查看页仍可返回，失败显示真实原因并保持原状态，不重复写请求。已订阅频道详情保留既有取消确认/fork等权限行为。
- F6：保留Discover排自建且无enabled排序、Mine自建停用置底/右下启停、编辑菜单即时启停保留草稿、新建底部启用、16pt图标缓存、首页/银行卡入口/busy固定文案。验收按真实DTO归属/去重/历史兼容/加载与失败、只读详情和直接订阅、间距与扁Pro截图、星期缩写；继续CI和校验IPA，不把旧包或旧CI当本候选通过。

本轮完整范围已获用户确认（星期无句点）；沿原Run Build139实施，内嵌浏览器为用户Build补充。

## 2026-12-02 他人频道连接器查看与紧凑列表（待最终确认）

- G1：Discover列表及从该列表进入的未订阅频道详情不显示频道颜色圆点；订阅成功后在Mine和已订阅详情恢复正常颜色区分，不取消既有订阅配色。
- G2：无论已订阅或未订阅，他人频道详情的连接器预览均可点击打开只读连接器列表，列出当前频道实际绑定连接器图标和名称（含缺失图标默认显示）；无选择框、编辑、增删、启停或绑定操作。此处不是日报，不展示本期素材链接，也不猜测连接器包内脚本/配置；空配置给必要空态。保留订阅者频道只读边界。
- G3：仅Pro标签圆角由7降至4pt，纵向padding归零、小字13降12pt让标签更扁；保留淡金色、邮箱下方与卡片右箭头、Dynamic Type自然增高，不固定高度裁字，不动admin/free或权限。
- G4：日报正文实际链接统一复用原生SFSafariViewController内嵌打开http(s)，与来源展开链接一致；不注入API凭证，关闭浏览器回到原阅读位置，不改链接正文色/下划线/图标样式或正文解析，不改其他页面的链接行为。覆盖旧“正文系统外部浏览器”决定。
- G5：日报连接器展开列表采用plain列表与显式行insets，去掉系统分组卡额外空白和每行双重padding，普通连接器标题行约44pt总高（不是44pt内容再叠系统padding）；标题与展开链接间距收紧，图标保持小尺寸。链接标题/域名保留可读，长名称/AX允许行高增长，不裁字、不删失败重试/历史归属逻辑。频道只读连接器列表共用相同紧凑视觉，但没有展开箭头伪装可编辑或有日报链接。
- G6：保留已确认Discover过滤/直接订阅、Mine按钮与排序、编辑菜单即时启停保留草稿、新建底部启用、无句点星期、16pt图标缓存及首页/银行卡/busy/后端边界。核对普通/长文/亮暗/AX、正文内嵌浏览器、订阅前后连接器只读查看与圈点变化实际测试和截图后交付新IPA；不合并/归档。

本轮G1–G6已明确确认，沿原Run Build144实施。用户第2条“具体包含哪些”按展示该频道绑定连接器清单（图标/名称）解释，不扩展为展示连接器包/内部配置。

### Build144 用户明确补充：频道详情与新建一致

频道详情（他人已订阅与未订阅）连接器区域与新建页同构：上方SelectorRow显示1–2个实际绑定名称，超过2个显示本地化数量摘要，下方独立16pt图标组；空配置显示“暂未配置连接器”，不暗示可选择。摘要行点开只读清单，不提供编辑。保留稳定ID去重、缺失名字回退ID与默认图。仅修正详情区域，不改新建选择器、列表卡片、订阅权限及其它已定行为；沿当前Build回报，不初始化新需求。

## 2026-12-03 私人异步Ask客户端（待Shape确认）

原始请求：用户提供 `/var/lib/dsh/reach-news/docs/ask-backend-api.md` 与 `/var/lib/dsh/reach-news/docs/ask-ui-design.md` 并要求“推进”。用户已选择“沿用当前目录和分支”，故本次沿原Run修订Ask模块，不创建另一需求所有者/分支/worktree，原非Ask成果及批准保留。实现基线bf630ba，不合并/归档/改后端或生产数据。

完整客户端提案见 `docs/ask-client-plan.md`，本brief和完整Spec为正式批准依据，计划文档只是阅读视图。当前旧Ask的单answer/确定性回复/共享历史/整轮发送锁/空加号等由新契约替换；不能按历史Spec恢复旧占位。用户2026-12-03已明确确认新接口已部署，覆盖来源文档旧部署状态；这不等于客户端真实联调已通过，不擅自部署。

### Scope与目录结构（Ask增量）

新增Ask领域/DTO/API/SSE、私人会话Store及活动/确认/文件子视图和单测；重构AskView与DetailStores旧Ask区、AppEnvironment入口、双语strings与UI fixture。预计路径详见计划§3，均位于ReachNews/Ask相关层与测试，不改首页、银行卡、busy固定文案、频道启停/排序/来源预览、账号或后端；基于新API的安全失权清理允许更新Ask关联导航，不扩大其他业务行为。

### Source coverage（本轮完整覆盖边界）

两份指定文档全文均已读取：API231行、UI387行。UI§14外链仅为设计参考背景，不是要求照搬或继续抓取外部网站。源正文中后端部署/工具实现是依赖边界，不授权客户端Agent部署或执行。K1–K16为本轮提案验收标签（待Runtime绑定，非已通过ID）；Spec位置统一为完整目标Spec“私人异步Ask 2026-12-03”相应小节。

| 来源条目与位置 | 读取 | 需要保留的内容与例外 | Spec小节 | 提案验收 | 覆盖 | 分类/替代关系 |
|---|---|---|---|---|---|---|
| API§1 L5–17 | complete | 私人单篇持久会话/FIFO后台、事件非token；文件与先提案后写；搜索未配置/无连接器执行/无上传语音远控/非实时steering | 会话/观察/边界 | K1 K4 K6 K14 | covered | API实际能力优于UI愿景，部署状态由用户最新确认覆盖 |
| API§2 L19–25 | complete | 不读迁移旧无作者历史；新实体分离；mobile Bearer当前主体，逐次live权限，旧共享内容不能fallback | 会话/权限 | K1 K7 | covered | 覆盖原确定性共享Ask |
| API§3 L27–58 | complete | GET惰性会话不创建模型；snapshot六数组/独立cursor/hasMore/limit100；首批升序须读完，items仅alias不用作旧页 | 快照 | K1 K2 | covered | 字段与示例均按新schema |
| API§4 L60–85 | complete | POST message+稳定requestId202、reused幂等/冲突409/queue_full429/20队列；20000文本/128ID、运行并发由后端管，不把接受当answer | 发送 | K3 K4 | covered | 不保留旧201 answer消费 |
| API§5 L87–118 | complete | snapshot/events/SSE Bearer，after优先LastEventID；持久id可跳、完整助手消息、activity/proposal/artifact局部事件；25秒EOF正常重连、撤权遮蔽、关流不取消 | 观察 | K2 K5 K7 | covered | 不能所有payload硬解完整实体；状态变化补快照 |
| API§6 L120–130 | complete | queued取消/running请求停止至cancelled；旧提案失效、已批准不回滚；interrupted不重放，执行预算是服务端边界 | 停止 | K6 K10 K11 | covered | 无bulk取消暗示/自动重试未知工作 |
| API§7表 L132–146 | complete | get_brief/read_item只本篇；private文件read/write/list/present；搜索不可用；propose_action不直接业务写；无连接器包/脚本/Shell等 | 权限/边界 | K8 K13 K14 | covered | 客户端仅展示安全实际活动，不重造工具执行器 |
| API§7 L148 | complete | 相对路径/无符号链接/2MiB/20MiB/300文件、内部.artifacts隔离是后端约束；客户端不暴露路径、不声称可识别用户所有秘密 | 文件/边界 | K7 K12 K14 | covered | 不让客户端接触来源凭证或原生产目录 |
| API§8七operation L150–170 | complete | create/edit/delete/subscribe/unsubscribe/follow.create/follow.cancel正确语义；private+disabled默认显式呈现；enabled来源时间、不可设置userId/published/tier/legacyID | 确认 | K9 K10 | covered | 不混取消跟踪/删除/撤订，不补隐藏授权值 |
| API§8 preview L172–194 | complete | 固定target/before/after/changes/sources/enabled/schedule/timeZone/quota/warnings；新id批准result才有，不动态重算、不泄漏他人配置 | 确认 | K9 K11 | covered | 实际缺creator/public不能猜，联调核对项 |
| API§8 decision L196–206 | complete | 仅用户HTTP approve/reject；15min状态/当前权限版本来源时区配额busy重验、重复返回原结果；当前源撤订成功后404需先记成功再遮蔽 | 确认/权限 | K7 K10 K11 | covered | 自然语言不授权、未知先核对、不重复发普通channel写 |
| API§9 L208–214 | complete | 固定artifact ID授权下载、text/plain即使HTML、nosniff/no-store/CSP、快照不变、无宿主路径/任意文件 | 文件 | K12 | covered | 客户端取鉴权bytes后纯文本与系统导出 |
| API§10 L216–225 | complete | 401/404/400/409/429真原因，执行失败持久状态、不模板假答案；旧POST201占位与共享历史绝不fallback | 错误/权限 | K1 K3 K7 K16 | covered | fail-closed，不把新协议不兼容装通过 |
| API§11 L227–231及用户部署确认 | complete | 来源旧未部署状态由用户“新接口已部署”覆盖；隔离桩测试仍非客户端/生产验收，需协议联动核验 | 交付 | K16 | covered | 部署状态superseded，实际联调与合法身份仍需真实证据，不改后端 |
| UI§1/§1.1 L9–36 | complete | 聊天优先、每用户×具体brief、后台可发、先确认、无连接器凭证/实时查询、follow历史保留、参考仅层级非复刻 | 会话/聊天/边界 | K1 K4 K9 K14 | covered | 组件建议可按项目约定落地 |
| UI§2 L38–59 | complete | 七项首版范围；排除吉祥物/人格模型/上传语音生成/跨日报主聊/公开分享远控/新事件模型市场；不做可点空壳 | 边界 | K8 K12 K13 K14 | covered | 部分概念引用/选项无API时不造字段 |
| UI§3 L61–82 | complete | 消息/活动/确认分离，日报→对话→工作面板三页，活动完成不代表业务成功 | 聊天/工作面板 | K8 K10 | covered | 线框表达层级非尺寸要求 |
| UI§4.1 L84–96 | complete | Ask导航+日报标题/历史图标，短真实工作状态/待确认入口，长标题不挤返回/操作 | 聊天 | K8 K15 | covered | 无新Bot品牌 |
| UI§4.2 L98–108 | complete | 角色对齐/阅读优先/实际完整消息，发送状态非模型发言；无token/思维链/长JSON，内容按execution关联 | 聊天/观察 | K4 K8 K13 K15 | covered | 多阶段助手/结构化parts按实际API，不伪造 |
| UI§4.3–4.4 L110–129 | complete | 多行持续输入、持久接收才清对应草稿；独立Send/Stop、无空附件语音，工作中排队不冒充steering、关键词不授权 | 发送/停止 | K3 K4 K6 K14 | covered | FIFO优先于概念转向 |
| UI§4.5 L131–137 | complete | 在底才跟随、上读新消息提示，初始最近/更早保锚、返回不cancel，失权遮蔽 | 聊天/权限 | K5 K7 K15 | covered | 后端无before则本地分段，先分页完整读入 |
| UI§5.1–5.2 L139–160 | complete | 近全高sheet活动/待确认/文件；真可读活动状态与按需安全详情，无日志工程字段默认；例子不是实际工具保证 | 工作面板 | K8 K14 K15 | covered | 不从tool名推断新查证结果 |
| UI§5.3 L162–168 | complete | pending/历史决定、准确影响限制、approve/reject共用ID、无始终允许、计数有效 | 确认 | K9 K10 | covered | 不造第二份授权 |
| UI§5.4 L170–176 | complete | 注册文件的名型大小时间/不可用，授权preview/download快照版本，非所有工作文件/非共享run目录 | 文件 | K12 | covered | 无公开文件分享 |
| UI§6.1 L178–194 | complete | 七操作各显示实际目标/前后diff/连接器时间配额/历史保留；source撤订失权警告/创建默认显式 | 确认 | K9 K11 | covered | creator/public缺字段列联调缺口不补猜 |
| UI§6.2 L196–211 | complete | 单卡提交锁/旧卡15min失效/重复幂等/真result/未知核对/参数变重新确认，执行中完成为UI派生不冒充后端enum | 确认 | K10 K11 | covered | approved不等于业务已成功 |
| UI§7.1–7.2 L213–226 | complete | 本篇上下文不粘全文、不谎称读全；真实引用/来源区分、失败不捏造，安全URL不执行HTML | 引用 | K13 K15 | covered | 结构化citation协议未给，真实Markdown+本篇入口；URL沿最新App内嵌Safari |
| UI§7.3–7.4 L228–240 | complete | 历史brief来源非频道当前；已删可留历史不可执行，无来源凭据；搜索未配置明确不禁整聊/不替换工具 | 边界/引用 | K13 K14 | covered | 不恢复连接器工具 |
| UI§8 L242–283 | complete | 线框消息前置、状态面板、Send/Stop并存/关联同提案，按现有视觉不照搬品牌尺寸 | 聊天/工作面板 | K8 K15 | covered | 示例文字非伪造助手自然语言 |
| UI§9 L285–303 | complete | 发送失败/未知、排队/待问/确认/断线恢复/停止真状态/已完成保留/失权、搜索不可用，内容边界fail-closed | 错误/权限 | K3 K5 K6 K7 K10 K14 | covered | 不猜旧问题options协议，不自动业务写 |
| UI§10 L305–335 | complete | 独立实体+恢复/幂等/确认与附件接口，避免重复/模型文本成功/自然语言授权/缓存权限/原始tool渲染 | 快照/观察/确认 | K2 K5 K7 K10 K12 | covered | 概念字段服从API实际；缺schema查源码不问用户猜 |
| UI§11 L337–343 | complete | 旧共享作者不可确定、无迁移fallback；新实体按用户日报隔离，旧answer/全量cited不是新证据 | 会话/引用 | K1 K13 | superseded | 旧Ask占位Spec相冲突部分由本轮替代 |
| UI§12 L345–352 | complete | 现有视觉/亮暗/系统字号/安全区/44pt/非仅颜色、复制/可读链接、状态读屏节流/真错误 | 聊天/验证 | K15 K16 | covered | 遵循原生alert/无底部通栏/克制文案 |
| UI§13 L354–376 | complete | 聊天持续输入/三层面板/确认一致/键盘AX/返回/滚动；用户日报隔离/写先确认/权限旧卡停止/真文件证据无秘密 | 验证 | K1–K16 | covered | 测试矩阵覆盖，不因清单勾选伪称通过 |
| UI§14 L378–387 | complete | 第三方截图仅参考形态，未登录实测、不采用长期全局主聊/品牌/技术承诺 | 边界 | — | background | 不需抓外链才能实施本客户端约定 |

### Ask正式目标与提案验收

- K1：当前用户×brief私人会话恢复/新篇隔离，首次GET不启动模型；旧共享历史和201 answer零fallback。
- K2：六独立游标/hasMore全分页、消息seq及实体ID幂等，状态更新不能只靠rowid追加游标，未知字段/事件兼容。
- K3：稳定requestId+message、202仅接收；同key重用/409/429、未知先快照核对同key安全重试，新草稿不被旧请求清/回填覆盖。
- K4：running继续发送、FIFO排队、重入初始问题不重发，无伪助手/字流/实时steering。
- K5：持久SSE增量parser/重连after/25秒EOF/后台/JSON新协议降级、局部event+快照水位保护、不重发业务请求。
- K6：停止仅当前running、queued逐项可取消；等待cancelled、旧提案失效，已批准不回滚/interrupted不自动重放。
- K7：401/404/access.revoked/换账号的内容遮蔽、旧异步失效、面板/下载/临时预览清理，服务端权限权威。
- K8：顶部日报+历史图标/短状态、活动/待确认/文件原生面板及按需安全详情，无原始参数日志/思维链。
- K9：七业务类型固定preview准确目标/变更/来源/时间时区/配额/风险，缺字段不造，不混跟踪/订阅/删除。
- K10：共用proposalID、原生alert后HTTP decision、单卡去重锁/15min过期/拒绝失效/旧版本/busy；真result判断，未知先核对。
- K11：批准当前源撤订/删除200后404按已成功+失权处理不重发，确认提交不锁聊天输入。
- K12：registered artifact受控Bearer下载纯文本/HTML不执行、安全文件名与2MiB、身份与权限隔离、快照不变/单文件缺失不误全会话撤权。
- K13：真实消息Markdown/安全URL原生Safari、本篇历史来源独立入口；不将旧全素材集合当每条回答引用，不虚构Citation/问题options，关联文件提案用executionID。
- K14：搜索未配置明确不可用但不禁整场Ask；无connector包/脚本/执行/凭据/上传语音模型选择空壳。
- K15：现有视觉、可复制、亮暗/AX/44pt/ReduceMotion/键盘；初始最近/上读保锚/底部才自动跟随/新消息入口。
- K16：隔离协议/权限/幂等/SSE/审批文件与UI实际测试、截图和CI；未部署/联调未做如实保留，原非Ask业务不改。

### Open questions（Ask）

- Q1已解决：用户确认“新接口已部署”。沿新API开发与验证；真实联调未执行前仍不称通过，不兼容旧共享占位。
- 用户后续明确选择“先交付客户端，真实联调明确未做”：本轮完成客户端隔离协议/权限/UI测试、真实截图和IPA校验交付即可；不把线上双用户/SSE/业务审批未联调视作已通过，也不以测试凭证阻塞已授权客户端交付。不新增真实业务修改、生产数据或后端部署授权。
- API尚无结构化消息Citation/交互选项、订阅preview创建者/公开状态；本版方案只按实际API呈现、明确缺口；若这些必须首版完整上线需后端补字段，不能假数据代替。

方案暂按“Stop只停止当前running，排队任务逐项取消”；Ask链接复用现有原生内嵌Safari、所有确认遵循原生alert，不新增每次文件读写的确认。当前模块紧密共享API/状态/导航，单一顺序Build，不拆并行Child；用户已明确确认，沿原Run Build149实施。

## 2026-12-03 用户纠正：Ask会话优先呈现（R1–R6，待修订确认）

用户五点原意：不需要工作面板，待确认直接发到会话并点按钮；双方用气泡，长段分多个气泡；动态三点在最新用户消息下面不在顶部；工具调用在原三点位置语义化说明正在做什么；新建频道隐藏底部导航栏。沿原目录分支Run，不新建需求、不改后端。

- R1：移除Ask工作面板及其顶部入口/三分段。按executionId把待确认、文件结果和执行状态直接关联到会话用户消息之后，重进可恢复、同proposalID只有一份。提案在会话卡直接显示摘要与确认/拒绝按钮，可点开固定完整diff详情；批准/拒绝仍原生alert及后端HTTP decision、保留过期/失效/提交去重/撤权。附件在相应会话位置直接点预览/导出；排队取消与失败/停止状态也在对应消息处，无面板替代入口。覆盖来源UI§3/4.1/5和K8的旧面板承载、K6面板排队取消，能力不删除。
- R2：双方真实消息均以气泡展示，用户右、助手左；助手长回复按Markdown自然段/完整内容块拆成多个稳定子气泡，不修改后端消息ID/seq/text、不伪造多次模型发言，不模拟逐字打印或定时假回复。保留代码块/列表/链接的结构完整；长单段按完整句子适度分组，代码块不硬切。原文复制/安全链接、AX自然增高不裁字。
- R3：与最新用户消息相邻的回复位置显示一组三个动态点；只在真实queued/running而无工具活动时作为等待/正在回复占位，终态消失，不因本地动画伪造助手内容。较早尚未完成执行只保留必要内联状态/取消，不能把后发排队消息暗示已被正在运行任务消费。Reduce Motion用静态三点并可读状态，不无限播报。
- R4：有真实running工具活动时，在原三点同一回复位置替换/伴随简短用户语义，例如读取本篇日报/查阅归档资料/整理文件/准备确认请求；由真实活动状态和工具名白名单映射，不展示原始工具参数/日志/内部思维链、未知工具不猜内容、搜索未配置不写成正在真实查网。完成后恢复等待/显示回复，失败如实。顶部仅保留日报关联/来源，不重复显示处理中或待确认计数。
- R5：新建频道所有入口（频道+、日报跟踪）都隐藏底部标签栏，返回一级页恢复；不改变创建字段/提交/来源/启用草稿行为。
- R6：保留K1–K16除本轮明确替代的承载/气泡/状态位置，尤其私人隔离/新协议/幂等/事件恢复/停止/批准权限/文件安全；无真实联调按用户已接受边界、无后端部署/生产写/merge/归档。用新UI回归和实际亮暗/长文/AX截图验证无工作面板、气泡拆分、三点与工具同位、行内审批及文件、新建无tabBar后交付新IPA。旧dd24b37五项CI不套新候选。

预计修改AskView/AskWorkPanel拆出可复用审批详情与文件预览、增加纯展示bubble splitter与内联状态/卡组件、新建页tabBar修饰、双语及Store/UI测试；不改后端协议和非本轮页面。单一紧密关联Build，不拆Child。用户已确认R1–R6，沿原Run Build154实施。

## 2026-12-03 审批闭环交接与顶部头像（V1–V4，待确认）

用户明确要求：需要后端修改的内容写文档；顶部栏Ask文字改为智能体动画头像，参考Muse的产品形态，正式动画稍后由用户提供，现阶段任意占位。

- V1：交付docs/ask-approval-backend-handoff.md后端交接文档，明确本地已读源码现状、授权等待/恢复工具上下文、同意拒绝持久化/幂等/权限校验、避免提案后重复长解释、接口状态事件/快照及验收矩阵。示例为建议新契约，不冒充已实现。不改后端源码、不部署、不操作生产数据。
- V2：Ask导航栏principal位置用约32pt原生动画头像占位替换Ask文字，无新品牌/不复制Muse角色；本地中性圆形小脸/柔和形变或呼吸动画，独立可替换组件，后续用户提供动画再换素材。不用图像生成/远程素材，不增加点击空壳或工作面板。
- V3：动画仅装饰占位不宣称模型在工作；减少动态效果、App非active或组件离屏时静止/暂停，VoiceOver只读一次本地化“智能体”，无逐帧公告；保留导航返回、消息下真实三点/工具状态、气泡及无底栏新建。
- V4：补顶部Ask文字消失/头像存在的实际UI与亮暗/AX检查，验证后交付新候选IPA。审批简洁摘要/等待模型闭环是后续后端升级配套，不在当前旧契约上自动发普通“同意”或假装已完成新协议。后端文档先交付，头像确认后沿原Run Build，不merge/归档/改权限。

本轮目录：docs/ask-approval-backend-handoff.md，新增Features/Ask/AskAgentAvatar.swift，修改AskView导航principal与本地化、相关UI测试；审批API/Store不动。旧R1详情页被用户否定，后续去除与后端闭环一起安排，不能把旧字段表当新目标。

## Approval v2正式接入（2026-12-03，P1–P8待确认）

用户提供三份正式来源：后端docs/ask-approval-v2-api.md（200行）、ask-approval-v2.schema.json（2682行）、fixtures/ask-approval-v2.json（5178行）。目标是按正式v2契约完成之前用户要求的简洁审批与模型授权继续闭环；旧handoff只作历史建议，不覆盖正式字段。本轮仅客户端，不改后端、生产、部署或真实模型。文档明确v2尚未部署、production3ae16e0仍v1，上一轮用户“Ask已部署”不能套到v2。

### Scope（v2）

阅读方案docs/ask-approval-v2-client-plan.md；完整目标Spec新增Approval v2 P1–P8。预计改Domain/AskConversation.swift，Data/AskAPIClient.swift，State/AskConversationStore.swift/AskPendingJournal.swift，Features/Ask/AskInlineContent.swift/AskView.swift、移除旧AskProposalDetail、双语和测试资源/fixture/UI；头像占位、气泡拆分、无底栏新建与其他业务不动。单Run顺序实现，不拆Child，避免共享API/状态/导航多写者。

### 提案验收（P1–P8，后续Runtime身份不由Agent伪造）

- P1：protocolVersion2+approvalContinuation gate；v1保留普通私人文本，但新版审批不可用，不走旧200 approval fallback、无共享history/201假回复、无mobile后台prompt编辑；仅离线接入，生产/部署不授权。
- P2：完整DTO/nullable、waiting_approval与kind=approval_decision、toolCallId/summary/effects/warnings/version/actionStatus及工具result envelope正确；legacy只历史展示不授权；MinimalReceipt独立安全类型，不覆盖完整Proposal。
- P3：移除查看变更/独立整页diff，正常紧凑摘要气泡+轻量同意拒绝+实际完整effects/warnings；长prompt/tone新值/清空语义不截断，原生必要确认，202不显示业务成功，终态分开。
- P4：稳定决定UUID+expectedVersion/body-header一致并安全持久化；超时先核对不换key，赢家决定/nullable终态回执/错误码真实；冻结旧receipt不能回退新版本，后端决定消息ID/seq去重一条，无本地假“同意”。
- P5：waiting停三点但可停止，queued恢复不假running；waitingRequestId残留不误判；决定消息挂原execution且审批卡只一次、恢复状态归属正确；后续普通消息排队不越权/不实时steering、不客户端截长回复伪暂停。
- P6：六游标全量校正/事件完整与partial正确、Proposal.version有序、action_started临时状态与重连权威区分；无id revoke独立、失权末尾事件不可依赖，正常EOF/后台不重POST。
- P7：决定前最小身份绑定恢复句柄；撤权先清消息/卡片/文件并取消，专用receipt只查最小结果，不恢复私有读权限/不继续模型；源失权真实成功/未知待核对不重放，换账号旧receipt不回填。
- P8：三份来源完整覆盖、13独立fixture/59事件和负例、分页/冻结回执/权限/停止/UI/截图/IPA真实验证；Schema权限边界和validator版本如实，后端测试与合成样例非部署证据；v2生产未调用、真实联调另行授权，不merge归档。

### Source coverage：API（完整200行已读）

Spec列均指完整目标Spec“Approval v2客户端”P小节。背景/服务端实现约束仍作为客户端依赖保留，不让客户端重造权限引擎。Schema与fixture按后续表逐定义/逐case覆盖。

| 来源条目/位置 | 读取 | 保留要求 | Spec | 验收 | 状态 | 分类/替代 |
|---|---|---|---|---|---|---|
| API开头L1–3 | complete | v2本地未部署、production仍v1；无deploy/生产/真实模型授权，fixture非观测 | P1/P8 | P1 P8 | covered | 替代旧v1已部署推断，不禁离线开发 |
| API§1 L5–12 | complete | 2020-12完整Schema/本地refs；DTO完整/minimal独立；required nullable；结构非授权；旧handoff非实际实现 | P2/P8 | P2 P8 | covered | 定义/代码链接实现参考只读 |
| API§2 L14–26 | complete | v2 capability gate；Bearer本人私有brief、legacy toolCallId不可批；15min/server状态，waiting释放资源/后发排队/内部checkpoint不暴露 | P1/P2/P5 | P1 P2 P5 | covered | askPromptEditable非mobile权限 |
| API§3端点L28–41 | complete | snapshot/message202/decision202/minimal200/cancel Execution/file bytes、JSON no-store固定路径 | P1/P4/P7 | P1 P4 P7 | covered | 不把v1 200直接Proposal作v2 |
| API§3.1消息L43–45 | complete | message/requestId长度/空白/幂等429，body/header仍统一，消息与决定校验差异 | P4 | P4 | covered | 不要求后端未实现的消息header冲突 |
| API§3.1决定L47–64 | complete | requestId+expectedVersion/header配对；重复赢家/冻结回执/null终态/code/失权404/scope/missingReceipt | P4 | P4 | covered | 202不等于接收有效或成功 |
| API错误/停止/worker L65–69 | complete | 400/409/413等真码、停止保决定skipped/已成不覆盖；HTTP仅排队worker重验 | P4/P5 | P4 P5 | covered | 原子apply/当前本地业务属server边界 |
| API§4会话消息执行 L71–79 | complete | 全字段、decisionMessage可信user、waiting与resume枚举、waitingID残留非状态 | P2/P5 | P2 P5 | covered | 不暴露worker/checkpoint |
| API§4Proposal L81–86 | complete | 全字段/version递增/状态分离/appliedAt失败跳过也非空 | P2/P4 | P2 P4 | covered | approved非成功 |
| API§4Target/payload表 L87–98 | complete | server summary/effects/warnings安全内容；七operation固定字段限制、enabled来源时间/无越权字段 | P2/P3 | P2 P3 | covered | payload不转客户端业务写 |
| APIPreview L100 | complete | 安全固定preview保留兼容，无需整页JSON/diff | P3 | P3 | covered | 替代旧R1详情页要求 |
| APIActionResult/legacy L102–110 | complete | 工具envelope/result union/可省略reason/accessLost、legacy非v2grant | P2/P4 | P2 P4 | covered | 不按裸channelId认新版成功 |
| APIActivity/Artifact L112–115 | complete | waiting活动、args/result安全、artifact.created presentation非完整实体 | P2/P6 | P2 P6 | covered | 不渲染raw工具 |
| API§5 L117–125 | complete | actor-owned最小投影，可失权后读取、不读私有；源撤订后终止模型/安全receipt；完整版404保持 | P7 | P7 | covered | 独立receipt不授读权限 |
| API§6分页 L127–143 | complete | 六cursor新增行非更新；全snapshot或event patch、ID/seq校正/冻结不能回退 | P6 | P6 | covered | 无新syncCursor |
| APISSE framing L145–153 | complete | 持久Event envelope/after优先/25sEOF/心跳/非持久无id revoke/source末尾事件不保证 | P6/P7 | P6 P7 | covered | 不拿SSE关流作cancel |
| API§6逐事件表 L155–181 | complete | execution full/patch、approval full/union/patch、message去重、legacy审计非成功、actionStarted临时、时间字段快照校正 | P6 | P6 | covered | Schema Event逐分支对应 |
| API§7展示 L183–187 | complete | summary/effects/warnings完整、长prompt/tone清空不删风险、无查看变更、202待继续/结果分离、waiting停三点/头像非运行证据 | P3/P5 | P3 P5 | covered | 不客户端正则删回复 |
| API后台prompt L188 | complete | ask role编辑/reset、runtimeGuard不可编辑/不能扩权，mobile不获后台权限 | P1/P8 | P1 P8 | covered | 后台编辑non-goal，客户端权限约束有效 |
| API§8后端测试 L190–192 | complete | 临时DB/model桩554通过非客户端/部署、无生产或付费模型 | P8 | P8 | background | 不能套作iOS检查通过 |
| APIfixture与handoff差异 L194–196 | complete | 13case独立合成、失权event非可读保证、无额外approval实体/decisionStatus/syncCursor、minimal.id、null终态202 | P2/P6/P7/P8 | P2 P6 P7 P8 | covered | 正式契约覆盖handoff示例 |
| API校验/联调边界 L198–200 | complete | 42defs/83refs/13cases59events和负例为后端验证说明；旧validator扩展非原生2020，不安装依赖，生产另授权 | P8 | P8 | covered | 客户端另做实际检查 |

### Source coverage：完整Schema（2682行已完整读取，42定义）

本表Spec列指Approval v2 P小节；所有定义读取状态complete。结构约束映射wire DTO/测试，不将客户端解码视作服务端业务授权。enum/nullable/closed shape完整保留；兼容preview不是展示整页diff的依据。

| 来源定义/行 | 读取 | 保留要求 | Spec | 验收 | 状态/理由 |
|---|---|---|---|---|---|
| Schema根L1–7 | complete | Draft2020-12/根FixtureBundle、本地defs，HTTP按对应定义非根DTO | P8 | P8 | covered |
| JsonValue8–31 | complete | 递归JSON，整数ID/version不经Double猜数 | P2 | P2 | covered |
| Decision32–37/NullableDecision38–47 | complete | approve/reject/null与required键区别 | P2/P4 | P2 P4 | covered |
| Operation48–58 | complete | 七operation未知不可批 | P2/P3 | P2 P3 | covered |
| ProposalStatus59–67 | complete | 决定状态独立 | P2/P3 | P2 P3 | covered |
| ActionStatus68–77 | complete | 六动作状态，真实succeeded才成功 | P2/P3 | P2 P3 | covered |
| ExecutionStatus78–87 | complete | 六状态含waiting_approval可取消非running | P2/P5 | P2 P5 | covered |
| Schedule88–156 | complete | mon…sun/unique HH:mm限24，不编辑批准 | P2/P3 | P2 P3 | covered |
| Conversation157–189 | complete | 五必填非null字段与主体brief归属 | P2/P7 | P2 P7 | covered |
| Message190–304 | complete | 必填kind/pid/decision与可信user决定分支 | P2/P4/P5 | P2 P4 P5 | covered |
| LegacyMessage305–389 | complete | 新Message加items alias，非旧无作者历史 | P1/P2 | P1 P2 | covered |
| Execution390–489 | complete | 全字段/nullable lease/waiting/resume，等待ID非状态 | P2/P5 | P2 P5 | covered |
| Activity490–561 | complete | 全字段safe args/result、waiting活动与时间null | P2/P6 | P2 P6 | covered |
| Artifact562–602 | complete | 完整snapshot安全文件实体 | P2/P7 | P2 P7 | covered |
| ArtifactPresentation603–628 | complete | event仅4字段不覆盖全实体 | P6 | P6 | covered |
| Target629–659 | complete | required nullable id/name/kind | P2/P3 | P2 P3 | covered |
| ChannelConfig660–710 | complete | 全配置字段用于安全固定preview不增写权限 | P2/P3 | P2 P3 | covered |
| SubscriptionConfig711–729 | complete | subscribed/color required nullable不猜他人配置 | P2/P3 | P2 P3 | covered |
| PreviewState730–739 | complete | 两closed config分支 | P2 | P2 | covered |
| Preview740–882 | complete | before null/after/change/source/quota/warnings string[]，不同Proposal warning对象 | P2/P3 | P2 P3 | covered |
| CreatePayload883–920 | complete | name必填与长度/可选字段/无额外写字段 | P2/P3 | P2 P3 | covered |
| FollowPayload921–964 | complete | name/来源必填，API还要求非空，不靠Schema放宽 | P2/P3 | P2 P3 | covered |
| EditPayload965–1008 | complete | channelId+至少一个变更/长度 | P2/P3 | P2 P3 | covered |
| ChannelPayload1009–1022 | complete | delete/unsubscribe/follow.cancel仅channelId | P2/P3 | P2 P3 | covered |
| SubscribePayload1023–1040 | complete | channelId/color可省但非null | P2/P3 | P2 P3 | covered |
| ActionOutput1041–1126 | complete | 五closed结果类型，非任意业务实体 | P2 | P2 | covered |
| ActionResult1127–1163 | complete | decision/status/result必填，reason/accessLost可省 | P2/P4 | P2 P4 | covered |
| LegacyProposalResult1164–1195 | complete | 裸输出/code/rejected历史分支不授v2grant | P1/P2 | P1 P2 | covered |
| Proposal1196–1494 | complete | 全必填nullable/typed warning/version/actionStatus/7payload if分支 | P2/P3/P4 | P2 P3 P4 | covered |
| MinimalResult1495–1547 | complete | 全必填nullable reason/result，accessLost补false，内层只channelId/subscribed | P2/P7 | P2 P7 | covered |
| MinimalReceipt1548–1610 | complete | id/cid/eid/status/decision/actionStatus/version/appliedAt/result独立最小类型 | P2/P7 | P2 P7 | covered |
| DecisionRequest1611–1633 | complete | decision+expectedVersion；requestId可header但客户端两者统一 | P4 | P4 | covered |
| MessageRequest1634–1652 | complete | message/key长度与非空白、旧普通消息幂等保持 | P4 | P4 | covered |
| DecisionReceipt1653–1693 | complete | 完整Proposal/nullable完整Execution/nullable真实Message/reused、code可省 | P2/P4 | P2 P4 | covered |
| MessageReceipt1694–1717 | complete | 完整conversation/execution/message/reused | P2/P4 | P2 P4 | covered |
| ErrorResponse1718–1742 | complete | error.code/message，按code非泛文案 | P4 | P4 | covered |
| AccessRevoked1743–1754 | complete | 无id非持久not_found，不作Event | P6/P7 | P6 P7 | covered |
| Snapshot1755–1898 | complete | protocol2/两capability/六数组+events/cursors/hasMore、items可省 | P1/P2/P6 | P1 P2 P6 | covered |
| SnapshotQuery1899–1934 | complete | 六非负游标/limit1…100均可省 | P6 | P6 | covered |
| Event1935–2583 | complete | envelope+下表全部分支/partial与union | P6/P7 | P6 P7 | covered |
| FixtureCase2584–2632 | complete | id/description必填其余case可省，非HTTP必填体 | P8 | P8 | covered |
| FixtureBundle2633–2680 | complete | version/provenance/cases，合成非线上，root只验证fixture | P8 | P8 | covered |

### Schema Event逐分支

| 来源行/事件 | 读取 | 保留payload/语义 | Spec | 验收 | 覆盖 |
|---|---|---|---|---|---|
| 1935–1976 envelope | complete | id/cid/eid|null/type/time/payload | P6 | P6 | covered |
| 1978–2006 execution.queued | complete | fullExecution+fullMessage | P6 | P6 | covered |
| 2007–2031 execution.waiting_approval | complete | fullExecution，停三点 | P5/P6 | P5 P6 | covered |
| 2032–2061 execution.resumed | complete | fullExecution/外resumeReason仅可省approval_expired | P5/P6 | P5 P6 | covered |
| 2062–2091 execution.running | complete | executionId/status短patch | P6 | P6 | covered |
| 2092–2122 execution.cancel_requested | complete | id/cancelRequestedAt，等待真终态 | P5/P6 | P5 P6 | covered |
| 2123–2184 execution.completed | complete | error|null或accessLost:true两形、不是full实体 | P6/P7 | P6 P7 | covered |
| 2185–2225 failed/cancelled | complete | id/status/error|null，explicit null清旧error | P6 | P6 | covered |
| 2226–2250 approval.requested | complete | fullProposal，等待授权 | P3/P6 | P3 P6 | covered |
| 2251–2284 approval.decided | complete | fullProposal/requestId/decisionMessage与message.created去重 | P4/P6 | P4 P6 | covered |
| 2285–2314 action_started | complete | proposalId/running临时patch，未持久版本不伪成功 | P6 | P6 | covered |
| 2315–2346 action_succeeded | complete | fullProposal或独立MinimalReceipt安全判型 | P6/P7 | P6 P7 | covered |
| 2347–2372 action_failed/skipped | complete | fullProposal终局工具结果 | P6 | P6 | covered |
| 2373–2397 message.created | complete | fullMessage，可信决定也是同事件 | P4/P6 | P4 P6 | covered |
| 2398–2435 activity.started | complete | id/title/toolName/running，scope补或重取 | P6 | P6 | covered |
| 2436–2474 activity.finished | complete | id/status必填，toolName/code可省不清其他字段 | P6 | P6 | covered |
| 2475–2499 artifact.created | complete | 4字段Presentation，不硬解完整 | P6 | P6 | covered |
| 2500–2533 proposal.invalidated | complete | id/status/code execution_stopped，skipped并全量校正 | P5/P6 | P5 P6 | covered |
| 2534–2581 8类audit/legacy | complete | id/operation/status+可省channel/code，不按后缀推动作结果 | P6 | P6 | covered |

### Source coverage：13个独立fixture（全文5178行已完成读取）

逐块读取由只读调查者5ed8e1d9-d896-4540-942e-7eae7c0a8b7e完成并回传精确对象区间。样例相互独立，重复ID/时间不能串作一条链。Spec均指Approval v2 P小节。

| 来源case/行 | 读取 | 实际要求/预期 | Spec | 验收 | 覆盖 |
|---|---|---|---|---|---|
| 根/provenance L1–10及尾5177–5178 | complete | fixtureVersion1/protocol2、normative-synthetic/无生产观测模型调用 | P8 | P8 | covered，非部署证据 |
| waiting11–402 | complete | waiting_approval完整快照，无最终助手文本；pending/version1/not_started，停三点且可取消 | P2/P3/P5 | P2 P3 P5 | covered |
| approve_queued403–1155 | complete | 202完整回执、真实user决定消息，approved/version2/action queued/execution queued，不称成功 | P2/P4/P5 | P2 P4 P5 | covered |
| action_success_message_completed1156–1962 | complete | version3工具成功envelope/动作succeeded、执行completed与真实助手消息，决定/消息事件去重 | P2/P4/P6 | P2 P4 P6 | covered |
| reject_skip1963–2913 | complete | 拒绝先决定queued，最终rejected/version3/action skipped/user_denied，appliedAt非空不等成功 | P4/P5/P6 | P4 P5 P6 | covered |
| expire2914–3470 | complete | 无用户决定气泡、expired/skipped/proposal_expired，执行可queued resume approval_expired；202终态不能装已批准 | P4/P5 | P4 P5 | covered |
| stop3471–3891 | complete | pending停止invalidated/skipped/execution cancelled，appliedAt可null；卡不再可批 | P5/P6 | P5 P6 | covered |
| revoke3892–3922 | complete | 无ID非持久SSE not_found+普通404，立即清私有态，不当Event游标/空会话 | P6/P7 | P6 P7 | covered |
| source_unsubscribe_access_lost3923–4233 | complete | 专用最小receipt核对成功/失权、普通读取404；终局events仅描述事务形状不承诺失权可拉 | P2/P6/P7 | P2 P6 P7 | covered |
| same_request_reused4234–4389 | complete | 同绑定key返回冻结queued receipt reused true，不能盖当前version3动作结果或多一条决定消息 | P4/P6 | P4 P6 | covered |
| idempotency_conflict4390–4400 | complete | 409 request_id_conflict不换key盲重试 | P4 | P4 | covered |
| version_conflict4401–4411 | complete | 409 proposal_version_conflict，旧版本不自动批准新参数 | P4 | P4 | covered |
| stop_decided_queued4412–5160 | complete | 保留approved/decision，动作变skipped/execution_stopped，appliedAt非空、执行cancelled，不覆盖成功或称撤销 | P4/P5/P6 | P4 P5 P6 | covered |
| legacy_card_blocked5161–5176 | complete | retained无toolCallId卡v2决定404，不能生成新grant/恢复 | P1/P2 | P1 P2 | covered |

### 来源核对与实施授权

42defs、13case已完整读取并映射P1–P8与完整Spec；本地JSON解析实际成功，预装jsonschema2.6.0无原生Draft202012Validator，仅确认版本与结构库存，不声称完整Schema已验证、不安装依赖。进入Build后用Swift DTO/fixture与错误负例真实验证。

无新增待问产品问题。部署按新正式文档明确未部署：先离线接入与测试包，不访问生产/真实模型，部署另授权。普通v1私人聊天保留但新版审批明确不可用，是本轮待批准整体方案的一部分，用户明确确认P1–P8并要求与正式章鱼动画一同实施交付。

### O1–O3 正式章鱼头像（用户已确认合并实施）

用户附件reach-octopus.json（sha256 5a3281d212be2353f748be3d65141924e82106404f1b8612181094b0b69144fd）作为本轮头像形状与动画唯一来源，不重绘成相似角色。Lottie5.7.4、512×512、30fps、0–90帧约3秒循环，无assets外部图片/字体。正文完整1979行由只读调查者核对，身体5处浅紫fill、眼2处深紫fill/嘴1处深紫stroke须分角色主题化。原只读附件不改，复制到项目资源。

- O1：替换32pt原生占位为同章鱼Lottie，原path/动作/时间线不改、透明背景不加不必要圆底。使用标准Lottie播放器固定依赖版本（拟4.6.1）而非自写通用动画引擎，project.yml显式加入资源和包依赖；资源本地加载，无运行时网络。
- O2：身体跟随现有AppearanceStore强调色及其亮暗色；眼/嘴按当前实际身体色亮度选对比深色/浅色，不整图单色染掉五官；跟主题切换即时更新，ink/azure/emerald/ember/violet/teal均可读。保留章鱼角色，原素材文件不破坏性改写。
- O3：原头像返回/AX本地化智能体、ReduceMotion静帧、后台/离屏暂停和32pt布局保持；动画是装饰不冒充模型状态。测试本地JSON加载、主题五官对比、亮暗/AX截图和播放暂停代码，CI/IPA与P1–P8一起交付。新动画包依赖限客户端，不修改后端部署/生产。

当前批准范围P1–P8+O1–O3，用户已明确“V2待会也顺带接一下一起给我。我确认了”。不将批准推断为v2生产已部署或外部调用授权。
