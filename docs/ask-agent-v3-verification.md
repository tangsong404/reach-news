# Ask Agent v3 客户端交付验证

## 当前交付：选择/引用、悬浮底部、查找导出与管理页（ff7c7aa）

- 精确候选 `ff7c7aa7c87d1bf7d67b9ab8327b2bd8b0c7b2b0`，[CI47491352599](<https://github.com/tangsong404/reach-news/actions/runs/47491352599>)五项success；[精确head/jobs证据](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/ask-final-47491352599.json>)。
- [实际单元日志](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/management-final-unit.log>)482项0fail；[实际UI日志](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/management-final-ui.log>)38项0fail。存档导出33.736秒、全文查找38.748秒、管理页44.069秒、选择/取消/引用51.373秒、宿主页首次加载6.848秒均实际通过；不是旧460/33的复用。
- 当前正式范围25条/17个Delta Requirement，用户已明确确认实施。右上小浮动工具菜单、点击身份块管理页替代旧无右角/入口暂缓决定，不恢复整条顶部导航。底部原生输入/来源/引用与系统Tab透明悬浮，无全宽底托；动态字号内在高度、48pt对侧留白、720pt列宽及取消不误断网保持。
- 双方长按复制/分享/原生只读选择文本/引用回复，输入区引用可取消；引用只作为普通可见message正文，client-only composerDraft不进HTTP字段，正文/nonce/source/context冻结，超限保草稿，未知结果显式重试复用原key；不把引用“同意”当审批。
- 查找当前上下文所有分页并跳旧消息（UI用140条证明不限最后80条）；当前聊天/存档导出UTF8 Markdown经原生分享，含公开消息、可见审批摘要结果、来源/文件引用，不含附件内容、私有prompt/token/grant/payload/baseline/原始活动日志/租约/checkpoint；不SAVE/RESTORE来伪装读取或递归dump AskValue。游标停滞/过大/失权/身份及上下文切换不发布部分文件。状态撤权票据、每await与最终发布核对、临时UUID文件/受保护写入/分享完成清理有回归。
- 管理页提供个人说明版本编辑、SAVE、原生清空选择、string cursor存档列表。清空先建议存档，可选ARCHIVE或明确CLEAR；进入存档先建议保存，确认绑定当时上下文，RESTORE非空当前仍由后端自动保安全副本，不重放旧工具/grant。存档行显式操作菜单，不只依赖长按。当前没有删除接口，入口只弹“服务暂不支持”，不发猜测DELETE、不本地隐藏或假报成功。
- 首批a5/ec的15/14个UI失败真实保留；可见性登记与.task顺序修复后2dc/889降为5个（4个身份入口AX类型、1个原生分享容器标记）。AX原文证实身份入口为Other而子Button被标签标识覆盖；原生ActivityListView已显示ReachNews-chat。改实际按钮统一AX语义、测试实际原生文件名，840/34五项全绿且37UI通过。新增取消引用和存档导出UI发现2个独立控制问题，38项18bffc7未通过，未删断言；引用容器改显式contain隔离×标识，存档行加原生显式菜单；最终ff全38通过。
- 18bffc7宿主页回归有一次10秒超时；同生产实现多次通过，仍保留真实failure。测试明确首次布局、30秒有界等待并增加真实conversation及请求轨迹断言，最终482/0，不将中间失败记成通过。
- [最终未签名IPA](</var/lib/dsh/reachnews-client/dist/ReachNews-connectors-ff7c7aa.ipa>)：2,615,284 bytes，SHA256 `e7ca266c0d718257d6f9bbf6c4c63724b0acbbad5826e560aa7c228e8f0ffcbf`，Artifact15920717588；外层Actions ZIP已解开，内部Payload/可执行文件/Info.plist/CRC有效，`com.tangsong404.reachnews`，`0.0.1(10008)` unsigned。已先提供下载，不把它冒充已签名安装。
- 同候选原始截图通过明确bytes=start-end/x-ms-range与ZIP CRC按需提取，位于[最终截图目录](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/selected-ui-47491352599/>)；先前840实图也已逐张核对，不当作当前截图。静态截图不代首载逐帧录像、真机/iPad测量或生产模型联调。
- 最新提供API文档注明v3已按用户授权在2026-12-04部署23acfbd；此前本文“v3未部署”是历史文档事实，非当前生产观察。本轮不修改/部署后端，不触发真实生产模型，不迁移/清理/重放旧队列，不merge/归档。独立25条结论以原Run正式Verifier结果为准，本文不代替独立验收。

## 历史交付：真正浮层、长按菜单与安静加载（cd47c60）

- 实现候选 `cd47c60a619777945696be4fe112f9d212a00bdb`；[最终CI47386342602](https://github.com/tangsong404/reach-news/actions/runs/47386342602)五项全部success。确切head/jobs绑定保存在[最终证据](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/ask-final-47386342602.json>)。
- [实际单元日志](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/floating-final-unit.log>)：460项0fail；[实际UI日志](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/floating-final-ui.log>)：33项0fail。浮层/原生输入/留白/入口暂缓专项70.640秒、双方长按操作31.432秒通过。取消发生在bootstrap与context读取两窗口、Foundation取消与真实断线区别、取消不重启观察均有真实回归。
- 用户明确澄清要移除的是顶部悬浮块外整行固定占位，而非底部四个根Tab。现为真正overlay，只有身份块材质；ScrollView viewport延伸到块后，不再因固定header下移；首屏内容按块实测高度留边，滚动可经过浮层。这覆盖旧固定顶行验收语义，不再把旧geometry断言当新要求。
- 复制/分享无常驻操作行。双方真实气泡contextMenu操作当前原文；未增加再生成/授权入口。聊天密度关闭长按选词竞争，文章选择行为保持。原生菜单退出使用明确完成条件，不通过删断言掩盖动画未完。
- 进入/重试未有真实结果前只展示加载或已有内容；正常Task取消及URLError.cancelled保留取消语义，不生成No network或猜测版本错误。真实networkConnectionLost仍保留离线原因；不靠任意延时吞错误。加载context后离页取消也不会重新启动后台Agent观察。
- 最新同候选截图已实际读取：[普通布局](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47386342602/agent-ui-native-input-flat-header-bubble-gutters.png>)、[助手气泡长按](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47386342602/agent-message-long-press-actions.png>)、[用户气泡长按](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47386342602/agent-user-long-press-actions.png>)、[深色极大字号与键盘](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47386342602/private-ask-dark-accessibility-keyboard.png>)。复制/分享仅菜单可见；source chip与输入框/键盘边界不重叠。极大字号会扩大原生控件，滚动内容可经过浮块是用户本次明确选择，静态截图不冒充逐帧首载录像或真机性能测量。
- [最终IPA](</var/lib/dsh/reachnews-client/dist/ReachNews-connectors-cd47c60.ipa>)：2,487,481 bytes，SHA256 `fd796a62f4b31e158c6dc9e7de3005cce3f95bf06a184aed5e2beb6b284c0fce`；Artifact15867262925，ZIP/Payload/Info.plist校验成功，unsigned `0.0.1(10008)`。已按用户先发IPA要求提供下载。
- 当前正式范围17条验收、12项Delta Requirement；新交互同原Run经正式Shape修订，未恢复损坏旧Run。独立语义验收结论以原Run的正式Verifier回报为准，本文只记录实现/外部检查事实，不代替独立结论。
- 下列bb33173/528dfaf等为真实历史证据；中间取消、超时和失败保留，不冒充当前通过。不生产/真实模型联调、不部署、不merge/归档，管理入口仍由用户明确暂缓。

## 历史：原生输入与扁悬浮身份（bb33173）

- 用户新增四项UI要求并明确管理入口暂缓：主页无顶部整条导航/右角；44pt章鱼与名字横排胶囊；输入直接复用日报详情的NativeSearchField；两侧气泡对侧至少48pt空白，输入避让系统根Tab。没有新增替代管理入口，保留管理页面和API代码不宣称入口已交付。
- 代码候选 `bb33173b2c1bb262f83a84766d334283dd103ceb`；[CI47348778607](https://github.com/tangsong404/reach-news/actions/runs/47348778607) attempt2五项全部success。首次只有Visual任务cancelled，无失败步骤；仅向官方job rerun端点申请补跑，保留[首次中断记录](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/native-ui-preview-cancellation.json>)，不把cancelled写作通过。
- 实际Xcode：453单元/32UI均0fail。[单元日志](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/native-ui-final-unit.log>)与[UI日志](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/native-ui-final-ui.log>)属于相同源候选。横排身份/原生输入/入口暂缓/对侧留白/Tab避让专项54.333秒通过，深色极大字号27.309秒通过。
- 严格SSE gate、context_changed先bootstrap刷新保错误、旧kind=brief只读（cancel例外）及正式Delta/目标缺漏，均按独立失败结论回原Build修复，不覆盖旧失败。增加完整nullable SSE、未知type/越权字段拒绝、foreignAgent/过期revision/epoch不推进cursor、上下文冲突校正和legacy只读回归；新SSE测试显式null，未放宽生产schema。
- 正式关联Delta现在有11个稳定Requirement，由Runtime生成当前目标；新Requirement明确覆盖旧legacy三Tab/同步Ask条款。U1–U4与入口暂缓同原Run已确认，非私改状态。
- 原生动态字号测试对照同字号的日报NativeSearchField，而非假定系统SearchField的可访问性高度永远≤60pt；保留原生类型、与键盘的几何避让和普通字号Tab避让断言。管理入口UI测试由用户明确暂缓决定替代，API/Store能力测试保留。
- [当前IPA](</var/lib/dsh/reachnews-client/dist/ReachNews-connectors-bb33173.ipa>)：2,483,626 bytes，SHA256 `e44cdfd584a440ae1ef42cdf406a5cb3f5f8a0c9e7880edc2074c7c5025d50e8`，Artifact15849994785，ZIP/Payload有效、unsigned `0.0.1(10008)`。用户要求先发包，已明确四项功能检查通过、预览当时取消需补跑，未把当时结果称五项全绿。
- 同生产UI代码的[普通字号实际截图](</var/lib/dsh/reachnews-client/.worktrees/brief-heading-track/dist/session-resume/screenshots-47342262015/agent-ui-native-input-flat-header-bubble-gutters.png>)已实读：无顶部栏/右角、横排悬浮、原生输入、左右消息对侧留白、输入在系统Tab上方。该图来自5975d4e；之后69e4a2b/bb33173只改测试样例与原生尺寸断言，未改生产UI。最终bb33173的普通、深色极大字号及键盘截图现已实读。普通布局满足四项UI，但极大字号发现共享NativeSearchField固定56pt容器未容纳原生field内在高度，导致source chip与输入材质重叠；测试当时仅比较同组件高度和键盘边界，未检查chip邻接，因此不能以32UI通过冒充全部布局正确。该缺陷已在后续b7b2f2e按原生内在尺寸修复并增加chip.maxY<=field.minY与Sizing回归，等待新CI/截图。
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
