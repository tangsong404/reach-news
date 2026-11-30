# 新会话交接与实战踩坑

更新时间：2026-11-30。本文件不包含任何 Token、密码、Cookie 或私钥。历史开发经验另见 [development-notes.md](development-notes.md)。旧报告按对应提交理解，不可当成最新验收结论。

## 1. 先定位正确工作区

- 仓库根：`/var/lib/dsh/reachnews-client`。
- **本轮实际实现工作区**：`/var/lib/dsh/reachnews-client/.worktrees/brief-heading-track`。
- 本地分支 `comet/brief-heading-track`；远端交付分支 `feat/brief-heading-track`；GitHub `tangsong404/reach-news`，PR #5。
- 后端参考 checkout `/var/lib/dsh/reach-news`。只读核对接口，用户未授权时不要改后端或生产数据。
- DSH自身源码 `/opt/deepseek-harness` 与客户端无关，不能误在其中做客户端修改。
- 每次先pwd/git status；别凭工具默认目录推断当前worktree。
- CodeGraph当前会提示索引来自根checkout而非本worktree；结果可能是旧分支。必须核对警告，不能用其旧源覆盖本worktree。不要自行重建索引。

## 2. 当前候选、交付及未收尾状态

- App候选提交：`953de99`（父`0372c90`）。
- 最新CI：[46384926547](https://github.com/tangsong404/reach-news/actions/runs/46384926547)。首轮UI失败；同代码rerun后最终success，五项成功。
- 首轮失败是Xcode启动应用超时、pid0后台assertion失败、AX IPC timeout；这些不能当通过，也不能只凭重跑推断所有交互绝无问题。
- 用户已拿到最新未签名IPA：`/var/lib/dsh/reachnews-client/dist/ReachNews.ipa`（主checkout的dist，不是worktree的dist）。最新大小1,142,564bytes。交付前仍应重新校验当前文件与artifact，避免后来被替换。
- 最新缩小Discover截图：`/tmp/compact-screen/discover.png`；临时文件可能清理，重要证据应复制到dist。之前正式目录`dist/creator-46380892346/`是缩小前的截图，不可混淆。
- 当前工作树仅Comet运行时管理的`docs/comet/changes/brief-heading-track/comet-state.yaml`是脏的；不要手改/回滚它。
- **Comet收尾尚未完成**：当前是Build Action `brief-heading-track:117`，session `dsh-creator-build`。它由用户拒绝过大的发现卡后从Verify116返回并已领取。最新Builder模板在`/tmp/compact-return3.json`的data；还没有提交117的紧凑版结果，不能重领、重发115/116或声称归档完成。若临时模板丢失，按正式Runtime恢复入口取得当前任务，不猜字段。
- 本文件是用户要求的文档交接，不等同于Comet结果接受、归档、merge或删除工作区的授权。

## 3. 凭证、权限与GitHub网络

### 禁止复制历史聊天凭证

- 本会话历史曾把GitHub访问Token放在命令中，已构成泄露风险。**必须撤销/轮换旧Token**，不要从旧聊天、日志或临时脚本继续复制。
- 新凭证用环境变量/受控credential helper；不要写仓库、Markdown、提交、URL明文日志。命令错误输出也可能回显带凭证URL，务必脱敏。
- 按用户最新明确要求，已知实际开发凭证保存在同目录 `credentials.local.md`（本地文件，已加入 `.gitignore`，权限600）；新会话从该文件读取，不在日志/回复中回显，也不要强制加入Git。本文不包含秘密值。轮换建议不是继续本地开发的前置条件。
- 测试账号密码/API Bearer目前未掌握确认值，本地凭证文档明确标为缺失；不猜测，不把UI fixture假Token当真实凭证。
- API读Actions/artifact需要相应repo/actions权限；推分支需要contents写权限。CI通过不是Git merge授权。

### 网络报错不全是权限问题

曾出现Empty reply、443 connect timeout和间歇Authentication failed；后续同凭证重试成功。因此：
1. 区分401/403、DNS/TLS/连接超时和git exit code。
2. push报错可能结果未知，先用远端ref/API核对提交再决定重试；不要盲目重复有副作用操作。
3. `git push -4`与`-c http.version=HTTP/1.1`曾改善连接，但不是永久解决。
4. 不要把真实权限错误靠无限重试掩盖；连续失败应报告并保留本地提交。
5. Artifact下载重定向曾遇陈旧缓存401，给API下载URL加唯一查询参数可避旧重定向；仍要鉴权，不绕过服务权限。

## 4. Comet和文件写入边界

- 同一需求沿用Native change `brief-heading-track`；先只读实际工作区`.comet/config.yaml`与`.comet/current-change.json`。selection决定归属，不是default_workflow。
- 已在同一会话流程内不要反复resume-probe，不创建新change、不切Classic。
- 读取完整Rule：`/var/lib/dsh/.dsh/profiles/web/node_modules/comet-dsh-plugin/rules/comet-workflow-guard.md`，再加载comet-native Skill；恢复后以当前安装版本为准。
- Build才允许实现写入。Verify发现问题先回报失败，再按Runtime命令回Build；不要边Verify边修代码。
- 原Action/session/resultTemplate要匹配，不能把历史结果复制到新Action冒充已执行。
- 结果输入失败时沿Runtime给的doctor/recovery核对，修正同一个Action，不重跑结果未知的工作。
- 实际踩过：requestReview.result只能aligned/conflict/blocked，不能填fail；verdict=fail至少要有一项acceptance.result=failed。不能为了过schema随便挑无关条目，应对照验收正文记录真实失败。
- 历史规格长期追加存在互相覆盖的旧要求（例如最初不许pro/三档字号/三栏等）；最新用户明确决定优先。不要只读最初条目就把新功能“修回去”。整体历史验收没有全部重新验证，不能一键全passed。
- 用户只要求写文档时，不顺带merge、归档、推送或清工作区。

## 5. 构建、测试和证据

- 本机Linux无Xcode/swift工具链；真正iOS编译/单测/UI/IPA靠GitHub Actions。
- 本地命令：`node /tmp/swiftparse/check.mjs ReachNews ReachNewsTests ReachNewsUITests`；单文件`node /tmp/swiftparse/one.mjs <file>`。脚本/tmp可丢，不能假设永久存在。
- 已知6个解析误报：DisplayTime的nonisolated(unsafe)，以及APIClientTests/ChannelEditTests/ChannelSubscriptionTests/DTODecodingTests/NormalizationTests中的raw字符串。解析通过不等于Swift类型检查或运行通过。
- `git diff --check`检查格式；每个shell调用都检查exit code。one.mjs可能仅打印FAIL却exit0，必须读输出。
- 五个CI任务：iOS Unit、Offline UI、Visual Preview、Device IPA、Android。IPA成功不代表单测/UI成功。
- DEBUG `-ui-testing`使用内存凭证和fail-closed `ui-fixture.invalid` transport；不是真生产E2E。新增请求必须补fixture响应，否则测试会失败，不能偷偷fallback到网络。
- UI截图来自真实模拟器xcresult导出。ImageRenderer渲染UIViewRepresentable曾变黄色占位，不可用它证明TextKit/UI控件视觉正确。
- 看截图再交付：曾测试绿但AX文字/图标溢出、toolbar标题被玻璃圆背景挤成两行、卡片过高。坐标断言和人工图像检查互补。
- 测试固定时间不要和Date()比较：登录fixture到期导致单测过几天突然失败；注入now测试。相对时间覆盖60秒/1小时/24小时/跨年/未来。
- 异步StubTransport记录数组需加锁，async let并发append会丢写。
- 跨tab后的旧XCUIElement引用可能不再属于活跃树；切回后重新查询。不能用延长sleep掩盖根因。
- 后台job记id，完成收集结果；别起重复监控，别把timeout记passed。

## 6. IPA下载最容易踩的坑

upload-artifact下载的是**外层ZIP，里面才是ReachNews.ipa**。不能将外层ZIP改名.ipa，否则安装器报No Payload。

验证流程：下载artifact.zip → zipfile解出内部IPA → 校验内部顶层Payload、`Payload/ReachNews.app/ReachNews`和Info.plist → 校验ZIP完整性 → 复制主checkout dist/ReachNews.ipa。未签名需用户自行签名安装，不声称可直接App Store安装。

## 7. SwiftUI交互和布局坑

- 多个NavigationLink/Button放同一List行会受automatic按钮行为影响，点错目的地；使用独立buttonStyle，必要时显式NavigationPath按钮路由。
- 用户卡padding必须在Button label内，满宽frame加contentShape(Rectangle)，否则空白/边缘点不到。覆盖多个命中位置测试。
- 父级SwiftUI TapGesture收键盘曾吞文章点击；UIKit非取消touch的observer，避开控件/text input/list cell；不要随便加父点击层。
- 自定义主标题若放内容行、上面还留空导航条，会造成顶部巨大留白。现根标题topBarLeading同字重角色；iOS26工具栏需hidden sharedBackground + intrinsic宽度，否则文字被当圆按钮裁切。
- List grouped会加默认row高度/section padding/separator。卡片用显式SettingsCard中等12pt+clear外背景；外观页要隐藏row/section外分割线，不误删内部必要分隔。
- Remove photo使用固定28pt图标列、20pt SF symbol，HStack文字起点与其它行一致；不是随意Label导致图标和文字不齐；原生alert确认后删。
- 所有确认用原生alert，不自制bubble/confirmationDialog。不要把普通表单主操作做底部通栏大按钮。
- 多行小标题铃铛必须TextKit inline attachment贴最后一个字，不能HStack挤右边/猜字体测量；SwiftUI与UIKit同ResolvedTypography。
- Dynamic Type与90%-115%本地缩放叠加，不重设全局DynamicType或全局可变font。
- 文案克制；未产出/内部Skill配置不是普通读者列表信息。

## 8. 头像的完整处理链

- 原始PhotosPicker数据可能HEIC/超大且有EXIF方向，不能直接标PNG上传。
- AvatarImageProcessor用ImageIO缩略图max1024+方向变换，JPEG真实编码目标512KB/必须<2MB，后台处理；filename/mime匹配。
- 成功后先显示处理后的本地preview，写响应URL；UUID revision使同一URL刷新。失败保留旧preview/revision并显示真实原因。
- 只内存preview不够：重启会空头像。AvatarDiskCache按用户+origin存图，通过token+origin的哈希绑定恢复，不落明文Token；启动/me前可恢复；正常下载也写缓存。
- 删除/注销/换账号清缓存和内存，异步结果检查token/userID/revision，防旧请求覆盖新账号。
- 公开频道creator头像**不能复用当前登录者AvatarView缓存逻辑**，否则可能显示自己的头像。ChannelCreatorView独立公开图片加载、失败默认。
- 缓存/上传单测为临时磁盘/合成图片/transport，并非生产相册E2E；不得声称网络/服务端拒绝被全部消除。

## 9. 当前API与UI决策（避免新会话倒退）

- 套餐最新后端admin/free/pro；Pro有专属金色，badge radius6，不再大胶囊；legacy ultra兼容不能替代真实pro。权限看capabilities，不凭徽标。
- collector-skills已替代connectors：目录GET /collector-skills分页，新建/修改只写collectorSkillIds；旧connectorIDs历史只读不可映射Skill ID。空来源可停用草稿，绑定不自动启用。
- SVG iconUrl拼API origin不是重复/api/v1；公开不带Bearer；控制WebKit无JS/CSP、URL同源与静态XML校验，失败默认；不要把SVG交UIImage当PNG。
- 新creator对象只读{id,name,avatarUrl}，private/deleted/null隐藏；owner仍权限关系。DTO/普通频道/cursor均接入，POST/PATCH不写creator。昵称变化未必触发cursor，需列表/详情重新GET。
- Mine=创建+订阅，仅Mine/Discover；按canEdit区分编辑和只读，不按当前tab误判权限。
- Discover仅标题/摘要/小作者头像+昵称/订阅按钮；无来源/时间/作者前缀；不固定大minHeight，随内容自然高度。测试昵称现在林川，不是“公开频道作者”。
- 首页继续分隔列表，每行右下相对时间；不再日期分组。不擅自套圆角卡。
- Saved不显示数量，缺频道名按ID独立补取，不依赖首页加载。
- 登录logo+Reach News同一行整体居中，Username or email。
- 检查更新尚无真实接口，不造端点或伪报最新版。

## 10. 新会话建议顺序

1. 读本文和development-notes，进入实际worktree，核对git状态。
2. 读Comet配置/selection+完整Rule/Skill，恢复当前117而非重复领取。
3. 核对CI46384926547最新attempt成功，保存紧凑版截图到dist并记录此前超时。
4. 若用户要继续收尾，提交117的真实构建结果，按返回Verify模板逐项核验；不要把历史88项全设通过，也别把旧模板原封提交。
5. 若要再改UI，先看用户最新反馈与截图；若只接续交付，IPA953de99已给用户，不需重跑同代码或重新造包。
6. 获取轮换后的安全GitHub凭证；不要复制历史泄露Token。
