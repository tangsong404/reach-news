---
generated_from_state_version: 21
---

# 验证

## 当前结果

- 结果: **验收通过，需要你确认**
- 验证情况: **已完成检查，但需要你确认验证结果**
- 目标周期: 4
- 迭代: 1
- 验证器尝试次数: 1
- 完成时间: 2026-12-05T07:48:06.345Z
- 摘要: 独立只读正式Verify完成：精确候选ff7c7aa7c87d1bf7d67b9ab8327b2bd8b0c7b2b0，A1–A25逐项passed，requestReview aligned。独立读取正式brief/完整目标Spec/Delta及当前源代码，核对真实CI482单元/38UI、8原图与原ZIP字节CRC、71defs/10case31step、17Requirement和最终unsigned IPA。保留可选Spec EOF空白失败及模拟器/未生产联调边界，不accept/归档/merge，等待用户接受当前结果。

## 验收

| 编号 | 结果 | 来源 | 验收项 | 原因 |
| --- | --- | --- | --- | --- |
| A1 | passed | brief.md | 独立可及底部标签与跨日报统一主Agent，去详情右上chat但保底部输入与显式可移除来源；旧历史/outbox不自动迁移。 | RootTabView:72-76独立可及Tab、AppEnvironment:75-90按身份复用单一Agent；BriefDetailView仍使用底部NativeSearchField跳同一Store并显式source，AskComposerBar移除chip后发送nil。AskAgentStoreTests.testEachMessageFreezesItsExplicitSource及UI testAgentTabAndBriefBottomShareTheSameConversation在当前CI通过54.902秒，旧per-brief journal无迁移调用。 |
| A2 | passed | brief.md | 严格v3能力门槛与完整DTO required-nullable、数字isFinal、双层capabilities；服务器非v3明确不可用，不假降级全局Agent。 | AskAgentAPIClient.json:224先AskV3Wire再decode；AskAgentV3:214-340逐层required/nullable/数值类型/additionalProperties gate，Bootstrap六cap与Context五cap分离，Store:69无v2降级。独立Python结构比对生产descriptor与原Schema全部71defs完全相等；当前CI契约套件11项通过，含缺nullable、Bool isFinal、错误cap层负例。 |
| A3 | passed | brief.md | Message.id去重seq排序，以正式segmentSeq独立气泡，不靠message_break/换行拆或拼整轮，不伪造token/final。 | AskConversationStore:207按Message.id去重seq排序，AskTimeline:61-89逐正式消息产出，AskAssistantTurn:15对v3使用完整message.text而非marker/换行拆泡，未拼同轮为一条或造final。原fixture两泡segment1/2、isFinal0/1及嵌套Bool负例见AskAgentV3ContractTests:206-229，当前CI通过；同候选UI多气泡36.758秒通过。 |
| A4 | passed | brief.md | Agent状态流与conversation事件/seq/snapshot游标独立；revision/epoch防回退与身份隔离，断线poll重连不cancel。 | AskAgentStore:118-152严格epoch/revision/agent和SSE envelope，agentEventID独立；AskConversationStore:597-675单独conversation lastEventID和observationEpoch，断线poll refresh不调用cancel。当前CI状态乱序/foreignAgent/新旧epoch、页面取消/foreground只读恢复测试实际通过；opaque snapshot cursor不混用。 |
| A5 | passed | brief.md | SAVE/CLEAR/ARCHIVE/RESTORE语义准确、原生确认、稳定key/expectedConversationId、busy不隐式cancel/批，旧receipt不切回。 | AskAgentAPIClient:116-154四POST路径/状态/body正确，CLEAR/RESTORE无name，header/body同requestID和expected pointer。AskAgentStore:319-389持久原key、写锁、busy/pending门禁、context_changed刷新再让用户确认，结束activate以当前pointer为准。当前CI四操作/旧receipt/context_changed/写锁回归通过，原生确认实图可复核。 |
| A6 | passed | brief.md | 存档string分页、只读安全详情、还原新实体及无execution文件入口，不以path拼宿主URL/不重放grant。 | API:102-114原样opaque string续页；Store:206-225独立安全Detail DTO，Snapshot字段无live grant/宿主URL，路径拒绝绝对/穿越。Store恢复重绑新chat，AskView:167独立呈现null execution文件；导出只读投影不重复transcript/不恢复授权。当前CI string分页/安全详情/新ctx restore及null artifact契约通过。 |
| A7 | passed | brief.md | 个人说明owner版本编辑/清空/冲突核对、execution冻结、还原不覆盖，非后台管理权限。 | AskPersonalPromptView:101-143导航保存、空串可提交、409保@State草稿并显式UseCurrent；Store:294-317仅单调合并个人说明字段，不把迟到prompt响应切回旧context。API PATCH仅prompt/expectedVersion，无admin入口；当前CI冲突、旧bootstrap说明版本、冻结执行版本及UI编辑保存均通过。 |
| A8 | passed | brief.md | 403来源撤权清正文保profile与元数据、受限仍可CLEAR，旧brief只读和v2审批/最小receipt边界保持。 | AskConversationStore:735-773失权revoke清正文/文件/附件/观察，保同身份最小receipt核对不恢复读权；AgentStore:72-75保owner profile/metadata并受限只允许CLEAR。旧kind=brief canSend/canDecide/submit/transmitDecision明确门禁，retryDecision只GET安全receipt。当前CI restricted CLEAR、撤权、legacy只读与v2审批安全套件通过。 |
| A9 | passed | brief.md | Agent身份outbox冻结source/key/上下文，跨clear旧receipt只核对，异步网络写前后验证scope且不自动迁移旧pending。 | 主Agent journal命名agent-v3+agent.id并按身份绑定，Pending冻结source/id/expectedConversationId；Store:304-404跨await scope复验、旧receipt仅核对、不切active页面，retireForContextChange使旧异步失效。当前CI旧pending跨CLEAR不重POST、首snapshot绑定、quoted journal/nonce/fullbody和身份切换回归通过，未自动迁移旧队列。 |
| A10 | passed | brief.md | 正式71defs10case31step和负例/恢复/UI导航/来源/存档/亮暗键盘回归与CI截图IPA验证；不生产/模型/部署/旧队列/merge归档。 | 独立核对原CI47491352599 head精确ff7c7aa且5jobs success；原日志逐case482单元/38UI均passed及TEST SUCCEEDED。71defs/10case31step与17Delta body完整性本地检查成功；8原图独立实读且与ZIP byte/CRC相同；IPA结构/hash独立成功。不调用生产/模型/部署/旧队列，不accept/merge/归档；静态/真机边界列risks。 |
| A11 | passed | brief.md | U1：聊天主页无整条顶部导航；新版右上小菜单与身份块管理入口均为独立浮动控件，不产生固定顶行。 | AskView:66-95仅顶部identity overlay与topTrailing 44pt工具Menu，navigationBar隐藏；AskHeader横向胶囊不产生整条顶行。当前CI testAgentFloatingIdentityNativeInputAndManagementEntry断言navigationBars.count=0、viewport在块后，通过65.578秒；实图显示两个独立悬浮控件。 |
| A12 | passed | brief.md | U2：直接复用日报详情NativeSearchField原生UISearchBar与键盘Send，不再自绘多行框或额外圆形发送键。 | AskComposerBar:104-117直接复用与日报详情同一个NativeSearchField；UISearchBar minimal与returnKeyType.send，NativeSearchField:45-62分配原生内在高度，无额外圆形send。当前CI NativeSearchFieldSizing和键盘Send/UI dark AX同组件高度对照通过，未换自绘多行框。 |
| A13 | passed | brief.md | U3：左右气泡在对侧至少留约48pt，iPad最大内容列720pt、长Markdown不截断，不改Message身份/分段。 | AskUserBubble:20与AskAssistantTurn:33对侧Spacer>=48；AskView:234内容列max720、Markdown正文自然增高/代码横滚不截断，v3消息身份不改。当前CI gutter几何断言与长消息/Markdown套件通过；iPad720为源码约束，未宣称完成iPad真机尺寸测量。 |
| A14 | passed | brief.md | U4：44pt章鱼和名字横向排列为扁悬浮块，保留主题/动画暂停/AX且不遮正文。 | AskHeader:10-25明确44pt原AskAgentAvatar+名字横排胶囊，保留Theme/avatar原动画生命周期及AX按钮语义；AskView实测顶部留边，块不遮首条正文。当前CI头像/主题对比套件和普通/深色AX几何测试通过，独立实图无高卡片。 |
| A15 | passed | brief.md | U5：身份块是真正overlay，无固定全宽顶行，首屏动态留边且根Tab/输入安全区不变。 | AskView顶部真正.overlay与onGeometryChange实测高度、内容padding非固定safeArea顶行；ScrollView viewport延伸浮层后，只有自身Button/Menu截获。根Tab原生、输入在安全区；当前CI普通及深色AX viewport断言通过，实图可见气泡滚经底部与独立悬浮输入/Tab。 |
| A16 | passed | brief.md | U6：复制分享仅长按当前气泡显示原生菜单，常驻操作行移除，原文和消息分段不改。 | AskView:159移除timeline replyActions，双方Bubble仅.contextMenu调用AskReplyActions；Copy/Share取当条message.text，不拼整轮或改服务器分段。当前CI testMessageActionsAppearOnlyAfterLongPress通过29.960秒，保双方长按/无常驻按钮断言。 |
| A17 | passed | brief.md | U7：正常请求取消/页面切换不显示断网，首载和重试不闪旧错误，真实请求失败仍给原因与重试。 | 两Ask transport将CancellationError/URLError.cancelled原样取消，Store handle忽略正常取消；AgentHome showingActivationResult+loading不在未知首载先显示错误，AgentStore.activate重试开始清旧error，真实transport失败仍保错误/重试。当前CI取消两窗口/并发重入/Hosted初载/真实networkConnectionLost回归通过；不把静态图冒充逐帧首载录像。 |
| A18 | passed | brief.md | N1：双方气泡长按有原生只读文本选择，中文/Emoji选区可复制，不恢复常驻操作行或编辑已保存消息。 | AskReplyActions双方菜单含选择文本；AskMessageSelectionView原生UITextView isEditable=false/isSelectable=true，Range(NSRange,in:String)安全处理中文/Emoji，无保存消息编辑。当前CI选择/引用UI通过51.373秒；原图实际显示中文选区手柄及系统拷贝菜单，代码与同一CI支持Emoji安全选区。 |
| A19 | passed | brief.md | N2：回复引用整段/选中文字，输入区可取消；正文携带引用且沿原MessageRequest发送，作用域/长度/草稿保护及稳定请求不回退，不将普通文字当审批。 | AskMessageQuote仅本地metadata转为可见blockquote正文；Composer卡有独立×取消，Store.send核对conversation/完整UTF16长度、保草稿，原MessageRequest不增replyTo字段，unknown retry复用冻结nonce/text/source/context。当前CI quoted send/nonce/journal/超限与过期quote负例通过；实际UI先选区回复再取消、整段回复发送成功，未作审批决策。 |
| A20 | passed | brief.md | N3：输入/来源/引用及原生Tab视觉悬浮无全宽底托，viewport不被固定底行截住，动态留边确保末条完整可滚出，亮暗/大字/键盘覆盖。 | AskView:57底部overlay而非safeArea固定footer，Composer无全宽底色，来源/引用为独立材质、Tab系统背景hidden，实测composerHeight转滚动padding保证末条滚出；原图显示透明浮底且消息在控件后继续。当前CI亮色viewport/Tab几何及dark AX/source/keyboard几何通过；双引用stack动态高度由源码核对，真机组合测量未冒充完成。 |
| A21 | passed | brief.md | N4：右上浮动小菜单可全文查找当前聊天并跳到旧消息，完整分页不限最后80条；上下文/身份变化不定位旧结果。 | 右上Menu进入原生search；readCurrentRecord(stable:false)/AskChatReader从0遍历全部六游标而非80条窗口，结果回传id+context，locate refresh后核对当前ctx并扩大visibleMessageCount再scrollTo。当前CI 140条UI命中并实际跳历史第1条38.748秒通过，独立原图可见第1条；身份/context变化不能发布旧record。 |
| A22 | passed | brief.md | N5：当前聊天与存档均可导出全量公开Markdown并走系统分享，不漏分页/伪装含文件备份，不导出未确认项或内部状态，失权/中途切换/失败不产出冒充完整的文件。 | AskChatReader完整分页、停滞/重复seq/变化/32MiB失败关闭；仅allowlist公开消息/审批摘要结果/来源文件引用，过滤system/raw activities/transcript/private prompt/grant，未确认pending/decision阻止稳定导出。Store每await及最终owner/ACL epoch重验；临时UUID受保护md原生分享并完成清理。当前CI250条分页/泄露sentinel/ACL最终GET/身份变化/只GET两类导出通过；两张原生分享实图独立核对。 |
| A23 | passed | brief.md | N6：身份块打开原生管理页，编辑个人说明/存档/清空可用；清空先提醒，用户可选原子存档并清空或明确直接清空，确认绑定上下文且busy/未知结果不隐式重发。 | 身份按钮navigationDestination进入AskAgentManagementView；提示词导航保存、SAVE不清空，CLEAR原生确认给存档并清空ARCHIVE/直接CLEAR/取消并提示先存档。Intent保存当前conversationID、perform门禁busy/unknown稳定key不隐式取消/批准。当前CI旧确认不清新ctx及四操作套件通过，管理UI44.069秒和清空三选项原图匹配。 |
| A24 | passed | brief.md | N7：管理页存档完整分页、进入前提示先保存，明确确认后还原为新聊天并保留安全副本/个人说明，不重放授权；取消不改变当前上下文。 | 管理页LoadEarlier调用opaque cursor直至无更多；选择存档先原生建议保存并说明新聊天/安全副本，取消无mutate，确认RESTORE绑定原ctx，由API创建新实体而非重放。prompt保留，原快照不变；当前CIrestore复制新ctx与安全投影/个人说明契约通过，原进入确认图有建议和副本语义，UI取消流程通过。 |
| A25 | passed | brief.md | N8：无正式接口的删除入口统一提示“服务暂不支持”，不发猜测DELETE、不移除本地条目/假报成功；其它不支持能力同一提示，真实权限/忙碌/断网/数据错误不被掩盖。 | 管理菜单/滑动删除仅unsupported=true，无DELETE请求/本地remove调用；service.unsupported本地化为服务暂不支持，UI实际点删除并断言原行仍在。405/not_implemented与busy/ACL/network/protocolMismatch分开映射，不吞真实故障；当前CI MissingInterface与KnownMissingSave后CLEAR回归及管理UI均通过。 |

