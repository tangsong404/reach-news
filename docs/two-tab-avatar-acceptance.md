# 两栏频道与头像缓存验收

候选7c80443，CI [46370920902](https://github.com/tangsong404/reach-news/actions/runs/46370920902) 五任务全成功；同实现前候选e7b5933亦五任务成功。

- Mine合并创建+订阅，按channel.canEdit选择编辑/只读卡和导航；两栏仅Mine/Discover。实际UI fixture同时提供创建/订阅，断言两栏及订阅频道在Mine。
- Discover改完整卡，min136内容高度+上下padding；UI断言卡高>=140pt。无时间和采集来源，名称/摘要/订阅按钮；截图已检查。
- **发布者未实现显示：后端src/server.mjs频道DTO当前无发布者名称，owner只是权限关系，未伪造用户名。需后端增加真实发布者字段。**
- Saved/收藏入口去数量。
- 登录logo+title同一HStack整体居中；真实英文截图已检查。
- Pro独立金色底、深金字与细边框，真实Me截图确认不再落灰色fallback。
- Remove photo左对齐整行，原生确认后调用删除，保留取消。
- AvatarDiskCache按user+origin存图片，token+origin哈希绑定恢复账号，SessionStore启动在/me前恢复缓存；上传和正常远程加载更新，删除/logout/切换清除；不存明文token。
- 单测真实临时磁盘重建、不同账号/token/origin隔离、/me之前恢复、logout清理、上传写盘和删除清盘通过。生产冷启动照片与删除UI未做相册端到端，不冒充测试覆盖。

截图取自同实现e7b5933真实iPhone17Pro离线fixture；最终7c80443只增加测试，不改App代码。路径主工作区dist/twotabs-46370920902。
