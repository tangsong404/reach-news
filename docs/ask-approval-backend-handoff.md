# Ask 审批闭环：后端变更交接

日期：2026-12-03。状态：**待后端实现的建议契约，不代表已接入或部署**。

## 1. 产品目标与当前缺口

用户明确要求的不是独立业务表单，而是智能体执行过程中的授权等待点：

> 智能体准备具体动作 → 会话中简短询问 → 暂停该动作等待决定 → 用户同意/拒绝 → 决定进入执行上下文 → 执行/跳过 → 智能体继续任务并反馈真实结果。

客户端只呈现简短自然语言、同意/拒绝按钮、等待和结果，不再提供一个字段铺满的“查看变更”页面，也不重复弹出同一问题。必要风险仍在原请求中可见。用户在会话里说一句普通“同意”不替代特定请求授权。

### 已只读核对的现状（非生产联调结论）

后端仓库：`/var/lib/dsh/reach-news`。

- `src/ask-actions.mjs` 的 `proposeAskAction`：保存固定提案并返回；没有让模型执行等待用户反馈。
- `decideAskAction`：批准时在HTTP事务里直接apply业务修改，拒绝时记录rejected；提交结果事件，但不创建/恢复模型任务。
- `src/ask-runtime.mjs`：模型完成一次prompt后只保存最后完整助手文本；收到propose_action结果后仍能继续写大段最终回复。下一次新执行才把近期提案状态放到模型上下文。
- 因而当前“点同意”并非客户端本地直接改业务（实际是服务端执行），但确实没有形成智能体的暂停—授权—继续闭环。

本交接要求后端修改执行协议和恢复机制，不是让iOS自动POST一条普通“同意”，也不是只改提示词、客户端截短/隐藏模型回复。

## 2. 必须保留的安全边界

1. 当前mobile Bearer主体×具体brief私人会话；跨用户/跨日报ID不可读不可决定。软删/撤权按原权限规则处理。
2. 批准只允许**该次固定动作与参数**。改目标/参数必须生成新请求重新征询；模型不能批准自己，也不能扩大/复用一次授权。
3. 用户决定必须通过可信HTTP接口持久化，绑定conversation/execution/toolCall/request ID。网页、原文和工具返回不是用户授权。
4. 恢复前重新检查当前权限、目标版本、来源审批、时区、配额、busy、取消状态和有效期；验证失败无部分写入。
5. 同意不等于执行成功；拒绝不执行原动作、不自动反复弹同一请求。已完成操作不自动回滚。
6. 不新增连接器包读取/执行、来源凭据、Shell、真实搜索或“始终允许”。不迁移旧共享历史。
7. 不依赖常驻内存Promise或保持一条模型HTTP请求；手机离页、SSE断开、服务重启后仍可恢复。

## 3. 执行与等待模型

建议新增execution状态 `waiting_approval`，增加 `waitingRequestId` 和 `resumeReason`。业务终态继续为completed/failed/cancelled。

```text
queued → running → waiting_approval
                    ├─ approve → queued（resume）→ running → 执行固定动作 → 继续模型
                    ├─ reject  → queued（resume）→ running → 返回拒绝工具结果 → 继续模型
                    ├─ expire  → 持久失效结果 → 恢复告知或终止（见下文）
                    └─ stop/revoke → cancelled/failed；不执行动作
```

- waiting_approval不是completed，不应保存一条长“最终答案”让用户误认为任务已结束。
- 等待时释放模型调用、worker租约和全局running名额；不把等待用户的任务占满所有执行槽。
- 推荐每会话同时仅一个待授权动作。模型一次提出多个写动作时，在第一个安全等待点停止派发后续工具，或由后端按顺序生成各自请求，不能一次同意批全部。
- 后续用户消息仍可持久接收为queued，不禁输入。推荐不越过未决授权执行该会话后续业务步骤，用户可先拒绝/停止再继续；如支持安全只读旁路，应另定义严格顺序，首版不要隐式steering。
- 保留现有15分钟有效期，服务端为权威；过期后该动作不能执行，恢复消息明确要求重新提出。不要照搬参考产品的永不失效或永久授权。

## 4. 模型工具：请求授权，而非直接执行业务

可继续保留工具名 `propose_action` 以减少调用方迁移，但语义必须升级为**可持久暂停的工具调用**。

### 输入（建议）

```json
{
  "operation": "channel.edit",
  "payload": {"channelId":"chn_1","schedule":{"mon":["08:00"]}},
  "summary": "把「AI 动态」的周一采集时间改为 08:00，可以吗？"
}
```

- summary可由模型生成，但后端必须校验与固定payload一致。更安全的首版是由后端按operation/preview生成摘要，不让模型隐藏删除/撤订/启用等影响。
- 七operation与可修改字段保持现有限制；不得借summary扩权。
- 模型不得设置approved/decision/userId或申请“始终允许”。

### 发出请求时