## 检查

| Agent 报告的检查 | 结果 | 执行与证据 |
| --- | --- | --- |
| 复用原CI：xcodebuild test -project ReachNews.xcodeproj -scheme ReachNews -destination platform=iOS Simulator,id=FE61C4DB-7440-4613-A51B-6AC55AECDDB9 -resultBundlePath build/TestResults.xcresult -only-testing:ReachNewsTests CODE_SIGNING_ALLOWED=NO | passed | CI cwd /Users/runner/work/reach-news/reach-news，run47491352599 head ff7c7aa；独立读取/var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/management-final-unit.log:154,4434-4441，482逐case passed/0fail/TEST SUCCEEDED。五jobs身份JSON /var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/ask-final-47491352599.json，merge基线a6daa为候选祖先，无失效源码差异。 |
| 复用原CI：xcodebuild test -project ReachNews.xcodeproj -scheme ReachNews -destination platform=iOS Simulator,id=FE61C4DB-7440-4613-A51B-6AC55AECDDB9 -resultBundlePath build/UIRegression.xcresult -parallel-testing-enabled NO -only-testing:ReachNewsUITests CODE_SIGNING_ALLOWED=NO | passed | 同CI cwd与候选；独立读取/var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/management-final-ui.log:5760-5774，38逐case passed/0fail/TEST SUCCEEDED，包含选择/取消/引用51.373秒、旧140条查找38.748秒、管理44.069秒、两类Markdown原生分享和dark AX键盘24.107秒。 |
| 本地独立Python JSON结构/正式产物与候选证据核对 | passed | cwd /var/lib/dsh/reachnews-client/.worktrees/ask-agent-v3-client；实际断言HEAD、所有五job candidate、482/38原日志逐case；生产descriptor与正式Schema71defs完全相等、fixture10case31step、17Delta body与目标Spec完全匹配，普通源码diff空。输出 dist/session-resume/verify-agent-management-final-evidence.json。 |
| 本地独立原截图read_image与zipfile bytes/CRC核对 | passed | cwd /var/lib/dsh/reachnews-client/.worktrees/ask-agent-v3-client；read_image实读/var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/selected-ui-47491352599/现成8原图（原生选区、引用、管理、清空、进入、旧消息定位、两类导出）；完整原截图ZIP testzip成功，按manifest对应entry逐图bytes/length/CRC相等，非重绘或旧候选替代。结果见独立evidence.json originalScreenshotMatches。 |
| 本地独立IPA hashlib/zipfile/plistlib/Mach-O结构核对 | passed | cwd /var/lib/dsh/reachnews-client/.worktrees/ask-agent-v3-client；交付 /var/lib/dsh/reachnews-client/dist/ReachNews-connectors-ff7c7aa.ipa 与原run外层artifact内ReachNews.ipa逐字节一致。2615284bytes SHA256 e7ca266c0d718257d6f9bbf6c4c63724b0acbbad5826e560aa7c228e8f0ffcbf，CRC/Payload/Info.plist com.tangsong404.reachnews 0.0.1(10008)/arm64 MH_EXECUTE、0755与无代码签名实际成功。 |

