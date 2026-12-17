# 私人 Ask iOS 客户端接入方案（待确认）

日期：2026-12-03。基线：客户端 bf630ba。用户要求依据两份指定文档推进，并明确沿用当前目录及分支；沿原 Native change brief-heading-track 修订 Ask，不创建另一所有者，不初始化、不改后端、数据库、部署或凭证。本文是客户端方案，不是部署或验收结论。

## 1. 来源与优先级

- 后端实际契约：`/var/lib/dsh/reach-news/docs/ask-backend-api.md` 全文231行。
- 产品设计：`/var/lib/dsh/reach-news/docs/ask-ui-design.md` v1.1 全文387行。
- 最新用户决定与项目规则优先；API实际字段/状态优于UI概念示例；来源覆盖表存于当前brief。
- 用户于2026-12-03明确确认新接口已部署，覆盖两文档的旧部署状态；这不是客户端已联调通过的证据。本轮先隔离fixture/协议测试，再按合法测试条件核对真实新接口，不擅自部署、不用旧answer协议fallback。
- UI提及多阶段消息/steering：实际API仅完整助手message事件与FIFO后台队列，不伪造阶段助手文本、token流或实时转向。
- UI中的Citation/选项问题是概念实体；实际messages仅text等。呈现真实消息和安全Markdown链接、本篇历史来源独立入口；不虚构结构化引用卡或把全部素材当每条回答的依据。文件/提案依实际executionId关联。
- 提案preview当前未给订阅创建者/公开状态字段，且源撤订的失权warning不足：显示实际提供值；根据本篇channelID与操作可可靠提示失权风险。缺字段不得猜。必要字段补充为真实联调核对项，不声称已完整满足UI稿的该子项。

## 2. 用户可见行为

### 私人会话与消息（K1–K4）

- 从日报右上Ask或底部提问进入；按当前身份×具体briefID恢复同一私人会话，重新生成brief新会话。首次GET不启动模型。
- 不读、不迁移、不显示旧无作者sessions/asks；不按owner猜归属。
- 用户靠右、助手靠左；延续本App字号、亮暗色、紧凑密度，无原始日志/工具JSON/内部路径/思维链；消息可选中复制，安全http(s)链接沿用本App原生内嵌Safari。
- 输入工作中持续可用，多行合理增长；发送与停止独立，不互相替代，不展示无实现的加号/上传/语音入口。无底部固定通栏大按钮。
- 同一消息固定requestId，POST202只表示持久接收；收到真实message/execution后合并，清除这一条对应草稿，不覆盖发送期间新输入。未知结果先查快照按requestId核对，安全重试保留同key同文本，不换UUID盲发。
- 工作中新消息如实“已接收/排队”，不称已改变当前执行；不能用模型文本或用户自然语言批准业务。
- 初始快照按六个独立游标读完hasMore再定位最近；消息seq合并、实体ID更新。用户在底部才跟随，向上阅读保锚点并给回到底部入口，返回重入不重发初始问题。

### 状态与恢复（K5–K7）

- 顶部保留关联日报标题/历史来源图标及简短真实状态，点击返回日报或打开工作面板。
- 新增可注入SSE传输，Accept text/event-stream+当前mobile Bearer；持久事件序号可跳号，增量UTF8/CRLF/多行data/注释心跳，有限帧大小。
- 正常25秒EOF/网络断线/后台只结束观察，不取消任务；带after/Last-Event-ID恢复，前台/重连补完整快照校正。JSON events轮询可作为同新协议降级，不是旧占位fallback。
- 实体rowid分页只负责新增，旧执行/提案状态靠事件局部更新或从0分页全快照校正；快照与新event有水位/generation保护，旧响应不覆盖新状态。
- access.revoked不依赖event id过滤，立即清可读内容、关闭工作/文件预览，停止观察；401沿既有会话处理，404不当空历史。换账号/token/origin或brief，旧异步结果不回填。
- Stop默认只停止当前running执行，面板提供逐项取消排队任务；无bulk停止暗示。cancelRequestedAt显示正在停止，等待真实cancelled；已完成业务不自动撤销，失败/interrupted不自动重播模型。

### 工作面板与业务确认（K8–K11）

- 顶部入口打开原生近全高sheet，分段活动/待确认/文件；关闭面板不取消执行。
- 活动按真实状态/简短可读标题，详情只显示实际安全摘要、时间、公开字段和错误；无资料不编造已读取数量或实时来源查询。读屏更新节流。
- 确认提示和面板共用同proposal ID。七操作：创建/编辑/删除频道、订阅/撤订、创建/取消跟踪；创建private/disabled默认必须显式呈现，不自动补授权来源/时间表。
- 详情显示固定preview的目标ID/名、逐字段before/after、sources、schedule/timezone、enabled、quota和warnings中实际相关部分；跟踪取消只暂停自有follow，不混为删除或撤订。
- 导航/行内确认或拒绝入口，最终原生alert；只POST proposal decision approve/reject，不在客户端另发普通channel API代替批准。无始终允许/任务全批。
- 提交中仅锁该提案，不锁聊天；15分钟过期/invalidated禁用；status approved和execution.completed不等于业务成功，展示result实际结果。超时未知先取状态核对，不盲重发。
- 批准撤订/删除当前日报源频道可能200成功后404失权：先如实记成功后遮蔽退出，不重发；已导出的文件无法远程收回，不声称已收回。

### 文件与引用（K12–K14）

