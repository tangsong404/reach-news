# 目标与用户批准

## 2026-12-16 连接器凭据改为用户自连（当前Shape，待完整方案确认）

用户明确通知远程新增契约，并要求不要只管 iOS 版本：`docs/backend-api-connector-credentials.md`（完整前端要求、接口、错误码、频道/运行行为、UI约束、验收清单、非目标）；`docs/client-contract.md` 增加连接器凭据空态规则；`README.md` 补文档索引；`docs/backend-api-requests.md` 将旧“`GET /api/v1/connectors` 固定空列表”需求标注为已被 2026-12-16 契约取代。当前 A1–A39 保留，新增 A40–A46；iOS 与 Android 两端都要实现，不只在 iOS。

### 保留、变更与边界

- 保留既有 A1–A39（Ask Agent v3、导航/主题/三点气泡、CI 只保留单测与 IPA/APK、iOS/Android 对等、既有测试能力）；本次只新增连接器凭据与频道/运行连接状态能力，不删除既有行为。
- 契约数据来自当前登录用户：`GET /api/v1/connectors` 支持 cursor/limit 分页，返回已批准采集连接器、可空 `iconUrl`、`version`、`keys[{key, configured}]` 与 `connected`；没有任何 `keys` 时 `connected=true` 且不出现连接入口；只有全部 `keys[].configured=true` 才 connected。响应不能含凭据值、掩码、密文或批准键列表。
- 只写凭据：`GET /api/v1/connectors/:id/credentials` 只返回 id/name/keys 状态；`POST`/`PUT /api/v1/connectors/:id/credentials` 提交 `{key,value}`（key 原样使用服务端许可键，value 不做 URL 编码/转义/截断，拒绝全空白/控制字符/换行/超 16384）；`DELETE /api/v1/connectors/:id/credentials/:key` 支持路径、`?key=` 或 `{key}`，幂等返回 `{key,configured:false,changed}`。客户端永不回显、缓存或记录 value/掩码/尾部，仅显示已连接/未连接。
- 错误处理按契约：401 清本地凭证回登录；400 invalid_credential 保留输入；400 credential_not_permitted / invalid_credential_key 刷新目录/详情；403 skill_disabled/skill_deleted/collector_role_required/shell_entrypoint_required/collector_unavailable 刷新目录并禁用入口；403 skill_approval_required 提示暂不可用并刷新；404 skill_not_found 移除/返回目录；405 method_not_allowed 仅排查，不由正常界面触发。不得把真实权限/断网/数据错误掩盖成“不支持”。
- UI：iOS 与 Android 都在设置页（“我的”页的设置区）提供连接器列表入口；显示名称、可选图标、连接状态，有 keys 且未连接标明“未连接”；详情按每键展示已连接/未连接，已连接提供更新与解绑（破坏性操作二次确认），未连接提供填写；输入页单行安全输入（不自动大写/纠错/补全/密码自动填充），导航栏保存且空值禁用，失败展示服务端 message，成功仅提示“已连接”并刷新目录/详情。主操作放导航栏/行内，不放整宽底部大按钮；不写解释性小字；不提供管理员或共享凭据入口。
- 频道：创建/编辑的已选连接器通过 `/connectors` 目录映射连接状态（不得用 `/collector-skills` 判断凭据）；有 keys 且非全部 configured 显示“未连接”和“去连接”入口；服务端允许保存但 UI 不伪装可正常运行；频道主人用自己的凭据，订阅者不显示连接入口。保存/编辑遇到凭据错误不清空用户频道输入。
- 用户追加决定：用户在调整频道操作（创建/编辑保存、启用/停用、手动运行等）时如有未配置的连接器，将弹出原生提示并展示可读原因，提供“去连接”可点击跳转到对应连接器配置页；取消保留当前输入/状态，选择继续可按原操作继续（服务端允许保存），不自动重试或伪装可运行。
- 运行：失败时直接展示服务端可读文本（如“尚未连接「x-research」：请在客户端填写 X_COOKIE 后重试”“凭据无法解密：X_COOKIE，请在客户端重新填写”“采集权限或版本已改变，请重新运行”）；凭据类失败提供跳转到对应连接器详情的入口；不自动重试或循环重建运行。
- 用户追加决定：连接器在设置中配置；两端都在设置页（“我的”页的设置区）提供连接器列表入口，不新增独立一级 Tab。可及页面左上角同时显示进入该设置/连接器配置的入口，与顶部中心身份块、右侧聊天工具各自保留命中区，不互相覆盖。
- 账号边界：登出、切换账号、重新登录后丢弃连接状态缓存并重新拉取；不同用户状态独立；不访问 `/admin/*`，不新增管理员/共享凭据或 OAuth 跳转。凭据只发送到 HTTPS 服务地址。

### 新增验收（待完整确认）

