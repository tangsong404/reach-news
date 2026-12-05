# Ask Agent v3 客户端交付验证

## 当前：原生输入与扁悬浮身份（bb33173）

- 用户新增四项UI要求并明确管理入口暂缓：主页无顶部整条导航/右角；44pt章鱼与名字横排胶囊；输入直接复用日报详情的NativeSearchField；两侧气泡对侧至少48pt空白，输入避让系统根Tab。没有新增替代管理入口，保留管理页面和API代码不宣称入口已交付。
- 代码候选 `bb33173b2c1bb262f83a84766d334283dd103ceb`；[CI47348778607](https://github.com/tangsong404/reach-news/actions/runs/47348778607) attempt2五项全部success。首次只有Visual任务cancelled，无失败步骤；仅向官方job rerun端点申请补跑，保留[首次中断记录](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/native-ui-preview-cancellation.json>)，不把cancelled写作通过。
- 实际Xcode：453单元/32UI均0fail。[单元日志](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/native-ui-final-unit.log>)与[UI日志](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/native-ui-final-ui.log>)属于相同源候选。横排身份/原生输入/入口暂缓/对侧留白/Tab避让专项54.333秒通过，深色极大字号27.309秒通过。
- 严格SSE gate、context_changed先bootstrap刷新保错误、旧kind=brief只读（cancel例外）及正式Delta/目标缺漏，均按独立失败结论回原Build修复，不覆盖旧失败。增加完整nullable SSE、未知type/越权字段拒绝、foreignAgent/过期revision/epoch不推进cursor、上下文冲突校正和legacy只读回归；新SSE测试显式null，未放宽生产schema。
- 正式关联Delta现在有11个稳定Requirement，由Runtime生成当前目标；新Requirement明确覆盖旧legacy三Tab/同步Ask条款。U1–U4与入口暂缓同原Run已确认，非私改状态。
- 原生动态字号测试对照同字号的日报NativeSearchField，而非假定系统SearchField的可访问性高度永远≤60pt；保留原生类型、与键盘的几何避让和普通字号Tab避让断言。管理入口UI测试由用户明确暂缓决定替代，API/Store能力测试保留。
- [当前IPA](</var/lib/dsh/reachnews-client/dist/ReachNews-connectors-bb33173.ipa>)：2,483,626 bytes，SHA256 `e44cdfd584a440ae1ef42cdf406a5cb3f5f8a0c9e7880edc2074c7c5025d50e8`，Artifact15849994785，ZIP/Payload有效、unsigned `0.0.1(10008)`。用户要求先发包，已明确四项功能检查通过、预览当时取消需补跑，未把当时结果称五项全绿。
- 同生产UI代码的[普通字号实际截图](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47342262015/agent-ui-native-input-flat-header-bubble-gutters.png>)已实读：无顶部栏/右角、横排悬浮、原生输入、左右消息对侧留白、输入在系统Tab上方。该图来自5975d4e；之后69e4a2b/bb33173只改测试样例与原生尺寸断言，未改生产UI。最终bb33173全套截图仍在下载，不能冒称极大字号已人工视觉核对。
- v3未部署/未生产或真实模型联调、无旧队列迁移或重放、无merge/归档的边界不变。下面528dfaf为历史交付证据，不是当前验收结论。

## 历史候选与边界

- 代码候选：528dfaf5e25519ebf6ba5dd822cb01b7005d59fb；[PR #9](https://github.com/tangsong404/reach-news/pull/9)。
- [实际 CI 47322022717](https://github.com/tangsong404/reach-news/actions/runs/47322022717)：五项 success（Unit、Offline UI、Visual、Device IPA、Android）。
- 单元日志：447 项，0 failures；UI 日志：32 项，0 failures。日志分别保存为 [Unit](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/v3-final-unit.log>)、[UI](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/v3-final-ui.log>)。
- 原生产依正式API说明仍为approval v2，本轮只读契约与合成fixture开发，不部署、不迁移/清理/重放旧队列，不调用生产API或真实付费模型，不merge/归档。
- 原头像/头部和底部安全区UI修复保留。旧损坏ask-chat-redesign记录不导入本Run或冒充验收；本任务为独立合法ask-agent-v3-client Run/Build。

## 已检查的接入范围

1. 独立可及底部标签；日报详情右上chat删除，底部输入保留并显式source；不同入口共用同身份主Agent。真实UI testAgentTabAndBriefBottomShareTheSameConversation通过180.920秒，保留消息/移除右上入口/source chip/共享历史断言。
2. 正式v3能力门槛；Bootstrap根六capability与Context五capability分开，required-nullable、数字isFinal、restored null execution及安全只读projection有契约负例。无v3时明确不可用，不伪装生产已上线，不自动把v2 per-brief历史/pending迁入主Agent。
3. Message.id去重、seq排序、正式segmentSeq多消息，不靠marker/段落猜泡，公开前置段不等于成功；用户/审批/还原历史可null。私有thinking/token不生成UI内容。
4. Agent状态事件、conversation事件、message seq及存档opaque string分页独立；epoch与revision防回退，旧context迟到响应不能恢复私有UI。
5. SAVE不换ctx、CLEAR不保存、ARCHIVE保存并切空、RESTORE复制新ctx/安全副本；expectedConversationId与稳定操作key，busy不隐式停止或同意，固定原请求核对。上下文写与共享发送锁互斥。
6. 存档安全列表/只读详情；还原历史不恢复grant/工具/租约；相对材料path不拼宿主下载URL，null execution文件独立展示。列表after以字符串原样续页。
7. 个人说明owner版本修改/空串清除/冲突保本地草稿并核对最新；prompt响应只单调合并说明字段，不倒退当前context。真实UI testAgentManagementMenuAndPersonalPrompt通过74.153秒，编辑保存后进入存档页。
8. 来源403受限清正文/文件，保owner profile与受限metadata/CLEAR能力；最小回执独立安全类型，不恢复私有读权限；旧brief上下文只读。
9. pending冻结source/request/context，初始请求在首snapshot前也绑定真实ctx；跨CLEAR旧pending不能首次投递到新ctx，用户可原生确认仅移除本地待发项，不宣称撤回服务端动作。身份切换和异步scope检查保留。
10. 正式71defs/153本地refs、10case31step、请求和响应fixture为原样合成资源，新增DTO/API/Store/导航与恢复回归。固定wire gate不是通用或原生Draft2020认证，不用后端606测试代替本次客户端证据。

## UI失败与修复留痕

- e38ce23首UI32项5失败：实际层级证明新透明宿主将ask-view覆盖为agent-home；聊天内容已经显示，不是导航未进入。
- fea657a为32项8失败，未宣称分组修复已解决；后续去除透明宿主标识、绑定首ctx并等待加载，避免首提问被错误拦截。
- 27f99d9为32项2失败：菜单仍打开、键盘仍聚焦且根标签未切换；保存编辑页消失/菜单可点击/列表出现条件补充，管理改用同一系统导航栈。
- 66b3139的UI被取消，不算通过。
- 89a1118为31/32通过，仅剩键盘覆盖的tab切换；复用原生空白点击收键盘，并明确等待键盘关闭和目标tab选中，未删共享历史断言。
- 最终528dfaf的32项全部0失败，不以中间候选成功替代。

## 产物校验

- [最终 unsigned IPA](</var/lib/dsh/reachnews-client/dist/ReachNews-connectors-528dfaf.ipa>)：2,488,048 bytes。
- SHA256：`8bfea262d8b3a947585aa373a997b34f8e6896363ca96b304eb639e26fd1f956`。
- Artifact15836470503，bundle `com.tangsong404.reachnews`，版本 `0.0.1(10008)`；解开Actions外层artifact ZIP取内部IPA，ZIP完整性/Payload可执行文件/Info.plist校验通过，未签名。

## 人工截图与剩余验证

最终528dfaf截图已下载并实际读取：

- [可及根标签](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47322022717/agent-v3-root-tab.png>)：四个根标签、无来源普通输入、主题章鱼与用户消息。
- [日报来源与共享历史](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47322022717/agent-v3-brief-source-shared-history.png>)：由日报进入同一主Agent，新增来源消息与chip；共享历史真实性同时由UI断言核对，不仅靠截图猜测。
- [存档列表](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47322022717/agent-v3-snapshot-list.png>)与[个人说明](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47322022717/agent-v3-personal-instructions.png>)：原生导航标题/保存与空列表均已打开，当前列表为空的离线场景不冒充有线上存档。
- [深色大字号](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47322022717/ask-avatar-dark-accessibility.png>)：主题章鱼/菜单/正文与底部仍可读，滚动区顶部的已滚出内容正常截在边界；极大字号输入区依然偏高，保留UI布局修复中已声明限制。

CI与截图不代替真机/生产联调；减少动态/后台观察代码与相关测试不等于真实设备性能测量。全部正式contract/UI/包检查完成，本轮不新增生产权限或归档授权。
