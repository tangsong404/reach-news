# 目标与用户批准

## 最新交互纠正：真正浮层、长按操作、首次进入无错误闪屏

用户新增明确要求并在结构化澄清中选择：还存在的“导航栏”指顶部悬浮块外整行占位，而非底部四Tab。以下覆盖旧的固定顶行/常驻操作行要求：

- U5：顶部仅横排44pt章鱼+名字悬浮块，使用真正overlay，不把身份块作为VStack/safeAreaInset内的固定全宽顶行；只有块自身材质，无全宽顶栏/右角。会话初始top padding按块实测高度留出，不固定保留一整行；滚动时内容可经过浮层，根Tab、输入避让继续保持，浮层不截获会话触摸。
- U6：气泡下方不常驻复制/分享按钮，改为长按气泡触发原生contextMenu；复制/分享当前气泡的真实原文，保留安全链接/复制反馈，不造重新生成或授权操作。双方气泡均可长按，旧的常驻replyActions UI被替代，消息身份与分段不改。
- U7：页面首次加载/重入不先显示No network或无版本错误再进入正常内容。区分CancellationError/页面取消与真实传输失败，不把正常取消映射断网；加载未完成前显示ProgressView/已有内容，真实请求完成后若确实断网仍给错误与重试，不靠任意延时隐藏错误。重试期间不闪旧错误。


## 2026-12-04 最新UI纠正（用户已明确“入口再说，其它先做”）

本节覆盖历史布局/菜单/输入要求，不改v3数据协议与消息身份。当前可见UI：

- U1：聊天页不显示顶部整条NavigationBar，也无右上按钮，只保留顶部中间悬浮身份块；保留四个系统根Tab，不自画/下移底栏。正文与输入均按系统安全区避让，不压在Tab下面。由日报进入保留系统侧滑返回能力，不擅加右角管理入口。
- U2：输入直接复用日报详情同一个NativeSearchField（UISearchBar minimal、56pt尺寸、键盘Send），不再自绘胶囊/多行UITextView/额外发送圆钮。保留实际source引用chip与移除行为；当前v3没有附件capability，不新增假上传。
- U3：助手左气泡右侧至少留约48pt对侧空白，用户右气泡左侧同样留白；iPad内容最大720pt，宽度约束不硬截长Markdown/代码/链接。只改宽度与对齐，不按段落拆泡/改消息。
- U4：中间悬浮块改图标+名字同一行，章鱼仍44pt；紧凑横向胶囊、保留主题/玻璃/减少动态，不沿用上下叠放的高卡片。身份块不遮住正文，无整屏材质拼接。
- 管理入口由用户明确暂缓，本轮不定义点击身份块的菜单或其它替代入口；隐藏原右上菜单。个人说明/存档API与已完成页面代码保留，不能宣称本轮提供新的可见管理入口。相关旧入口UI断言以本次明确新决定替代，功能安全仍由Store/契约回归验证。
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
- 正式71defs10case31step和负例/恢复/UI导航/来源/存档/亮暗键盘回归与CI截图IPA验证；不生产/模型/部署/旧队列/merge归档。

- U1：聊天主页无顶部整条导航栏与右上按钮，系统根Tab与输入安全区不遮挡正文；管理入口暂缓不新增替代。
- U2：直接复用日报详情NativeSearchField原生UISearchBar与键盘Send，不再自绘多行框或额外圆形发送键。
- U3：左右气泡在对侧至少留约48pt，iPad最大内容列720pt、长Markdown不截断，不改Message身份/分段。
- U4：44pt章鱼和名字横向排列为扁悬浮块，保留主题/动画暂停/AX且不遮正文。

- U5：身份块是真正overlay，无固定全宽顶行，首屏动态留边且根Tab/输入安全区不变。
- U6：复制分享仅长按当前气泡显示原生菜单，常驻操作行移除，原文和消息分段不改。
- U7：正常请求取消/页面切换不显示断网，首载和重试不闪旧错误，真实请求失败仍给原因与重试。
