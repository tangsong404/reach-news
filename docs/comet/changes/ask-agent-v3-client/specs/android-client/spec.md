# Android Ask Agent v3 完整客户端规格

本轮新增 Android 能力，完整对齐同 change 的 iOS Ask Agent v3 已确认行为，不将 UI 原型或假回答当真实协议接入。使用 Kotlin/Compose 与 Android 原生交互；不要求照搬 UIKit 或 iOS 玻璃材质。非 Ask 频道/账户业务不扩张为整 App 重写。

## Requirement: android.ask-v3.navigation — 主 Agent 与来源（A30）

底部入口包含可及，与日报、频道、我的并列。每个登录身份持有一个长期主 Agent，不按日报创建 Agent。日报详情底部输入携带可见且可移除的 sourceBriefId，跳转同一主 Agent；可及直接发送不暗继承旧来源。身份切换清私有缓存、草稿、游标与旧异步操作，旧 v2 历史和 outbox 不自动迁移。详情没有旧右上 chat 弹窗及生产假回答。

## Requirement: android.ask-v3.protocol — 正式 DTO 与消息身份（A31）

GET /ask 必须确认 protocolVersion=3 及正式 capability；根 bootstrap context 可 null，两层 capability 按正式 Schema 解码。required-nullable 字段必须存在，isFinal 仅数字 0/1/null，不接受 Bool；Message 按 id 去重、seq 排序，以真实 segmentSeq 保留独立气泡。不按换行、时间或 message_break 造消息，不把同 execution 全轮拼成一个气泡，不把 isFinal=0 当成功。非 v3 显示明确不可用与重试，不假降级。

独立 Agent SSE /ask/events、conversation events、message seq、snapshot opaque string cursor 互不混用。Agent revision 单调、epoch 与 agent/contextGeneration 绑定；旧身份、旧 generation、低 revision 响应不得回滚状态。断线重连加轮询，不因离页或 EOF cancel 执行。queued/running/waiting 不能隐式批准或取消。

outbox 按身份持有，冻结完整正文、来源、requestId 与当时上下文；网络写前后及每个 await 后重新验证 scope。未知结果使用原 key 核对，不能换 key 盲目重发。CLEAR/RESTORE 后旧 receipt 只能核对旧 pending，不能切回旧 active pointer。

## Requirement: android.ask-v3.management — 四操作、个人说明与存档（A32）

SAVE 冻结可命名快照但不清空；CLEAR 不保存且新建空会话；ARCHIVE 原子保存并清空；RESTORE 复制到新上下文，非空当前由服务端保安全副本。不恢复 grant、租约或工具执行。四操作保持 body/header 相同稳定 requestId、固定 expectedConversationId；不发 userId/agentId/action，CLEAR/RESTORE 不带 name。context_changed 刷新重确认，busy/未知结果不换 key 重发。

管理页提供个人说明、保存、清空、存档列表。PATCH 仅 prompt+expectedVersion，允许空串；409 保留草稿并重新读取版本，不静默覆盖。执行冻结说明版本；四操作不覆盖个人说明，无后台管理员功能。

存档完整分页，after/nextCursor 保持 opaque string；详情用独立安全 DTO，不重复渲染 transcript，不以相对 path 拼宿主下载 URL，executionId=null 的文件仍可展示 manifest。available/restricted 分明；403 source_access_revoked 清私有正文/文件但保 owner profile 与元数据；受限当前仍可安全 CLEAR，不用 activeConversationId 推断读权。旧 brief 历史只读，不能复制旧审批。删除缺正式接口则提示“服务暂不支持”，不发猜测 DELETE、不本地假删；真实权限、busy、断网、数据错误不得掩盖。

## Requirement: android.ask-v3.identity — 稳定身份入口（A33）

聊天身份胶囊包含章鱼和名字，由稳定页面宿主持有；头像/文字/胶囊内部空隙一次点击进入同一管理页。Android 点击目标至少 48dp，装饰不抢事件，AX 为唯一按钮；键盘显示时同次收起并导航。透明整行不截点击；身份、上下文变化不留下旧私有聊天或失效入口。

## Requirement: android.ask-v3.theme — 主题与原生交互（A34）

聊天/管理/说明编辑器/查找/选文/文件预览的正常、加载、空、错误状态均使用 canvas/surface/ink/accent。亮暗与至少一种彩色 accent、大字及键盘场景可用。正文不刷强调色，错误和破坏性操作保留语义色；系统分享、菜单、选择、对话框保留 Android 原生交互。主题更新不重置文本或选区。

## Requirement: android.ask-v3.status — 三点气泡与终态（A35）

queued/running/tool_running/cancelling 三点位于内容宽度左助手气泡，与普通回复共用圆角/表面/描边/内距；对侧至少 48dp，内容列最大 720dp。三点不是假 Message，无复制回复菜单。waiting_approval 仅审批卡无三点；failed/cancelled 保留可读终态；completed 无状态；不添加 Stop 或原始工具日志，减少动态时静止并保留 AX 状态。

## Requirement: android.ask-v3.message-actions — 气泡、选文与引用（A36）

长按当前气泡提供复制、分享、原生只读选文与回复；不恢复常驻操作行。引用整段或选中文字显示在可取消引用卡，作为可见正文沿正式 MessageRequest 发送，不加未定义 replyTo 字段，不将引用中的同意当正式批准。作用域切换清引用，长度超限保草稿不截断，重试保持冻结正文与 key。

底部用 Android 原生单行输入和 IME Send，输入/来源/引用与 Tab 不形成固定全宽实心底托；内容可经过浮层，末条动态留边可完整滚出。左右气泡对侧留白且长 Markdown/代码/链接不截断；兼容系统返回与键盘。