### Builder 报告的证据

以下为 Builder 报告，不等同于 Runtime 检查凭据或独立验收结果。

- Exact candidate GitHub Xcode and five jobs: passed — run47491352599 head ff7c7aa7c87d1bf7d67b9ab8327b2bd8b0c7b2b0，Unit/OfflineUI/Visual/DeviceIPA/Android全部success；/var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/ask-final-47491352599.json
- Actual iOS unit regression: passed — 482 tests 0 failures；management-final-unit.log。同真实源，包含quoted nonce/fullbody、legacy journal、全量分页/安全投影/ACL最终发布/scene恢复/hosted页面6.848秒回归。日志在helper worktree dist/session-resume。
- Actual iOS UI and original screenshots: passed — 38 tests 0 failures；management-final-ui.log。选择/取消/引用51.373秒、存档导出33.736秒、全文140条定位38.748秒、管理页44.069秒。已读same-run selected-ui-47491352599原图，ZIP explicit range length+CRC通过，不以旧840/37图替代。
- Unsigned IPA structure and hash: passed — /var/lib/dsh/reachnews-client/dist/ReachNews-connectors-ff7c7aa.ipa 2615284bytes SHA256 e7ca266c0d718257d6f9bbf6c4c63724b0acbbad5826e560aa7c228e8f0ffcbf，Artifact15920717588，CRC/Payload/executable/Info.plist有效 com.tangsong404.reachnews unsigned0.0.1(10008)，已present。
- Current working diff whitespace: passed — git diff --check 当前工作树通过；仅docs/ask-agent-v3-verification.md为未提交交付说明，源码均已提交同候选。
- 已知限制: Linux没有本地Swift/Xcode，不将静态检查算编译；使用上述真实GitHub Xcode。
- 已知限制: 本轮不生产/真实模型联调、不改后端/部署、不迁移或重放旧队列、不merge归档；API文档已注明23acfbd生产v3，非本轮独立生产观察。
- 已知限制: 当前无删除API按用户明确决定仅弹服务暂不支持，不本机隐藏。Markdown含公开聊天/审批摘要结果/来源文件引用，不打包附件或原始内部状态。
- 已知限制: 保留a5/ec启动失败、2dc/889 AX/marker失败、18bffc7宿主10秒/新2控件失败与840/34历史绿灯记录，不冒充当前检查；生成Spec末尾空行提示若全基线diff检查出现属已保留非功能格式风险，未把该额外检查改passed。
- 已知限制: 静态截图不代首载逐帧录像、真机/iPad测量。独立Verifier以原Run实际scope25逐条判定，本文不先替代独立结论。