- A40：iOS 与 Android 登录后在设置页提供连接器入口，分页加载 `GET /api/v1/connectors`，显示已批准连接器名称/图标/状态；A 未连接为 false、保存后为 true、解绑后为 false；A/B 同连接器互不影响；无 keys 的连接器恒 connected=true 且无连接入口；响应与本地不出现凭据值或掩码；登出/切账号/重登清缓存并重拉。
- A41：两端连接器详情按 key 显示已连接/未连接并提供更新/填写操作；输入页安全单行输入，空值禁用保存，提交原样 key/value（含分号/等号/空格不转义），成功仅展示“已连接”并刷新；解绑带二次确认；不显示/缓存/日志记录 value 或掩码；不提供管理员/共享凭据入口；401/400/403/404/405 按契约处理并保留 400 输入。
- A42：两端频道创建/编辑基于 `/connectors` 展示已选连接器的连接状态；未全部 configured 显示“未连接”与“去连接”入口但不伪装可运行；订阅者无连接入口；频道主人凭据隔离；保存/编辑遇凭据错误不清空频道输入，目录按最新状态刷新。
- A43：两端运行失败页面/卡片原样展示服务端凭据类错误文本，并提供跳到对应连接器详情的入口；不自动重试、不循环重建运行、不按凭据错误清空已配置频道。
- A44：两端可及页面左上角显示进入设置/连接器配置的入口，点击能到达设置页连接器入口，且不遮挡/抢占身份块与右侧聊天工具；连接器列表/详情/输入/解绑遵循界面约定：标题+控件、无解释性小字（确认/错误/空态除外）、主操作在导航栏或行内、无底部整宽大按钮、破坏性操作二次确认、主题与不可预测控件材质保持；无密钥值进入日志/分析/截图/缓存。
- A45：iOS 与 Android 测试/验证覆盖：DTO 解码与分页、connected/keys 规则、四接口请求路径/方法/body/错误码、用户隔离与缓存清理、只写不回显、频道连接状态/运行失败入口、离线 UI fixture 的列表/详情/保存/解绑确认与去连接流程；新增 fixture/单测/UI 测试并进入 CI，真实结果回填；未运行或失败不能写成通过。
- A47：可及页面左上角设置入口在 iOS 与 Android 均提供，按真实点击的 UI/离线 fixture 验证跳转，与已有身份入口、右侧菜单和无障碍标识并存；不改变聊天顶栏隐藏与主题。
- A48：两端频道调整操作（创建/编辑保存、启用/停用、手动运行等）遇到所选连接器有未配置 key 时弹出原生提示（含可读原因），提供“去连接”跳转对应连接器配置页；取消保留当前草稿/状态，继续按原操作继续不伪装可运行；运行/服务端错误路径同样不自动重试。
- A46：文档同步：正式 brief/Delta/android-client Spec 与 `docs/client-contract.md`、`docs/backend-api-connector-credentials.md`、`README.md`、`docs/backend-api-requests.md` 一致；旧 `/api/v1/connectors` 空列表要求标注被取代；不修改后端、不访问 `/admin/*`、不生产调用/部署/merge/归档。

## 2026-12-07 CI 暂时撤 UI 模拟测试 + Android 完整 Ask Agent v3 对等（当前Shape，待完整方案确认）

用户原话：“暂时撤掉CI中的IOS模拟UI测试，只保持单元测试，IPA与APK编译，然后开始照着IOS开发对应的安卓版本，并在本机运行安卓UI模拟测试”。结构化澄清中用户选择「完整 Ask Agent v3 对等」。本节是当前修订；下方 12 月 7 日四项 UI 纠正与既有 A1–A29 仍保留，但交付与跨端范围按下述变更。

### 变化、保留与重做

- 新增：暂时从 `.github/workflows/build.yml` 移除独立 job `ios-ui-tests`（iOS Offline UI Regression Tests）。CI 只保留单元测试（iOS 与 Android）、Android `assembleDebug` APK、unsigned IPA 构建与产物上传；独立 iOS Visual Preview 也暂时停止，iOS UI 测试源码保留。
- 新增：Android Compose 客户端按现有 iOS Ask Agent v3 完整能力对等实现，覆盖 A1–A29 对应协议/导航/浮层/管理/查找导出/主题/三点气泡等用户可见行为；Material/系统控件可平台原生，不要求像素级照搬 iOS 玻璃材质。
- 修改：不再在本机安装、保留或运行 Android UI 模拟器测试工具链；删除本机专用 UI 测试运行产物与环境。Android Compose UI 测试源码保留并迁移到 GitHub Actions 的 Android API 35 无窗口模拟器 Job，记录真实报告；不以源码静态检查代替。
- 修改 A10：不再把「CI 内 iOS Offline UI 截图回归通过」作为本轮通过条件；改为「iOS 单测 + IPA + APK 在 CI 通过」，iOS Offline UI 测试暂时移出 CI，Android UI 以本机模拟器真实结果验收。A26–A29 的 iOS 侧仍以现有实现与可取得证据验收；新增 Android 对等验收项 A30–A39。
- 保留：既有 A1–A29（含四项 UI 纠正）、不改后端、不生产模型调用、不部署、不迁移/重放、不 merge、不 accept/归档，除非另有明确授权。
- 本轮需要重做：更新正式 brief/Delta/android-client Spec → 用户确认完整 Shape → Build 改 CI + 实现 Android 完整 v3 → CI 新候选 APK/IPA/单测 → 本机 Android UI 模拟测试真实结果 → Verify 覆盖全部验收（含新 Android 项）。旧 iOS Offline UI 失败证据不能写成通过。

### 拟新增/修订验收（待完整确认）

- A10（修订）：正式 71defs/10case/31step 与负例/恢复/UI 导航等单元与代码回归仍要；交付证据改为 CI 通过的 iOS 单元测试、unsigned IPA、Android debug APK；暂时不要求 CI 内 iOS Offline UI Regression；不生产/模型/部署/旧队列/merge/归档。
- A30：Android 底部可及入口 + 日报详情入口汇入同一主 Agent；无详情右上伪装 chat 捷径；来源 chip 可移除且发送参数与可见选择一致。
- A31：Android bootstrap/DTO/segmentSeq/独立状态流/outbox 与 iOS 同协议门槛；非 v3 明确不可用，不假降级。
- A32：Android SAVE/CLEAR/ARCHIVE/RESTORE、存档 string 分页、个人说明版本冲突、403 撤权与缺接口「服务暂不支持」语义与 iOS 一致。
- A33：Android 身份胶囊单击进管理；键盘显示时同次收起并导航；唯一可点击节点、命中足够大。
- A34：Android 聊天/管理/说明/查找/选文/预览使用主题 canvas/surface/ink/accent；系统分享/菜单保留平台材质。
- A35：Android 非终态三点在内容宽度助手气泡内；waiting_approval 无三点；终态可读；completed 无 status；不造 Stop/假消息。
- A36：Android 长按复制/分享/选文/引用；底部输入与 Tab 视觉浮层无全宽实心底托；末条可完整滚出。
- A37：Android 全文查找与安全 Markdown 导出边界与 iOS 一致。
- A38：GitHub Actions Android API 35 无窗口模拟器真实 UI 测试覆盖可及入口、身份点击、主题表面、三点气泡、管理/清空确认至少一组；记录 workflow/job、设备/API、退出码、报告与日志引用。本机不运行 UI 模拟器。
- A39：CI 工作流不再调度 `ios-ui-tests` 或 `ios-visual-preview`；调度 Android 单测/APK、Android API 35 无窗口 UI 模拟器、iOS 单测与 IPA；推送到已授权 PR 分支触发，不 force push、不 merge。本机不安装或运行 Android UI 模拟器。