## Requirement: android.ask-v3.tools — 全文查找与安全导出（A37）

右上小浮动菜单只提供查找/导出，不恢复整条聊天顶栏。查找覆盖完整分页而非最后 80 条，可定位旧消息；身份/上下文变化不定位旧结果。当前聊天与存档可全量导出 UTF-8 Markdown 经系统分享，只含公开消息、可见审批摘要结果、来源与文件引用，不含 token、grant、payload、私有说明、租约、checkpoint、原始运行事件，不假装包含文件内容的备份。

导出须完成分页并重验权限/身份/上下文，未知 pending 先核对，失败/切换不生成冒充完整文件。导出是只读，不 SAVE/RESTORE 获取材料。临时文件安全命名、最小寿命、身份切换清理。

## Requirement: android.ask-v3.verification — 真实本机测试（A38）

复用正式 71defs/10case/31step fixture，单测覆盖 DTO/分段/游标/generation/幂等/四操作/权限/说明冲突/分页/导出负例。UI 测试用可注入离线响应，不打生产 API 或真实模型。通过 GitHub Actions 的 Android API 35 无窗口模拟器执行 instrumentation/Compose UI 测试，至少覆盖入口、来源、身份单击/键盘、主题、状态气泡、管理清空确认、查找/导出以及失权隔离；记录设备/API、命令、退出码、报告及必要截图。开发机不安装或运行 Android UI 模拟器；CI 模拟器启动失败或测试失败均如实记录，不算通过。

## Requirement: android.ask-v3.ci — CI 与交付边界（A39）

CI 暂停独立 iOS Offline UI 与 Visual Preview，只保留单元测试、unsigned IPA 和 Android debug APK 编译及产物上传，保留 iOS UI 源码。Android UI 留在本机运行，不引入 CI 模拟器 Job。核对候选 SHA 与 CI/artifact 一致，校验真实 IPA Payload 与 APK。仅按既有非 force exact-commit 方式推送已授权 PR 分支，不 merge、不部署、不迁移/重放，不自动接受或归档。

## Requirement: android.connector-credentials — 用户自连连接器凭据与频道/运行状态（A40–A48）

Android 与 iOS 都按 2026-12-16 后端契约实现，不只 iOS。Android 在设置页（“我的”页的设置区）提供连接器入口，不新增独立一级 Tab、不设固定聊天顶栏；可在可及页面左上角提供浮动设置/连接器入口，与顶部中心身份块、右侧聊天工具各自保留命中区和无障碍标识。`GET /api/v1/connectors?cursor&limit` 分页加载已批准连接器的 id/name/description/可空 iconUrl/version/keys[{key,configured}] 与 connected；无 keys 恒 connected=true 且不显示连接入口；全部 keys 均 configured 才 connected=true；状态仅属于当前登录用户，登出/切账号/重登清空缓存并重拉，不访问 `/admin/*`，不提供管理员/共享凭据。`GET /api/v1/connectors/:id/credentials` 返回自身 id/name/keys 状态；`POST`/`PUT /api/v1/connectors/:id/credentials` 提交原样许可键和原样原始值（分号/等号/空格不编码、不转义、不截断；拒绝全空白/控制字符/换行/超 16384），且凭据只通过 HTTPS 发送；`DELETE /api/v1/connectors/:id/credentials/:key` 幂等并二次确认。凭据只写：任何响应、页面、缓存、日志、分析、截图、崩溃上报都不得留下值、掩码或尾部，仅显示已连接/未连接。输入用单行安全输入（关闭自动大写、纠错、自动补全、密码自动填充），保存放顶部栏/导航操作且空值禁用，成功仅提示“已连接”并刷新目录/详情；失败显示服务端 message 并保留 400 输入；401 回登录；400 credential_not_permitted/invalid_credential_key 刷新；403 skill_disabled/skill_deleted/collector_role_required/shell_entrypoint_required/collector_unavailable 刷新并禁用入口，403 skill_approval_required 提示暂不可用并刷新；404 skill_not_found 移除/返回目录；405 仅排查，不由正常界面触发。Android 列表/详情/输入/解绑遵循 Material/现有主题与界面约束：标题+控件、无解释性小字（确认/错误/空态除外）、主操作在顶部栏或行内、无底部整宽大按钮、破坏性解绑二次确认。可及页面左上角提供浮动设置/连接器入口，不设固定聊天顶栏；该入口与顶部中心身份块、右侧聊天工具保持各自命中区与无障碍标识，不遮挡、不抢触摸，点击可到达设置页连接器入口。频道创建/编辑用 `/connectors` 目录映射已选连接器的连接状态（不得用 `/collector-skills` 判断凭据）：有 keys 且未全部连接显示“未连接”和“去连接”入口，允许保存但不伪装可运行；调整频道操作（创建/编辑保存、启用/停用、手动运行等）遇到未配置连接器时弹出原生提示并展示可读原因，提供“去连接”可点击跳转到对应连接器配置页；取消保留当前草稿/状态，继续可按原操作继续但不得伪装可运行，不自动重试；频道主人凭据用于本人频道，订阅者无连接入口；凭据错误不清空频道输入。运行失败直接展示服务端可读文本（尚未连接/凭据无法解密/采集权限或版本已改变等），凭据类失败提供跳转对应连接器详情，不自动重试或循环重建运行。新增 Android 单测与离线 UI 测试覆盖 DTO/分页/connected 规则/四接口/错误映射/用户隔离/只写不回显/频道状态/运行失败入口，并在 CI 回填真实结果；未运行或失败不算通过。
