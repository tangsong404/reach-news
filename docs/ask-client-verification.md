# Ask 客户端交付验证记录

## 交付范围

用户确认两份Ask来源文档、当前目录分支与原Run实施，后续确认新接口已部署，并明确选择“先交付客户端，真实联调明确未做”。本轮只完成客户端和隔离验证，不改后端/生产数据库，不读旧共享历史、不批准真实业务变更；不merge/归档/清工作区。本记录不是原Run全部历史100条的通过收据。

## Approval v2与正式章鱼头像（P1–P8、O1–O3，2026-12-03）

- 用户明确确认v2与正式动画一起交付，沿原Run Build164/session dsh-approval-v2-octopus-20261203；不是接受历史100条全部验收，不merge/归档。
- 代码候选732384c4c40fbbe8999309b30dc20d11ce4397bd，现有feat/brief-heading-track分支/PR；run47116785065五项CI均success。Unit job144289786378实际日志358测试0失败，UI job144289786302实际日志29测试0失败。Visual/Device IPA/Android也全部success，不套旧候选结果。
- 当前生产v2按正式API仍未部署；只做离线合成fixture/可控HTTP与UI桩，未生产调用、真实模型调用、后端改动或部署。先前v1“已部署”决定不覆盖v2。
- 正式来源42defs/13独立fixture/59事件被测试资源原样保留。新增契约required nullable与最小回执安全投影、决定/动作状态分离、真实Store冻结回执交错、locator跨重建、撤权清私密初始提问、旧/失败receipt不降成功、失败/跳过安全结果以及v1禁用新审批回归。并非宣称完整原生Draft2020 Schema引擎验证；本机仅旧jsonschema2.6.0，未安装新依赖。
- 核心客户端改动：v2 capability门槛、稳定决定ID/expectedVersion与header-body一致的202 DecisionReceipt、waiting停三点可停止、后端可信user决定消息按id/seq去重、原execution恢复、批准与真实action成功分离、冻结旧回执/较旧快照防倒退。撤权立即清私有消息/文件，只以同身份最小句柄查询receipt，前台/显式重试不恢复权限、不重放动作。
- 简洁摘要审批代替查看变更和独立diff页；summary/effects/warnings完整呈现，不截关键prompt/tone值或删除风险。模型暂停/继续依新后端契约，客户端不自动普通“同意”、不正则删长回复伪暂停。
- 用户原始章鱼JSON包内SHA256与附件完全一致5a3281d212be2353f748be3d65141924e82106404f1b8612181094b0b69144fd，形状/动作不改。Lottie4.6.1本地aspectFit；5body/3face明确keypath动态换色，六主题双模式真实accent与五官对比测试通过；ReduceMotion/非active/离屏暂停逻辑，单AX智能体。截图证明静态渲染/主题颜色，不把静帧当真实设备动画生命周期测量。
- 实际读取screenshots-47116785065下ask-avatar-light、ask-avatar-dark-accessibility、approval-v2-waiting-summary、approval-v2-resumed-real-result、approval-v2-reject-agent-continued：亮暗章鱼保角色/五官；待批无三点或大段助手复述，无查看变更；同意/拒绝为真实桩消息，随后返回成功/跳过与助手回复。默认avatar截图fixture仍running且旧相关卡禁用，非waiting场景，不能混作等待授权证明。
- testApprovalV2RejectContinuesAgentWithoutApplyingAction实际42.357秒通过，testPrivateAskInlineApprovalFilesAndMultipleBubbles实际36.703秒通过；均保留业务成功/跳过与最终回复断言。
- 最终unsigned IPA：/var/lib/dsh/reachnews-client/dist/ReachNews-connectors-732384c.ipa，2190762字节，SHA256 29b11f26a6b5f1afdaa8a403b43795854f9d21e8c1a3f111b8fe9a9151e90f6b。Artifact15725868743，Payload/ReachNews.app/ReachNews与ZIP完整性校验通过；bundle com.tangsong404.reachnews，0.0.1(10008)。
- 中间07473d3的源失权receipt通知单测失败已修，不隐藏历史；cde358b部分runner取消，不作为最终全绿依据。最终732384c实际358/29均0失败，离线交付仍不等同生产联调。