## 2026-12-07 四项界面纠正（已纳入范围，保留）

用户原话：“有时候莫名其妙会卡出大标题，是不是你其实还是有一套照搬其它页面的逻辑在的没去掉”；“顶层悬浮卡要点多次才能进入配置页面”；“很多页面没有应用主题色”；“三点动效也应该被气泡包裹”。本节是当前修订，以下12月5日“尚未实现”等是历史提案而非当前实现状态。ff7c7aa已有482单元/38UI及独立A1–A25通过仅为历史基线，不能算本轮四项通过。

### 变化、事实与保留范围

- P1：聊天始终无系统导航栏/大标题占位；管理及个人说明使用原生inline标题。两种入口（可及Tab、日报底部问答）以及管理/编辑往返、清空/归档/还原回聊天、前后台与切Tab都须验证。Home和AskView已有inline/hidden；明确遗漏是个人说明页未显式inline，未证明它就是全部偶发根因。真正Markdown标题仍按正文语义渲染，不为隐藏系统标题而删除合法正文标题；不重构其他页面导航或添加全局UIKit appearance。
- P2：44pt原章鱼+名字胶囊为唯一、完整、至少44pt的管理按钮，头像/名字/胶囊内部空隙均一次点击进入；键盘可见时同一次点击收键盘并导航，不要求先收键盘再点。装饰视图不争抢触摸，范围不扩到透明整行，无障碍仍为一个按钮。动作本身无异步前置条件；头像容器仍可交互/点击形状未明确是静态风险，不是假定已复现根因。用延迟加载/上下文切换fixture检查在途点击与视图重建；需要时再修稳定宿主，不削弱身份/权限/上下文隔离。
- P3：在现有外观体系内补齐聊天及关联自有页面（管理含各种列表状态、个人说明含TextEditor、聊天查找、原生文本选择、文件预览）的canvas/surface/ink与操作accent；editorial/plain × light/dark及至少一种彩色accent验证。UIKit选文视图make/update同步颜色和tint，不重置选区。正文/错误/破坏性颜色保持语义；不是全页刷强调色。系统导航玻璃、搜索、分享面板、选文菜单、alert/menu保留原生材质，不改全局token或其它频道/账户页。
- P4：非终态三点置于内容宽度的助手气泡，和文字回复共享圆角/主题表面/描边/内距及左侧布局，保留对侧至少48pt与最大720pt。无伪造Message/消息ID或复制回复菜单；queued/running/tool_running/cancelling沿既有语义，waiting_approval仍仅审批卡不动画，失败/取消保持可读终态，completed无状态；不加Stop/工具日志。保留Reduce Motion/VoiceOver与原44pt章鱼资源。

完整当前范围：保留下方A1–A25对应v3协议、浮层/原生输入、气泡留白、长按/选文/引用、全量查找、安全Markdown导出、原生管理与清空/还原确认、缺接口提示等所有已确认行为，新增P1–P4（拟A26–A29）；没有删除既有能力。共享导航/聊天布局与主题边界，继续同一个change单写者，不拆Supervisor。

本轮需要重做：新候选Xcode构建、完整单元与UI回归，补两入口/一次点击与键盘/导航往返与延迟切换、四种主题及彩色accent截图、三点气泡包含关系/状态语义/无障碍断言；独立只读验收覆盖全部29项；下载核验新候选unsigned IPA后交付。旧证据只可作未变行为参考，不替代新视觉/交互通过。仍无生产/真实模型/后端修改或部署/迁移重放/merge/接受归档授权；push既有PR用于已授权CI交付，不等于merge。

## 2026-12-05 新增交互与存档管理（Shape，尚未开始实现）

用户原始要求：长按增加文本选择与回复引用；底部导航和搜索也要悬浮、没有整块底；右上小菜单用于聊天查找和导出整个聊天；章鱼名字块进入提示词/存档/清空及存档列表管理页，删除需确认，进入存档需提示建议先保存当前聊天，存档可导出。

本轮替代关系：此前“无右上按钮”由新的小型查找/导出浮动菜单取代，但仍不能恢复全宽顶部导航栏；此前“管理入口暂缓”由用户明确的身份块入口取代。已完成的v3、真正顶部浮层、44pt原动画/横排、原生输入、对侧留白、长按复制分享、取消不误断网继续保持。旧17条的通过与cd47c60/460单元33UI是历史基线，不能算新增功能通过。

拟纳入范围（待下方决定和最终方案确认）：
- 长按菜单为复制、分享、选择文本、回复；选择使用原生只读选区，回复在输入区显示可移除引用，不用普通聊天文本替代正式审批授权。
- 输入及引用/来源控件使用透明底的真正浮层，不设置全宽实心底托；保留系统四Tab及原生样式，不手画/下移系统Tab，全文可经过控件下方且末条消息能够完整滚出控件。
- 右上独立小浮动菜单，不占整行：当前聊天全量文本查找/跳转，不限最后80条；当前聊天导出走系统分享，数据/格式范围见Q3，不包含token/内部授权/私有执行状态。
- 点击身份块进入原生管理页；个人说明仍版本冲突保草稿；存档列表保持opaque string分页；清空规则见Q2；进入存档有明确确认和先保存建议，RESTORE非空当前仍由服务端自动保安全副本，不恢复grant或重放工具。
- 存档删除是真正服务端操作而非本机隐藏，规则/实现归属见Q1；副作用操作用原生确认，不放固定底部通栏大按钮。存档导出范围见Q3。