## 阻塞项

- **user**: Verification passed; user acceptance is required before Archive. — next: `await-user`

## 风险与跳过的工作

- 可选全基线空白检查 git diff --check 714127d ff7c7aa7c87d1bf7d67b9ab8327b2bd8b0c7b2b0 实际exit2：docs/comet/changes/ask-agent-v3-client/specs/ios-client/spec.md:419 new blank line at EOF。未修正式生成文件、未把该可选失败列为passed/必需检查；当前工作diff --check实际exit0。
- 本轮Linux未本地执行Xcode/模拟器，编译与482/38结果复用精确同候选真实GitHub CI原日志，不是本会话重跑。截图是iPhone17 Pro模拟器静态取证，不代真机/iPad实测、首载逐帧录像或所有大字+双引用+键盘组合测量；iPad720/动态stack约束以源码核对。
- 交付为unsigned IPA，CRC/Payload/arm64可执行/Info.plist/hash通过不等同已签名安装。API文档已注明23acfbd由其它授权任务部署，本轮未独立生产联调/真实模型验证，也未改后端或部署；不推断线上可用性。

## 之前的迭代

| 目标周期 | 迭代 | 尝试 | 结果 | 未解决项 | 摘要 | 完成时间 |
| ---: | ---: | ---: | --- | --- | --- | --- |
| 1 | 1 | 1 | fail | A2, A5, A8, A10 | 独立只读验收完成：A1/A3/A4/A6/A7/A9 passed；A2/A5/A8/A10 failed。正常离线接入、既有CI和IPA证据有效，但SSE严格DTO路径、context_changed恢复、旧brief只读门禁与正式Spec/Delta覆盖存在具体缺口，当前候选不通过。未accept-result/归档/merge。 | 2026-12-04T11:52:23.687Z |
| 1 | 2 | 0 | recovery | — | 用户明确四项UI修订并说入口再说其它先做：去聊天顶部导航和右角，仅中间横向44pt章鱼+名字悬浮块；直接复用日报NativeSearchField键盘发送；双方气泡对侧留白；修底部避让。管理入口暂缓不新增。沿原V3范围和已有修复补完整Delta正式目标，旧Run代码与证据不丢，无running写者。 | 2026-12-04T13:04:27.016Z |
| 2 | 1 | 0 | recovery | — | 用户明确新增U5-U7并澄清顶部整行占位而非底部Tab：真正浮层、复制分享仅长按、取消请求不误断网/首次加载不闪旧错误。原v3+四UI与安全修复保留，管理入口仍暂缓。 | 2026-12-04T15:52:44.373Z |
| 3 | 1 | 1 | pass | — | 独立只读正式Verify完成：当前候选cd47c60a619777945696be4fe112f9d212a00bdb，全部A1-A17 passed；前轮A2/A5/A8/A10及预检outbox/prompt并发/取消窗口已由当前源码与对应真实Xcode回归核实。用户授权的U1-U7及入口暂缓已按最新范围验收。记录仅1个非阻断格式风险（目标Spec尾空行），未把失败格式检查计为通过。未接受结果、未归档/merge/生产操作，等待用户接受当前结果。 | 2026-12-04T18:31:10.809Z |
| 3 | 1 | 1 | recovery | — | 用户新增明确范围：长按选择文本/引用回复，透明底浮动输入与Tab，右上小菜单聊天查找与全量导出，头像名字块打开提示词/存档管理页、清空前提醒存档、存档列表删除/进入前确认/导出。保留上一候选cd47c60的17项通过及460/33实际证据，不accept/归档。删除契约现无DELETE且存档不可变，需要确认服务端扩展授权；清空前存档是强制还是提醒待确认。沿同Run回Shape后登记决定。 | 2026-12-05T01:33:57.085Z |
| 4 | 1 | 1 | pass | — | 独立只读正式Verify完成：精确候选ff7c7aa7c87d1bf7d67b9ab8327b2bd8b0c7b2b0，A1–A25逐项passed，requestReview aligned。独立读取正式brief/完整目标Spec/Delta及当前源代码，核对真实CI482单元/38UI、8原图与原ZIP字节CRC、71defs/10case31step、17Requirement和最终unsigned IPA。保留可选Spec EOF空白失败及模拟器/未生产联调边界，不accept/归档/merge，等待用户接受当前结果。 | 2026-12-05T07:48:06.345Z |



## 结论

独立只读正式Verify完成：精确候选ff7c7aa7c87d1bf7d67b9ab8327b2bd8b0c7b2b0，A1–A25逐项passed，requestReview aligned。独立读取正式brief/完整目标Spec/Delta及当前源代码，核对真实CI482单元/38UI、8原图与原ZIP字节CRC、71defs/10case31step、17Requirement和最终unsigned IPA。保留可选Spec EOF空白失败及模拟器/未生产联调边界，不accept/归档/merge，等待用户接受当前结果。