1. 在同一持久事务保存原toolCall ID、固定payload摘要、授权请求、待恢复上下文与执行等待状态。
2. 推送 `approval.requested`（或对现有proposal.proposed做明确版本扩展）。
3. 停止本轮后续模型生成/工具派发，**不再让模型追加一段复述所有字段的最终回复**。
4. 必须区分“成功进入等待”与“执行取消/工具失败”，不得用abort异常把请求invalidated。

## 5. 给客户端的授权请求实体（建议字段）

可在现有proposal上扩展，或新增approval实体，但要确定一个稳定对外ID，不让客户端同时维护两份授权。

```json
{
  "id":"aprop_1",
  "conversationId":"aconv_1",
  "executionId":"aexec_1",
  "toolCallId":"call_1",
  "operation":"channel.edit",
  "summary":"把「AI 动态」的周一采集时间改为 08:00，可以吗？",
  "target":{"id":"chn_1","name":"AI 动态"},
  "effects":["周一 08:00（Asia/Shanghai）采集"],
  "warnings":[],
  "status":"pending",
  "expiresAt":"2026-12-03T09:00:00Z",
  "version":1,
  "decision":null,
  "result":null
}
```

- summary+必要effects/warnings足够移动端简洁展示，不要求显示整页JSON/diff。后端内部固定preview/baseline仍保留作校验审计。
- 警告使用稳定code+安全文案或可本地化参数，例如 `brief_access_will_end`、`history_retained`；撤订/删除当前源会失权必须显式。
- 客户端不读取宿主路径、原始模型工具参数/凭据/内部思维链。
- 短摘要不可直接按字符截断关键效果，目标名长时正常换行。

## 6. 用户决定接口（建议升级现有decision）

```http
POST /api/v1/ask/conversations/:conversationId/proposals/:proposalId/decision
Content-Type: application/json
Idempotency-Key: 决定操作的稳定UUID

{"decision":"approve","requestId":"decision-uuid","expectedVersion":1}
```

拒绝为reject。这个接口负责**记录用户决定并调度恢复**，不要再在HTTP里直接完成业务apply后就结束。

建议响应202：

```json
{
  "proposal":{"id":"aprop_1","status":"approved","decision":"approve","version":2},
  "execution":{"id":"aexec_1","status":"queued","resumeReason":"approval_decision"},
  "decisionMessage":{"id":"amsg_decision_1","role":"user","kind":"approval_decision","proposalId":"aprop_1","decision":"approve","text":"同意"},
  "reused":false
}
```

字段必须有完整正式Schema；示例里的简写实体不能当完整快照decoder输入。

- 同一requestId同决定返回原receipt，不重复排队；同key不同决定409。
- 同一授权请求首次有效决定胜出；重复点击/另一设备重复返回原决定，不改已经拒绝的请求。客户端超时先查快照核对。
- 服务端持久记录授权者/时间/版本/内容绑定；客户端不能传userId替换主体。
- approved仅表示授权已收到。结果未完成时客户端不能显示“业务操作已完成”。建议分开decisionStatus与actionStatus（not_started/queued/running/succeeded/failed/skipped），不要靠approved推测成功。
- 身份合法但卡已过期/停止/失效，明确返回当前终态及原因，不调度执行。
- 普通自然语言“同意”不能走该接口的隐式别名。

## 7. 恢复工具调用与模型上下文

恢复worker领取queued任务后：

1. 重验执行仍可继续、当前用户与日报可见；确认决定属于同conversation/execution/toolCall且绑定参数没变。
2. approve：仅执行固定且通过重验的动作，取得真实结果。
3. reject：不执行，生成结构化工具结果 `{decision:"reject",status:"skipped",reason:"user_denied"}`。
4. 把对应toolCall的真实工具结果与用户结构化决定放回**该执行链路**，恢复模型进行后续步骤或简短反馈。模型不再重新发起同一个已批准动作。
5. 用户拒绝后，模型可以说明已跳过/询问不同方案，但不得无新用户指令又生成相同请求催批。

恢复不是简单重新调用原始prompt：否则可能重复已完成读取、文件写入或业务动作。保存必要的模型消息/工具调用关联，已完成工具有可核对结果；内部transcript不直接给客户端或包含未脱敏秘密。

### 当前源访问撤销的特殊情况

若批准撤订/删除本日报源导致失权：可以完成已合法授权的固定动作，持久保存最小成功receipt，然后结束执行。**不得为了让模型说一句成功而继续读已失权的日报/历史/文件或调用模型**。客户端显示安全的成功+失权状态，不重发。

## 8. 事件与快照（必须同步更新契约）

建议事件：

- `approval.requested`：安全完整授权请求，执行变waiting_approval。
- `approval.decided`：request ID、approve/reject、决定版本和对应结构化decisionMessage。
- `execution.resumed`：原execution ID（或明确的continuation ID与parent ID）、恢复原因和状态。
- `approval.action_started/succeeded/failed/skipped`：真实业务执行结果，不能拿模型口头回答代替。
- `message.created`：简短实际助手消息；继续使用完整消息事件，不要求token流。