已查事实与来源更新：
- 已完整重读最新后端API167行。文档§开头与§部署段现在注明2026-12-04 20:05已按用户授权部署23acfbd、支持v3；早期文档“未部署”作为旧事实被替代。客户端仍按实际capabilities接入，本轮不擅自部署或触发真实模型。
- 当前API§2无DELETE snapshot端点；CodeGraph读取当前磁盘src/ask-agent-http.mjs确认DELETE落405，src/ask-context-snapshots.mjs仍有immutable_delete trigger。不能假造删除接口或把本地移除当远端删除。
- SnapshotDetail只有安全消息/材料及文件manifest/相对path，没有存档文件内容下载/导出接口；不可拼宿主路径，也不可为了导出擅自RESTORE改变当前聊天。
- CLEAR不自动保存；ARCHIVE为原子存档+清空；RESTORE会为非空当前创建安全副本。引用请求的正式message API无replyTo字段，应在确认方案中声明文本引用承载方式，不能擅自发送额外wire字段。

## 本轮已确认决定

- Q1：用户原话“缺接口你统一弹出服务暂不支持”。不修改后端；当前没有正式删除接口，删除入口点击统一提示“服务暂不支持”，不发猜测请求、不本地隐藏条目或假报删除成功。其它明确缺接口/不支持能力同样提示；权限、忙碌、断网、数据错误仍显示真实原因。
- Q2：提醒后允许直接清空。原生确认提供“存档并清空”（ARCHIVE）、“直接清空”（CLEAR）和取消；不混淆API语义，结果未知沿稳定key核对，不自动停止或批准任务。
- Q3：Markdown文字记录。当前聊天/存档均导出全量公开消息、可见审批摘要结果、来源与文件引用，不打包文件内容，不导出私有prompt、token、grant、租约、checkpoint或原始运行事件；不假装是含文件的完整备份。
- 此前暂缓的管理入口本轮由身份块明确开放，新增右上小浮动菜单不恢复整条导航栏；上一版17项中的相应UI限制以本轮新决定替代，安全/协议约束继续保持。

## 本轮完整实施方案（待最终确认）

1. 保留cd47c60已验收的长期主Agent、真实消息分段、独立状态/游标、来源/身份隔离、版本与幂等恢复、旧brief只读、权限撤销与取消不误报断网；不改后端或部署，不合并/归档。
2. 双方气泡长按菜单保留复制/分享，增加原生只读文本选择页（可复制选区），以及回复。回复显示可取消的引用卡；整段或选中文字作为用户可见正文随新消息发送，不新增未定义的replyTo wire字段，不把引用文字当审批授权。绑定当前上下文，切换后不沿用旧引用；总长度超服务端限制要保留草稿并报错，不静默截断。
3. 底部输入与引用/来源卡为透明底上的独立浮层，取消固定全宽底托；保留iOS原生四Tab浮动控件，不手画/下移系统导航。滚动内容可经过控件后，末条消息靠动态内容留边完整滚到控件上方；普通/深色/大字/键盘不叠。
4. 右上小浮动菜单仅“查找聊天”“导出聊天”。全文查找涵盖当前上下文完整分页，不仅最后80条；结果可跳转定位。导出先完成只读分页与权限/上下文核对，输出UTF-8 .md走系统分享；不把未确认待发项当已保存记录、不静默导出截断数据，不切换上下文或创建存档来冒充导出。
5. 点击44pt章鱼+名字身份块进入原生管理页。提供个人说明（提示词）编辑、存档当前聊天、清空入口、完整分页存档列表；表单主操作放导航栏/列表，副作用用原生确认，无底部通栏大按钮。个人说明冲突保草稿并核对版本，SAVE不清空。
6. 清空前明确建议先存档；用户选“存档并清空”走ARCHIVE，选“直接清空”走CLEAR。确认绑定当时上下文，若期间上下文改变则先刷新并重新确认；busy/unknown pending不隐式取消或换key重发。
7. 存档行进入前提示建议保存现有聊天；确认后RESTORE到新上下文，非空当前由后端自动保安全副本，当前说明保留、不重放旧grant/工具。存档可导出安全只读Markdown。删除入口当前没有接口则统一弹“服务暂不支持”、不改列表；以后接入真实接口仍必须明确删除确认，不能靠本机隐藏模拟。
8. 新增选择/引用/全文查找/全量导出/入口/清空与还原确认/缺接口回退等回归，保留旧安全测试。新CI、真实亮暗大字/键盘截图和IPA校验后交付，不拿旧460/33当新功能已通过。

## 协作与实现位置

本轮只改客户端；各项共享聊天视图、草稿、上下文切换和权限生命周期，保持一个Native change/单写者，不拆Supervisor或擅建后端任务。独立只读验收继续覆盖全部当前条目。

# Scope

```text
ReachNews/                              # 既有 iOS Ask Agent v3（A1–A29）
  App/RootTabView.swift
  Domain/AskConversation.swift
  Data/AskAgentAPIClient.swift
  State/AskConversationStore.swift
  State/AskAgentStore.swift
  State/AskPendingJournal.swift
  Design/NativeSearchField.swift
  Design/KeyboardDismissObserver.swift
  Features/Ask/
    AskView.swift, AskHeader.swift, AskComposerBar.swift, AskReplyActions.swift
    AskAssistantTurn.swift, AskUserBubble.swift, AskAgentHomeView.swift
    AskAgentAvatar.swift, AskLiveStatusLine.swift, AskFilePreview.swift
    AskAssistantBubble.swift
    AskMessageSelectionView.swift
    AskConversationSearchView.swift
    AskConversationExport.swift
    AskAgentManagementView.swift
  Resources/{en,zh-Hans}.lproj/Localizable.strings
ReachNewsTests/
ReachNewsUITests/ReachNewsUITests.swift  # 保留源码；CI 暂时不跑 Offline UI job
android/                                 # 新增完整 Ask Agent v3 对等
  app/src/main/java/com/tangsong404/reachnews/
  app/src/androidTest/                   # 本机模拟器 UI 测试
  app/build.gradle.kts
.github/workflows/build.yml              # 移除 ios-ui-tests；保留单测/IPA/APK
docs/comet/changes/ask-agent-v3-client/  # brief/delta/android-client Spec
```

## Source coverage（本轮追加）