- 仅展示后端注册artifacts快照（id/conversation/execution/name/mime/bytes/time），不是所有工作文件；不暴露宿主路径。snapshot修改原文件不变。
- 构造固定授权文件端点，mobile Bearer读取bytes后受控UTF8纯文本预览/系统分享保存；HTML也只当文本，不执行WebView，不把Bearer塞Safari URL或外部分享链接。
- 文件<=2MiB、名称安全化，跨会话/权限404先核对会话与单附件状态；撤权/换账号取消下载并清未导出临时副本，用户主动保存副本无法撤回。
- 本篇历史来源与归档素材复用已有只读链路，不替换为频道当前配置；已删连接器历史可读，但Ask无连接器列表/包/脚本/执行工具，无来源凭据、Shell、上传、搜索供应商替代。
- web_search search_not_configured如实不可用，但不禁整场Ask；无假搜索动画或伪造引用。模型真实文本链接不冒充已核验证据。

## 3. 工程范围与顺序

紧密共享同一Ask状态、API及导航，保持单一Run/顺序写入，不拆并行Child。可独立只读审查安全和UI，不在同目录多Agent写。

1. 新Ask领域模型/DTO/独立API（快照/202/取消/审批/文件）和可注入SSE/parser，删除旧Ask占位消费路径。
2. 新私人会话Store：身份generation、六游标、事件reducer/快照校正、稳定requestId/未知回报核对、停止、撤权清理。
3. Ask聊天重构：持续输入、Stop、顶部日报状态、滚动锚点和完整消息，删除空加号/旧确定性提示/伪全量引用。
4. 活动/确认/文件原生工作面板、真实preview与decision、纯文本附件及安全链接。
5. 单测/可控SSE HTTP桩/离线UI多身份和边界，真实模拟器截图与CI；用户确认后端就绪，真实账号联调使用合法测试身份，缺凭证时明确未做，不猜值、不改后端/生产数据，实际验证后交付IPA。

预计修改/新增：`ReachNews/Domain/AskConversation.swift`、`ReachNews/Data/AskAPIClient.swift`、`ReachNews/Data/DTO/AskDTOs.swift`、`ReachNews/Data/AskEventStream.swift`、`ReachNews/State/AskConversationStore.swift`、`ReachNews/Features/Ask/AskView.swift`与工作面板/确认/文件子视图、`AppEnvironment.swift`、旧`DetailStores.swift` Ask区、双语strings、Ask单测/UITestLaunchFixture/UI测试。最终路径以Build实际最小结构为准，不复制后端实体到客户端权限引擎。

## 4. 验收映射（提案K1–K16，非已执行）

- K1：当前用户×brief隔离、同篇恢复/新篇独立、GET不启动模型、旧共享数据零fallback；两用户/换账号迟到结果测试。
- K2：快照6独立cursor>100、升序全读取、ID/seq幂等、未知字段/事件兼容，不混cursor。
- K3：POST202持久接收/固定requestId/同key重用与409/429；发送失败/未知保留草稿并先核对，期间新草稿不被清掉。
- K4：运行中可连续发送与FIFO排队，重入不重复initialQuestion；无本地假assistant或token拼流。
- K5：SSE真实事件、多行/CRLF/heartbeat/跳号/重复、25秒EOF/断线前后台恢复、事件局部更新与快照竞态保护。
- K6：明确Stop running与逐queued取消、cancelRequested→cancelled、不以关流停止、不重放interrupted、不撤回已完成业务。
- K7：401/404/access.revoked/账号切换遮蔽内容、旧异步不回填、附件关闭清理，服务端权限权威。
- K8：顶部关联/轻状态、三工作页、活动真标题/详情/安全输出，不以活动完成称业务完成。
- K9：七操作固定preview正确目标/diff/来源/时间/配额/风险；缺字段不造，follow与subscribe/delete语义区分。
- K10：同提案单授权、用户原生alert后decision HTTP；双点/旧卡/过期/版本失效/拒绝/未知先核对无重复效果。
- K11：批准当前源撤订/删除成功后404按成功+失权呈现，不重发；聊天输入不被提案提交锁住。
- K12：注册附件受控下载/纯文本HTML/安全文件名/跨用户隔离和权限撤销，快照不可变，无任意URL或路径泄露。
- K13：真实消息安全Markdown链接/历史来源独立入口，不虚构结构化citation/问题选项、无来源工具/凭据。
- K14：搜索明确不可用，暂无上传/语音/模型选择/全局对话/浏览器远控，无功能空壳。
- K15：短长消息、亮暗/AX/键盘/44pt/ReduceMotion/可复制；底部才自动滚动、上读不拉走、恢复保锚点。
- K16：保护非Ask业务，真实单测/UI/截图/CI/IPA，未部署/未联调如实不通过；后端/生产/merge/归档均不擅改。

## 5. 已确认决定与联调边界

- Q1已解决：用户确认“新接口已部署”。可推进客户端实现和新协议验证；不回退旧共享占位、不冒充实际联调已完成。
- 后端缺UI指定的订阅创建者/公开状态preview字段、结构化Citation/问题选项协议。本版只渲染实际契约，完整字段补齐/脱敏实例待联调；不把缺项偷偷标为已实现。若要求这些结构化能力本版必须上线，需要后端先补契约。
- 用户已确认完整Shape并进入原Run Build149：Stop只停止当前running，逐queued在工作面板取消；Ask安全外链沿项目原生Safari。
- 用户后续明确选择“先交付客户端，真实联调明确未做”。本轮交付以隔离协议/安全/UI回归、实际截图及IPA校验为依据；真实双用户、线上SSE、七类业务权限与配额联调未完成，作为已接受的交付限制保留，不用旧共享历史或真实业务批准补证据。
