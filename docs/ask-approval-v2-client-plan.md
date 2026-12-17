# Ask approval v2 客户端接入方案（待确认）

日期：2026-12-03；客户端基线a37e9a2。来源：后端ask-approval-v2-api.md、完整Schema及13组合成fixture。本文不是实现/部署/生产联调结论，旧handoff建议不能覆盖正式v2契约。

## 本轮目标

把现有会话内审批改成智能体执行的授权等待点：请求简洁呈现 → 用户同意/拒绝 → 后端持久化决定并恢复原执行 → 等待真实动作结果 → 模型继续。保留动画头像占位、双方气泡、自然分泡、消息下工具状态、新建无tabBar及既有权限/幂等/文件边界。

## 与当前客户端的必要变化

### P1 协议探测与上线隔离

snapshot识别protocolVersion=2和capabilities.approvalContinuation=true后才启用v2审批。capabilities.askPromptEditable仅为后台能力，不添加mobile提示词编辑入口。后端文档明确v2未部署、production仍v1，故先离线fixture开发与验证，不生产调用、不部署。

遇到v1：普通私人Ask对话能力保持原v1行为，但不让旧200直接Proposal被当作v2续跑回执，不提供会误称模型继续的审批入口；明确新审批暂不可用，不向旧decision端点提交v2请求。不回退早期201同步answer或无作者共享历史。版本/能力不明不批准。发布切换另行核对，测试IPA明确版本门槛。

### P2 模型与持久实体

Message增加kind/proposalId/decision，可信approval_decision为后端创建的user消息，按id/seq去重，不在客户端伪造“同意”气泡或自动POST普通聊天。Execution增加waiting_approval/waitingRequestId/resumeReason/leaseUntil；waitingRequestId残留不代表仍在等待。

Proposal增加toolCallId/summary/target/effects/warnings(code,message)/version/decision/actionStatus/appliedAt，result明确v2工具结果envelope和retained legacy分支。legacy无toolCallId不允许v2审批。ActionStatus与proposal.status/执行状态分开，approved/appliedAt非空均不能推断成功，只有真实succeeded结果可显示成功。完整DecisionReceipt与MinimalReceipt分开类型，最小回执不能覆盖完整私有Proposal。

### P3 简洁审批UI

删除“查看变更”和独立diff详情页，审批是正常助手气泡中的简短summary与轻量同意/拒绝操作，不再堆标题/目标/重复字段。完整呈现服务端effects及warnings中实际授权内容，长prompt/tone不硬截、不正则删风险/回复；空间不足自然换行滚动，不擅自改参数。既有原生最终确认保持，重要副作用简短提示，不新增长页面。

批准/拒绝提交只锁该请求，聊天输入持续可用。202显示“决定已记录／等待继续”，不称业务完成。由服务端决定消息显示赢家的真实decision，即使自己点击了相反选项也不能显示本地选项。过期/拒绝/失效/执行失败/跳过分开，停止后不可批准。

### P4 决定发送与未知结果恢复

每次决定持久保存proposalID、conversationID、身份作用域、decision、固定requestId及expectedVersion。body/header一致；不发送userId/toolCallId/executionId/payload。只消费202完整DecisionReceipt，不接受旧200成功体。重复点击/丢响应/重入用同key原绑定核对，不生成新UUID猜测；409 request_id_conflict与proposal_version_conflict等有明确原因。

202可能是过期/失效终态且decisionMessage/execution为空，必须看code和实际实体。receipt是冻结副本，先按version与execution时间/已知更新合并，随后全量snapshot校正；旧queued回执不得把已succeeded/failed状态回退。不能因为receipt.reused认定新动作已执行。

### P5 等待/恢复/停止的会话呈现

waiting_approval不显示三点或“正在思考”，显示本次审批；queued恢复为等待继续，真实running才显示三点/工具状态。hasWork、取消、Stop覆盖waiting执行，但waiting不被当running。后续普通消息可持久排队，不越过未决授权，不声称实时steering。决定消息属于同execution但不是原触发messageId：审批卡只出现一次，恢复状态关联最新可信决定下的回复位置，不在每条“同意”消息下面重复卡。

后端负责提案后暂停与避免长篇复述，客户端不截掉模型文本伪装暂停。模型恢复生成的真实assistant消息按正常气泡展示，无本地假回复。

### P6 SSE/快照防回退

继续六独立游标从0分页至hasMore=false；rowid只代表新增实体，不能当updatedAt同步游标。扩展execution.waiting_approval/resumed与approval.requested/decided/action_*事件：完整实体按ID/version更新，短patch只改明确字段，缺字段不清空。action_succeeded可包含完整Proposal或MinimalReceipt，独立判型；action_started事件只是临时running提示，重连按全snapshot实际数据。

不从type后缀机械推断成功；proposal.*审计兼容事件不等于新版工具结果。access.revoked无event ID必须立即处理，不能推进持久cursor或依赖它前最后事件一定可读。SSE正常EOF、断线、前后台恢复不重发消息/决定。

### P7 失权后的最小结果核对

发决定前在受保护outbox保留最小恢复句柄（身份绑定的conversation/proposal/requestID/version，不保存私有preview/summary）。普通snapshot/decision/files404或access.revoked立即清除私有消息/卡片/预览并取消下载，只允许调用固定receipt端点核对该用户已有请求。不能继续读日报/文件，不恢复私有缓存，不调用模型或批准。

MinimalReceipt只展示安全成功/失败/跳过及必要ID，source access loss成功显示“操作已完成，已无权访问本篇对话”；未知或receipt失败显示待核对，不重放动作。重登/换账号使旧句柄与迟到结果不可见，receipt404不猜原因。已主动导出的文件不能远程撤回。

### P8 验证与非目标

使用给定fixture全13case覆盖waiting、批准排队与真实成功、拒绝跳过、过期、停止、撤权、source失权最小回执、同key重用/冲突与版本冲突；case独立不串作同链。用原JSON作为测试资源而非手写猜字段，补负例与多页/乱序/冻结receipt/身份变化/未知重试。Schema及nullable完整字段用可用工具真实验证，不安装依赖、不称旧Draft4为原生2020 validator。

运行新iOS单元与UI（简洁卡、无查看变更、等待不转圈、点击决定到真实后端user气泡、queued不假成功、恢复工具/最终回复、源失权清理、动画头像/暗色AX），实际截图与IPA校验后交付离线接入版。真实后端v2未部署/未联调明确保留，不修改后端/生产/后台prompt、不merge归档、不更改其他频道与账户行为。

## 实施结构与先后

单Run顺序Build，不拆Child：API/模型/Store/导航强关联，多个写者不值得。

- AskConversation.swift：新实体/结果union/回执/版本能力。
- AskAPIClient.swift：v2 decision body/header/202、固定receipt GET及错误码。
- AskConversationStore.swift、AskPendingJournal.swift：决定outbox、事件合并/等待/撤权清理与安全回执；保留普通消息幂等。
- AskInlineContent.swift、AskView.swift：轻量审批、无详情、waiting/决定消息/结果；头像组件保持。
- 删除不再使用的AskProposalDetail，保留附件预览/安全分享组件。
- XCTest资源中的Schema/fixture、DTO/Store/事件/权限测试、UI fixture及双语。

## 待最终方案确认

以上按正式v2契约先离线开发，生产仍v1，不请求本轮部署权限。后端未就绪不阻止本地实现，但不能宣称v2已线上可用。用户确认后进入原Run Build，后续正式动画素材仍可独立替换。