| 来源 | 读取/处理 | 保留内容 | 目标Requirement | 验收 |
|---|---|---|---|---|
| 用户本轮4项原文/Q1自定义/Q2/Q3选择 | complete | 全部新交互与已选限制 | 下列5个新增Requirement及现有UI覆写 | A18–A25（N1–N8） |
| 最新ask-agent-v3-api.md全167行 | complete | 生产已支持v3、现有精确操作、消息限制、分页/权限/快照安全DTO、无删除/文件导出 | 既有v3.1–10 + 新chat-tools/management/unsupported-capabilities | 原A1–A10 + A19/A21–A25 |
| 当前后端Agent HTTP/快照schema（只读CodeGraph） | complete relevant scope | DELETE未开放405、immutable_delete，不得客户端假删 | unsupported-capabilities | N8 |
| 旧“无右上按钮”“管理入口暂缓” | superseded | 本轮明确开放入口，仍无整条顶栏 | 既有ui/interactions覆写 | 修改U1及A21/A23 |
| 12月7日偶发大标题原文 | complete | 两入口聊天无系统栏/标题占位，管理/编辑inline及往返恢复，不误删正文Markdown标题 | navigation-polish | P1（拟A26） |
| 12月7日悬浮卡多次点击原文 | complete | 胶囊头像/名字/内部空隙、键盘开关/延迟切换均单击管理，单按钮/不截整行 | identity-hit-target | P2（拟A27） |
| 12月7日很多页面漏主题原文 | complete | 聊天关联自有页面四种外观与彩色accent，UIKit动态更新保选区，系统材质保留 | themed-surfaces | P3（拟A28） |
| 12月7日三点应包气泡原文 | complete | 内容宽助手气泡、状态/消息身份/无障碍不变 | status-bubble | P4（拟A29） |

# Open questions

无未决产品问题。用户已选择 Android 完整 Ask Agent v3 对等（不是主路径缩减或静态壳层）。本轮保留单个 change、单写者顺序推进 CI → Android 协议/状态 → UI → 本机测试，未引入多工作区/子 change。待展示并确认包含既有 A1–A29、新增 A30–A39 和本轮 CI 证据调整的完整 Shape。调查确认本机尚无 java/adb/emulator，Build 时安装环境并真实执行；若模拟器受宿主能力限制须保留实际失败证据，不伪报通过。

## 最新交互纠正：真正浮层、长按操作、首次进入无错误闪屏

用户新增明确要求并在结构化澄清中选择：还存在的“导航栏”指顶部悬浮块外整行占位，而非底部四Tab。以下覆盖旧的固定顶行/常驻操作行要求：

- U5：顶部仅横排44pt章鱼+名字悬浮块，使用真正overlay，不把身份块作为VStack/safeAreaInset内的固定全宽顶行；只有块自身材质，无全宽顶栏/右角。会话初始top padding按块实测高度留出，不固定保留一整行；滚动时内容可经过浮层，根Tab、输入避让继续保持，身份块与右上菜单自身可点，其余透明区域透传会话触摸。
- U6：气泡下方不常驻复制/分享按钮，改为长按气泡触发原生contextMenu；复制/分享当前气泡的真实原文，保留安全链接/复制反馈，不造重新生成或授权操作。双方气泡均可长按，旧的常驻replyActions UI被替代，消息身份与分段不改。
- U7：页面首次加载/重入不先显示No network或无版本错误再进入正常内容。区分CancellationError/页面取消与真实传输失败，不把正常取消映射断网；加载未完成前显示ProgressView/已有内容，真实请求完成后若确实断网仍给错误与重试，不靠任意延时隐藏错误。重试期间不闪旧错误。


## 2026-12-04 最新UI纠正（用户已明确“入口再说，其它先做”）

本节覆盖历史布局/菜单/输入要求，不改v3数据协议与消息身份。当前可见UI：

- U1（本轮覆写）：聊天页仍无整条NavigationBar；右上仅查找/导出小浮动菜单，身份块进入管理页。保留原生四Tab，不自画/下移；底部透明浮动，不压末条消息。
- U2：输入直接复用日报详情同一个NativeSearchField（UISearchBar minimal、56pt尺寸、键盘Send），不再自绘胶囊/多行UITextView/额外发送圆钮。保留实际source引用chip与移除行为；当前v3没有附件capability，不新增假上传。
- U3：助手左气泡右侧至少留约48pt对侧空白，用户右气泡左侧同样留白；iPad内容最大720pt，宽度约束不硬截长Markdown/代码/链接。只改宽度与对齐，不按段落拆泡/改消息。
- U4：中间悬浮块改图标+名字同一行，章鱼仍44pt；紧凑横向胶囊、保留主题/玻璃/减少动态，不沿用上下叠放的高卡片。身份块不遮住正文，无整屏材质拼接。
- 旧版管理入口暂缓决定已被本轮明确的身份块管理页取代；右上仅查找/导出菜单，不承载管理。
- 原独立Verify发现A2/A5/A8/A10（严格SSE/context_changed刷新/旧brief只读/正式Spec未同步）沿原Run修复，旧447/32成功仅作528dfaf历史证据；代码/布局新候选必须有新CI和实际截图。正式Delta补齐批准V3+本节UI，不篡改旧验收、不假归档。


用户明确确认完整v3方案与新增可及标签。沿714127d头部/底部修复基线，在独立工作区实施；不回损坏旧Run。下面正式来源覆盖与完整目标为已确认范围。

# 范围与来源完整覆盖

# Ask Agent v3 客户端接入方案（待完整实施确认）

日期：2026-12-04。基线：714127d（UI布局修复；408单元/30UI与五项CI通过）。本文为方案，不代表v3已实现、部署或真实联调。

## 1. 用户决定

用户提供三份正式来源：后端docs/ask-agent-v3-api.md、ask-agent-v3.schema.json、fixtures/ask-agent-v3.json。已完整核对API167行、Schema80行71defs（长行截断处按JSON完整结构补齐）、fixture1505行10case/31step。正式v3优先于旧v2/重设计后端TODO建议。

