# 首页相对时间与 Collector Skill 迁移验收

候选 `bcf23ae`，CI [46119959452](https://github.com/tangsong404/reach-news/actions/runs/46119959452)：iOS 单测、实际模拟器 UI、预览、设备 IPA、Android 全部成功。

| 范围 | 结果与证据 |
|---|---|
| 首页日期分组删除 | UI断言feed-date-header不存在，实际截图无日期分组；单条时间位于行下半部、右半部 |
| 时间规则 | BriefRelativeTimeTests覆盖59/60/3599/3600/86399秒、未来时间、24小时日期、跨年、英文；TimelineView每30秒刷新 |
| Skill目录 | CollectorSkillTests验证/collector-skills多页拉取，不假定默认来源 |
| 写请求 | 单测POST停用草稿、PATCH仅collectorSkillIds，无connectorIds/iconUrl；旧create(connectorIDs:)本地拒绝不发请求 |
| DTO与失效绑定 | 单测保留collectorSkills不可用message/reason/iconUrl/collectionStatus，不以历史connectorIDs自动映射Skill |
| 启停语义 | 新建默认停用，独立启用开关；绑定后不自动恢复，单测changes.enabled仍nil；启用校验所有所选来源有效 |
| UI来源选择 | 实际模拟器打开新建、打开来源选择、选择离线Skill、完成，验证启用入口存在，截图检查 |
| SVG | HTTPS同origin与路径限制、公开无Bearer/无cookie/拒绝redirect；64KB MIME XML静态校验，WKWebView无JS和CSP网络资源限制；null/HTTP失败默认符号；URL根解析及恶意/损坏SVG单测通过 |
| 用户卡套餐右置 | 已查看实际Me截图，tier位于右侧；头像用户名邮箱在左；整卡多位置点击测试仍通过 |

## 限制

- 图标有效但WebKit不支持其具体SVG绘制特性时，未用JS读取img解码成功事件；请求/格式/导航失败有回退。UI fixture图标为null，远程真实SVG的生产渲染未声称已测试。
- 无生产频道写入操作；接口写字段和草稿以注入transport单测验证，不冒充生产端到端成功。
- UI为中文iPhone17Pro离线fixture；并非所有设备、所有大字号都完整验证。
- 检查更新接口仍未提供，没有虚构端点。

截图在主工作区 `dist/migration-46119959452/`。IPA已从artifact外层zip解出并验证Payload结构。