## R1–R6聊天呈现修正（历史交付，彼时完整UI套件保留失败）

用户已否定旧独立工作面板、助手平铺正文和顶部处理状态；新的有效要求是无工作面板、行内审批/附件/执行、双方气泡和自然分泡、最新用户消息下动态三点/真实工具同位状态，以及所有新建频道入口隐藏tabBar。旧dd24b37包不包含这些修正，不能当新候选。

- 原Run Build154、session dsh-ask-chat-20261203。
- 候选8b69cb9/run47053919485五项CI全部success，四个Ask专项UI均实际通过：三点103.082秒、工具48.278秒、深色AX23.887秒、行内审批文件分泡33.209秒。完整53cc22d仅多失败工具提示，run47056757775正在执行（单元/IPA/Android已成功，UI/Visual待完成），不直接套前候选五项成功。
- 最新53cc22d单元job144081950325日志确认335项测试0失败，新增6项AskChatPresentationTests均通过：自然段、围栏代码、松散列表/缩进代码、长普通段按句、引用定义、工具白名单语义映射；日志dist/session-resume/chat-unit-53cc22d.log。
- 真实截图目录screenshots-47053919485已读取chat-reply-dots-below-user、chat-semantic-tool-same-slot、chat-assistant-multiple-bubbles及channel-create-no-tabbar：无面板入口/顶栏处理状态，用户下三点与工具同位，行内审批/附件和多泡，新建无tabBar；其余行内批准/文件/深色截图随最终候选补核对。旧面板测试已替换，未删审批成功断言或改坐标绕过。
- 完整候选53cc22d单元/IPA/Visual/Android四项成功，但全套UI最终仍为failure，不称五项全绿。首轮Xcode应用启动超时（testAccountCardHitRegions）与截屏请求超时（testCollectorSkillSelection）；四个Ask专项首轮全部通过。仅重跑失败UI后，前两项通过，但旧testChannelCategoriesAndNoInternalStatusCopy在查询快照时超时（并非业务值断言失败）；28测试27通过1失败。四个Ask专项重试再次通过：三点44.075秒、工具25.147秒、深色AX28.522秒、行内审批分泡43.360秒。保留首轮ask-failure-144081950610.log和重试chat-ui-retry-failure.log，不通过反复盲重跑掩盖；没有放宽断言或修改候选。
- 本候选重试screenshots-47056757775实际读取三点、工具状态、多气泡、行内批准结果、HTML附件纯文本、深色大字号及channel-create-no-tabbar截图。新建页无底栏截图已由重试补齐，本轮五点呈现有对应功能UI/视觉证据；频道分类快照超时仍保留失败，不宣称全套验收通过。
- IPA已解出并核Payload/Info.plist/ZIP完整性：/var/lib/dsh/reachnews-client/dist/ReachNews-connectors-53cc22d.ipa，1,394,417字节，SHA256 9f835a97c479304233fae22973ab9d3f038b330bff54abdd2857fe79d7979d4a，unsigned；已向用户交付此本轮功能包，明确335单测/Ask专项通过但全套UI未全绿，不能称全项目最终验收通过。
- API/Store身份/幂等/恢复/审批/文件安全层保持；真实联调仍按用户选择未做。

以下是上一轮dd24b37交付的历史证据，并非本轮呈现验收通过。

## 历史实现与CI

- 代码候选：dd24b37c1167094d1c541f63b09c8c9d7cefbe76，已推送现有PR分支feat/brief-heading-track。
- GitHub Actions：47039500301，最终五项均success：iOS Unit Tests、iOS Offline UI Regression Tests、iOS Visual Preview、iOS SwiftUI Device IPA、Android Compose APK。
- 原Native Build149沿用原session dsh-ask-client-20261203，本轮结果按实际证据回报；不将五项CI成功等同原Run历史全部条目正式通过。

## 已验证行为

