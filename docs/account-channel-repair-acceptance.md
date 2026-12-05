# 登录、头像、收藏与频道分类修复验收

候选 `36a5f63`，CI [46351407572](https://github.com/tangsong404/reach-news/actions/runs/46351407572) 最终五任务成功。保留首页分隔列表。

| 要求 | 证据 |
|---|---|
| 登录品牌放大居中 | 实际英文登录截图72pt logo/32pt标题；UI断言品牌midX与屏幕中心差≤8pt；Username or email可见 |
| 图片上传前处理 | ImageIO缩略图最大1024px、EXIF方向烘焙、JPEG真实数据与mime/扩展名匹配；目标512KB，必须<2MB；后台detached处理 |
| 头像成功即时刷新 | 单测成功即保存上传后的本地预览、响应URL写profile、UUID缓存revision改变同一路径URL；再refreshProfile；AvatarView优先显示previewData |
| 失败不覆盖头像 | 单测第三次上传413保留既有preview/revision，错误为服务端实际message；非法图片不发网络请求；logout清preview/revision |
| 收藏频道名补全 | 保存日报不带channelName时独立GET频道按ID补取，单测与离线UI fixture验证，不依赖首页频道名 |
| 分类栏 | 原生segmented Mine/Subscribed/Discover，UI切换并截图；不再小字分组或discover折叠 |
| 隐藏内部文案 | missed不产出不生成chip；列表/订阅只读CollectorSourcesView不显示内部配置提示/raw缺失ID；编辑有“请选择采集来源”普通文案 |
| 既有导航 | 同一候选UI重跑后文章打开/返回/搜索键盘/卡片命中等完整回归成功 |

失败历史：首轮e362dbc UI在搜索键盘后点文章超时失败；36a5f63首轮在用户卡命中等待Account失败；两轮均为不同已有交互测试，未抹去。36a5f63相同代码重跑全套成功，不能据此保证无偶发风险。

限制：头像上传测试为注入transport与合成图片，不是生产相册/生产服务器端到端；各失败类型仍可能发生（网络、服务器拒绝）。没有声明压缩能消除全部上传失败。UI为iPhone17Pro离线fixture。

截图目录：主工作区 `dist/account-repair-46351407572/`，包含login-brand-centered、saved-resolved-channel、channels-mine/subscribed/discover-category。