用户已明确：底部新增「可及」标签，与日报/频道/我的并列；日报详情右上聊天入口删除，底部输入框继续保留。原方案曾以顶部菜单承载个人说明和存档；用户最新明确去掉右上角、入口暂缓，本轮不新增替代入口，管理页面和API能力保留。保留原主题章鱼、头部与输入区不遮正文的布局修复、无停止按钮和三点的既有产品决定；后端虽有cancel端点，不据此自行恢复停止入口。context_busy不自动cancel，由错误原因明确当前有任务，等待完成或用户拒绝审批后再操作。

## 2. 全部接入范围

### V3-1 主Agent与导航

一用户唯一长期Agent，AppEnvironment按身份持有一个主Agent Store，不再按brief建新会话。独立可及入口默认不带来源；日报底部发送显式sourceBriefId，跳转同一主Agent。Brief只是本次发送来源，之后普通消息不暗猜上条来源。source chip可移除，发送参数必须与实际可见选择一致。身份切换清私有state/缓存/旧异步；旧v2 per-brief历史/outbox不自动迁移或重放。

### V3-2 版本门槛与正式DTO

GET /ask bootstrap识别protocolVersion3与六capability；ContextData层五capability不含personalPrompt，ContextSnapshot才有state。根context可null，Conversation.briefId和Artifact.executionId可null。Message增segmentSeq和数字isFinal0/1/null（不接受Bool）；Execution来源/上下文generation/prompt版本；AgentState没有timestamp/updatedAt。按正式Schema保留required nullable，安全最小receipt继续独立类型。

生产按文档仍82d3977/approval v2，本地v3不是上线。v3尚不可用时可及显示明确不可用/重试，不悄悄创建旧per-brief Agent或伪装支持存档；不回退早期共享历史或201同步answer。是否保留旧v2普通聊天作为独立兼容路径需在实现前核对，不让旧v2路径伪装v3全局会话。

### V3-3 真消息分段

Message.id去重、conversation.seq排序；executionId+segmentSeq关联同轮但每条独立助手消息各一气泡。去掉新v3路径的<message_break/>解析，不按换行/时间/token猜泡。完整公开前置段isFinal0不是执行成功；终局由真实execution/state判断，不补造final。还原历史与用户/审批段字段可null。不把同execution所有回复拼一个气泡，copy全轮可以保留。

### V3-4 独立状态流

AgentState/AgentStatusEvent与conversation Event分别解码。Agent SSE /ask/events独立游标，conversation事件游标与message seq、snapshot字符串游标均不互用。epoch绑定agent+contextGeneration，revision同Agent跨epoch持续单调，旧epoch/低revision不能覆盖当前上下文。公开UI继续三点/等待审批不转圈等当前决定，不展示原始工具日志。Agent SSE断开重连并poll确认，不以离页或EOF取消执行。

### V3-5 保存/清空/归档/还原

管理页面与存档API能力保留，入口按用户最新决定暂缓，本轮不显示右上菜单或新增点击身份块入口；页面使用原生导航/行内操作，无固定通栏大按钮，四操作契约仍需验证：

- 保存：可命名，冻结只读snapshot，当前conversation不变。
- 清空：原生确认，明确不保存/不撤销业务动作，切新空conversation。
- 归档：存档并切新空conversation，和保存区分。
- 还原：从列表进入只读详情后显式确认；服务端先给非空当前上下文安全副本，再复制到新conversation，不merge/原地回滚。当前个人说明保留，不恢复旧grant/租约/工具。

所有操作requestId稳定、expectedConversationId固定；body/header一致。不自传action/userId/agentId，CLEAR/RESTORE不带name。结果未知先核对当前Agent/上下文和原回执，不能换key重发。busy queued/running/waiting拒绝时不隐式cancel/批准，context_changed先刷新让用户再核对。冻结/重放旧receipt可引用旧conversation，绝不能据它把页面切回旧active pointer。

### V3-6 存档列表与详情

分页after为opaque字符串snapshot ID，字典序、原样传nextCursor，不转数字或混用eventID。available/restricted明确。SnapshotDetail独立安全DTO：messages只读材料、audit无grant、transcript不重复渲染成第二套气泡、eventHighWater只审计；相对path不拼宿主下载URL。restore后新Message.id/seq，executionId/审批/segment字段null；executionId为空的已存文件需要材料列表入口，不能因时间线只挂execution而消失。

### V3-7 个人说明

个人说明页面代码保留且入口暂缓；编辑页仍使用导航栏保存；PATCH仅prompt+expectedVersion，允许空串清除，409重新GET保留本地草稿让用户核对，不静默覆盖。enqueue冻结版本，旧queued/审批恢复不被新说明改写；SAVE/CLEAR/ARCHIVE/RESTORE不丢说明也不拿旧snapshot覆写。与管理员业务prompt/固定guard不同，无mobile后台管理权限，不加模型自改说明工具。

### V3-8 权限与旧历史

source_access_revoked403清当前私有正文/文件、停止读取该context；owner profile仍可200、bootstrap context=null、存档列表有受限metadata，不把activeConversationId当读权。受限当前不可保存/归档/还原，CLEAR仍可（原expected pointer+非busy），清空不恢复受限旧存档。跨用户404，错误按code。旧kind=brief历史仅显式ID只读，decision409 legacy_context_read_only；不复制pending审批/旧队列入主Agent。v2真实批准/结果/最小receipt界限保留。

### V3-9 outbox与生命周期

主Agent outbox以身份为owner，pending冻结text/source/requestId和当时上下文信息。CLEAR/RESTORE后同key仍指旧execution；收到旧receipt只完成原outbox核对，不发第二条或切旧页面。切换上下文清旧UI实体/游标与所有迟到响应，按新active pointer重新全量建基线；消息/状态/上下文操作都做身份与generation绑定。每个异步await后及后续网络写前重验scope，避免旧来源/旧身份任务继续写。

### V3-10 验证与交付边界

保留六游标从0完整分页与UPDATE补齐。用正式10case/31step和负例覆盖null/数字isFinal/上下文更换/冻结receipt/state乱序/存档string分页/restricted CLEAR/prompt冲突/旧只读；新增底部标签/日报入口与source参数/主Agent跨日报UI、多泡/存档/亮暗大字键盘截图。真实Xcode CI、UI截图和IPA校验后交付。后端文档606回归和Draft4扩展校验不是客户端通过/原生2020认证/部署证据，不安装新validator依赖。无生产API/真实模型/部署/队列处置/merge归档授权。