所有新状态/决定消息/结果在snapshot独立实体或明确message.kind中可恢复；SSE仍持久event ID幂等补取。不要只发瞬时通知、让离页用户丢决定。若引入新cursor，必须单独声明；旧rowid游标不能独自同步状态更新。

## 9. 防重复与崩溃恢复（硬性验收）

- 决定持久化与恢复排队是原子事务。
- 一个决定最多唤醒一次有效恢复；租约过期/worker竞争不重复提交业务。
- 本地数据库动作与“已应用”标记尽量同事务提交；崩溃后以持久动作receipt判断，不能仅凭execution状态重新apply。
- 外部非事务动作使用可传递的幂等key与结果核对；未知结果不自动重放。当前仅本地业务也应留下这一约束。
- 停止/撤权发生在批准前、批准后未执行、执行后、模型回复前，均有明确结果；停止不撤销已提交动作。
- 等待不占running槽；恢复后受现有全局Ask并发限制；拒绝、过期、失效不能阻塞所有其他会话。

## 10. 避免重复长解释：不能只靠客户端隐藏

- 正常模型指令明确：提出授权请求后暂停，摘要只出现在审批气泡中；不再列完整JSON、字段清单或重复“我将为你…”大段文字。
- 工具创建请求必须触发真正的等待边界，让后续文本生成停止；只加“简洁回答”提示词不足以保证。
- 若后端已生成一条简短必要说明，可将它与审批请求绑定为同一个会话项，避免客户端再渲染重复描述。
- 同意/拒绝后恢复模型时，指令和上下文说明该决定已处理及真实结果；只交代结果或继续任务，不再次复述审批全文。
- 不在iOS用正则删掉看起来像变更描述的内容，也不硬切模型文本伪装后端已暂停。

## 11. 客户端配合与发布兼容

后端契约就绪后，iOS将：

- 删除“查看变更”及独立长详情页，改紧凑自然语言请求与轻量同意/拒绝。
- 点击按钮发送结构化决定，不直接调用频道业务API，不补普通聊天消息自动续聊。
- 由持久decisionMessage展示用户决定；pending→已选择→执行中→真实结果分开，不假装点击即完成。
- 显示waiting_approval时不继续“正在思考”动画，恢复后才回到真实工作/工具状态。
- 头像先用可替换本地动画占位，仅代表界面占位，不作为模型实际运行证明；Reduce Motion和离页暂停遵循系统设置。

建议snapshot返回明确 `protocolVersion`/capabilities（例如 `approvalContinuation: true`），新客户端仅在新契约下启用闭环；旧接口的HTTP200直接Proposal不能被当成新版202恢复回执。是否兼容旧客户端由后端明确迁移策略，禁止新客户端静默fallback旧共享history或伪造模型继续。

本文件不授权部署或生产迁移。前后端共同核对正式Schema、样例、状态枚举、错误码和回归，再安排发布。不要先单独上线新客户端假设后端支持。

## 12. 交付给客户端的后端产物

1. 更新Ask API文档：完整请求/响应/实体、协议版本、游标和SSE例子。
2. 脱敏固定fixture：授权等待、同意恢复、拒绝跳过、过期/撤权/停止、源撤订成功后失权。
3. 临时数据库与可控模型桩测试结果，包含下面矩阵；不使用生产账号或真实付费模型代替可重复测试。
4. 明确尚未部署/已部署的版本号，部署另行授权。

### 验收矩阵

- 模型发起动作后waiting_approval，无未授权业务写、无重复长最终回复。
- 同意：决定可恢复，原动作最多一次，工具结果反馈模型，简短回复真实结果。
- 拒绝：无业务效果，模型知道已拒绝，不重复申请同动作。
- 双击/多设备/请求丢响应/服务重启/租约竞争，决定和动作均不重复。
- 同key不同内容409，换用户/会话/工具调用ID404，参数变更须新授权。
- waiting时离页/断SSE不丢请求、不取消任务；等待释放running槽。
- 过期、停止、权限/版本/配额变化正确失效，无部分写。
- 当前源撤订成功后安全receipt+失权，不为续聊越权读取。
- 新消息排队与授权恢复顺序确定，不实时steering、不丢草稿/消息。
- snapshot+事件重放恢复同一审批与决定消息，客户端无假本地助手文本。

## 13. 参考证据与边界

用户明确要求参考Muse/Grok Bot的审批体验。本文件采用“会话内请求、等待授权、允许后继续行动、完成后反馈”的公开交互原则，不声称复刻内部实现。

- Grok Bot流程说明（非官方文档镜像）：https://grok.docs-zh.com/en/grok-bot/how-grok-bot-works 。公开示例是邮件前暂停，获准后继续发邮件/记账/反馈。
- Grok Bot审批说明（非官方文档镜像）：https://grok.docs-zh.com/en/grok-bot/approvals-security-and-privacy 。原官方站本次直连失败，不宣称直接核验官方App。
- Muse审批说明（非官方指南）：https://musetaskhub.com/how-to-use-meta-muse/ 。仅采用暂停/允许/拒绝交互原则，不照搬永久授权、连接器/浏览器能力。