新Ask API/DTO严格读取私人snapshot与POST202消息接收，不接受旧items共享历史/201同步answer。身份×brief隔离、六独立游标全分页、稳定requestId和未知回报核对、持续发送、停止、撤权遮蔽与旧异步隔离、SSE分片/多行/心跳解析、正常EOF后after/LastEvent-ID重连不重复POST均有客户端测试。排队满保留原草稿/请求ID、停止后提案禁用、重复审批不改变原决定、当前源撤订成功后失权、注册附件纯文本HTML、关闭取消下载、重复导出不残留旧临时副本、单附件404不误清整会话均有回归。

旧候选Xcode日志已实际确认23项Ask专项及全328单测通过；最终候选增加单附件404专项，最终Unit任务success。不以推算数量代替最终日志计数。

## 真实模拟器UI与截图核对

最终run47039500301截图目录：dist/session-resume/screenshots-47039500301/。已实际读取：

- private-ask-continuous-chat.png：用户/助手角色对齐、用户气泡可读、工作中持续输入/Send与Stop并存，键盘不覆盖输入。
- private-ask-activity.png：原生工作面板、活动/待确认/文件分段与按消息识别的执行取消。
- private-ask-proposal-preview.png：固定目标/变更、公开与启用状态、时区/配额显示，布尔值本地化，无假字段。
- private-ask-native-approval.png：系统原生alert确认，不用模型文本批准。
- private-ask-approved-result.png：批准后实际业务完成结果和channel ID可见，旧卡菜单禁用；测试先等批准再滚动核对结果，未删除成功断言。
- private-ask-file-text.png：授权附件HTML作为可选择纯文本显示，不执行HTML，导航栏导出入口。
- private-ask-dark-accessibility-long-message.png / private-ask-dark-accessibility-keyboard.png：深色/AX大字号自然放大与长文滚动，多行输入可用。最大AX字号下Send/Stop图标随系统字体放大，布局仍可操作；截图不等于真实设备签名安装验证。

### 保留的失败与修复证据

1. 旧39ad205 UI失败：ask-view容器ID覆盖输入/发送/停止子控件。读取真实AX树后加入children contain；后续UI已实测可输入与连续发送，不用坐标或删断言绕过。
2. 旧28f371f/32f5c01提案详情失败：AX现场停在待确认清单，改稳定proposal ID导航路径与原生NavigationLink，后续详情和alert实测可达。
3. 旧586fa0e业务结果断言失败：补齐现场显示已批准，结果区在屏外，不能解释成审批没执行。保留原生alert捕获decision值的安全修正，测试按实际批准状态滚到结果核对，最终通过。

## 最终IPA

- /var/lib/dsh/reachnews-client/dist/ReachNews-connectors-dd24b37.ipa
- 候选dd24b37；run47039500301，artifact15688305926。
- 大小1,380,780字节。
- SHA256：e9dc0de9ab6a0cdf561e4d38c72007f91248faef7397ed185f2324704da093c4。
- 已从GitHub外层artifact ZIP解出内层IPA，再独立核对ZIP完整性、Payload/ReachNews.app/ReachNews、Info.plist。
- com.tangsong404.reachnews，0.0.1(10008)，unsigned；需用户自行签名安装。

## 明确保留的限制

用户已选择本轮客户端交付而不做真实后端联调。真实双用户同日报隔离、线上SSE、真实七类业务权限/版本/配额和模型执行尚未联调；不把离线fixture/后端测试当生产通过。API未提供的结构化Citation/交互选项、订阅preview创建者/公开状态不伪造；正文显示真实Markdown链接，来源仍为本篇历史只读入口。搜索未配置如实显示，无连接器读取/执行/凭据工具、语音或上传空壳。

## 非Ask保护

从bf630ba至最终候选，频道/Me/SessionStore/ChannelStore无业务改动；BriefDetail仅Ask初始requestID生成/传递，RootTab仅Ask身份变化清理。首页列表/时间、银行卡、busy固定文案保持。生产、合并、归档和工作区清理均未执行。