## 3. 来源覆盖索引

全部下列条目complete；内容映射上文V3编号及后续正式Run验收，非实现通过。

| 来源位置 | 保留内容 | 方案 |
|---|---|---|
| API1–12 | 本地非上线、一用户Agent、材料/嵌套v2权威 | 1/2/8/10 |
| API13–38 | 全部HTTP端点/Brief alias与legacy只读例外 | 1/2/5/6/7/8 |
| API40–48 | 消息source、双header key、context expected/busy/幂等/错误限额 | 1/5/9 |
| API50–63 | 四操作精确语义、安全副本/新实体与文件空间、完整性 | 5/6 |
| API65–81 | 完整DTO/nullable、两层capability、receipt/state不同时点 | 2/3/4/9 |
| API83–94 | SnapshotDetail安全只读投影、文件/审计/非live消息 | 6/8 |
| API96–104 | 完整公开分段身份与final/失败不造泡 | 3 |
| API106–118 | Agent状态/epoch/revision/独立事件流与cursor | 4/9 |
| API120–131 | 六分页UPDATE/审批/403权限保profile/CLEAR | 5/8/9 |
| API133–143 | 个人说明版本/执行冻结/预算与工具限制/后台权限分离 | 7/8 |
| API145–155 | 错误码、fixture证据边界、部署前盘点不执行 | 8/10 |
| API157–167 | 外部概念研究/非商业许可不复制，实际本地源码权威 | 10（背景，不新增外部代码） |
| Schema8–15 | 8基础定义：JsonValue/Decision/NullableDecision/Operation/ProposalStatus/ActionStatus/ExecutionStatus/Schedule | 2/8 |
| Schema16–26 | 11实体：Conversation/Message/Execution/Activity/Artifact/ArtifactPresentation/Target/ChannelConfig/SubscriptionConfig/PreviewState/Preview | 2/3/6/8 |
| Schema27–43 | 17参数结果：Create/Follow/Edit/Channel/SubscribePayload，ActionOutput/Result/LegacyProposalResult/Proposal/MinimalResult/Receipt/DecisionRequest/MessageRequest/DecisionReceipt/MessageReceipt/ErrorResponse/AccessRevoked | 2/5/8/9 |
| Schema44–53 | 10：Event/Agent/RunningActivity/AgentState/AgentStatusEvent/AgentEventPage/PersonalPromptRequest/AgentMessageReceipt/ContextRequest/SaveRequest | 2/4/5/7/9 |
| Schema54–67 | 14：SnapshotMetadata/List/ListQuery/SaveReceipt/ClearReceipt/RestoreReceipt/FileManifestEntry/SnapshotMessage/Activity/AuditReceipt/Transcript/Origin/Artifact/Detail | 5/6 |
| Schema68–70 | ContextData/ContextSnapshot/AgentBootstrap，层次不同 | 2/4/9 |
| Schema71–73 | FixtureStep/Case/Bundle，仅合成测试组织 | 10 |
| Schema74–78 | BriefMessageReceipt/BriefMessage/BriefContextSnapshot/ContextQuery/AgentEventQuery | 1/2/4/8 |
| Fixture1–8 | 合成非生产证据 | 10 |
| save_continues11–146（2步） | SAVE不清空，消息queued202 | 5/9/10 |
| clear_without_save147–195（1步） | CLEAR不保存/新ctx | 5/10 |
| archive_saves_and_clears196–255（1步） | 同DTO但存档+新ctx | 5/10 |
| restore_saves_current_then_copies256–315（1步） | 非空Before restore副本/新ctx | 5/6/10 |
| busy_never_implicitly_cancels316–436（7步） | queued/running/waiting各拒绝操作，不隐式停止 | 5/10 |
| source_restricted_profile_and_clear437–620（8步） | profile/metadata保留，403正文禁读，仍能CLEAR | 8/10 |
| state_sequence_and_two_bubbles621–927（2步） | state revision1…5、两泡/三个cursor空间 | 3/4/10 |
| personal_prompt_owner_version_conflict928–1085（4步） | prompt冲突/旧执行冻结版本 | 7/10 |
| snapshot_string_cursor_and_safe_detail1086–1194（3步） | string游标及只读detail | 6/10 |
| brief_alias_uses_main_agent1195–1503（2步） | alias汇入同Agent/POST无state、source固定 | 1/2/10 |

## 4. 尚需完整方案确认的发布处理

用户已选新增底部「可及」。以上是本轮完整能力边界，不等于仅改导航。建议先离线完成v3全接入包；生产未支持时明确不可用，不静默降级为旧日报绑定聊天。无需为单一Agent提供多角色/模型选择器，不改变其他频道/账户页。确认整体方案后沿合法Run建立新的v3实现任务，不回到损坏ask-chat-redesign旧记录。

# 验收示例

- 独立可及底部标签与跨日报统一主Agent，去详情右上chat但保底部输入与显式可移除来源；旧历史/outbox不自动迁移。
- 严格v3能力门槛与完整DTO required-nullable、数字isFinal、双层capabilities；服务器非v3明确不可用，不假降级全局Agent。
- Message.id去重seq排序，以正式segmentSeq独立气泡，不靠message_break/换行拆或拼整轮，不伪造token/final。
- Agent状态流与conversation事件/seq/snapshot游标独立；revision/epoch防回退与身份隔离，断线poll重连不cancel。
- SAVE/CLEAR/ARCHIVE/RESTORE语义准确、原生确认、稳定key/expectedConversationId、busy不隐式cancel/批，旧receipt不切回。
- 存档string分页、只读安全详情、还原新实体及无execution文件入口，不以path拼宿主URL/不重放grant。
- 个人说明owner版本编辑/清空/冲突核对、execution冻结、还原不覆盖，非后台管理权限。
- 403来源撤权清正文保profile与元数据、受限仍可CLEAR，旧brief只读和v2审批/最小receipt边界保持。
- Agent身份outbox冻结source/key/上下文，跨clear旧receipt只核对，异步网络写前后验证scope且不自动迁移旧pending。
- 正式71defs10case31step和负例/恢复/UI导航/来源/存档/亮暗键盘回归；CI 只运行单元测试、IPA/APK 编译，暂时停独立 iOS Offline UI 与 Visual Preview 并保留测试源码；iOS 未取得的新 UI 证据明确为限制，不把历史失败改写通过。不生产/模型/部署/旧队列/merge归档。

- U1：聊天主页无整条顶部导航；新版右上小菜单与身份块管理入口均为独立浮动控件，不产生固定顶行。
- U2：直接复用日报详情NativeSearchField原生UISearchBar与键盘Send，不再自绘多行框或额外圆形发送键。
- U3：左右气泡在对侧至少留约48pt，iPad最大内容列720pt、长Markdown不截断，不改Message身份/分段。
- U4：44pt章鱼和名字横向排列为扁悬浮块，保留主题/动画暂停/AX且不遮正文。

- U5：身份块是真正overlay，无固定全宽顶行，首屏动态留边且根Tab/输入安全区不变。
- U6：复制分享仅长按当前气泡显示原生菜单，常驻操作行移除，原文和消息分段不改。
- U7：正常请求取消/页面切换不显示断网，首载和重试不闪旧错误，真实请求失败仍给原因与重试。

- N1：双方气泡长按有原生只读文本选择，中文/Emoji选区可复制，不恢复常驻操作行或编辑已保存消息。
- N2：回复引用整段/选中文字，输入区可取消；正文携带引用且沿原MessageRequest发送，作用域/长度/草稿保护及稳定请求不回退，不将普通文字当审批。
- N3：输入/来源/引用及原生Tab视觉悬浮无全宽底托，viewport不被固定底行截住，动态留边确保末条完整可滚出，亮暗/大字/键盘覆盖。
- N4：右上浮动小菜单可全文查找当前聊天并跳到旧消息，完整分页不限最后80条；上下文/身份变化不定位旧结果。
- N5：当前聊天与存档均可导出全量公开Markdown并走系统分享，不漏分页/伪装含文件备份，不导出未确认项或内部状态，失权/中途切换/失败不产出冒充完整的文件。
- N6：身份块打开原生管理页，编辑个人说明/存档/清空可用；清空先提醒，用户可选原子存档并清空或明确直接清空，确认绑定上下文且busy/未知结果不隐式重发。
- N7：管理页存档完整分页、进入前提示先保存，明确确认后还原为新聊天并保留安全副本/个人说明，不重放授权；取消不改变当前上下文。
- N8：无正式接口的删除入口统一提示“服务暂不支持”，不发猜测DELETE、不移除本地条目/假报成功；其它不支持能力同一提示，真实权限/忙碌/断网/数据错误不被掩盖。

- P1：可及Tab与日报底部两入口的聊天在首载/重入、管理和个人说明往返、清空/归档/还原回聊、切Tab/前后台后均无系统导航栏或大标题占位，管理和个人说明均inline；不删合法Markdown正文标题，不靠全局appearance影响其它页面。
- P2：身份胶囊头像中心/名字/内部空隙在键盘隐藏或显示时均单击进入一次管理页，无先收键盘再点或重tap；返回后可再次单击，延迟加载/同上下文刷新/合法上下文切换不留下失效入口，不绕过身份与权限隔离；唯一按钮AX节点、至少44pt命中、透明块外触摸透传。
- P3：聊天与管理（普通/loading/empty/error/存档行）、个人说明/编辑器、查找、选文、文件预览在editorial/plain×light/dark均使用主题canvas/surface/ink，彩色accent应用到操作/光标/选择/链接而非正文；同一UIKit选文视图更新主题不重置selectedRange，错误/破坏性色和原生系统材质保持；真实截图与功能断言证实，不以全局tint存在代替逐页验证。
- P4：活动三点确实被内容宽度的左助手气泡包裹，与文字气泡共享圆角/主题面/描边/内距并保留对侧留白；无伪造消息或操作菜单。审批无动画、失败/取消为可读终态、完成无status、cancelling不造Stop，Reduce Motion静止与VoiceOver语义保留，以气泡/三点包含关系和真实截图验证。

- Android-1：可及底部入口及日报底部来源汇入同一主 Agent；来源 chip 可移除，发送参数与可见选择一致，不显示旧假回答弹窗。
- Android-2：严格 v3 DTO/required-nullable/数字 isFinal、真消息 segmentSeq、独立状态事件与游标、revision/generation/身份和 outbox 幂等隔离；非 v3 明确不可用，不假降级。
- Android-3：SAVE/CLEAR/ARCHIVE/RESTORE、opaque string 存档分页安全详情、说明版本冲突、403 撤权与 restricted CLEAR、旧历史只读、缺接口提示语义与 iOS 一致。
- Android-4：身份胶囊头像/名字/内部空隙一次点击进管理；键盘显示同次收起并导航，唯一 AX 按钮至少 48dp、透明块外触摸透传。
- Android-5：聊天/管理/说明/查找/选文/预览的 canvas/surface/ink/accent 亮暗及彩色主题正确，系统材质保留，动态更新保选区。
- Android-6：活动三点在内容宽助手气泡；审批无三点、终态可读、completed 无 status；不造 Stop/假消息，减少动态可用。
- Android-7：长按复制/分享/原生只读选文/引用、IME Send 与底部浮层、气泡留白和末条动态避让，草稿/作用域/幂等边界不回退。
- Android-8：全量分页查找定位、当前/存档安全 Markdown 分享，失权/切换/未知 pending/失败不生成冒充完整导出，不拼私有宿主路径。
- Android-9：正式 fixture/负例单测及本机 Android 模拟器真实 UI 测试覆盖入口来源、身份单击键盘、主题气泡、管理确认、查找导出/权限隔离；记录命令设备退出码报告，失败/未跑不算通过。
- Android-10：CI 不调度独立 iOS Offline UI 与 Visual Preview，保留测试源码；仍跑单元测试、IPA/APK 编译；新候选 SHA 与产物核对，按既有 PR 非 force 交付，不 merge/部署/接受/归档。
