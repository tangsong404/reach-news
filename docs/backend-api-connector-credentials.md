# 连接器凭据：用户自连（后端已上线，2026-12-16）

> 后端权威契约见 [reach-news API.md](/var/lib/dsh/reach-news/API.md) 与 [user-connector-credentials.md](/var/lib/dsh/reach-news/docs/user-connector-credentials.md)。本文件是**给客户端的实现要求**；两者冲突时以服务端 `API.md` 为准。
>
> 后端版本：`3b66cba`。旧的 `GET /api/v1/connectors` 固定返回空数组的契约已被本文件取代。

## 一、产品要求

- 连接器账号归**每个用户自己**。服务端按当前登录用户加密保存，只用于该用户自己拥有的频道；订阅的频道使用频道主人的凭据。
- 需要用户连接的连接器在服务端以 `keys[]` 声明要填的键（例如 `X_COOKIE`、`HEYBOX_COOKIE`、`XHS_COOKIE`、`GITHUB_TOKEN`、`TAVILY_API_KEY`）。一个连接器可能要求多个键。
- **只有全部 `keys[].configured === true` 时 `connected` 才为 `true`**。没有 `keys` 的连接器（如 `dev-news`、`finance-news`）恒为已连接，不需要连接界面。
- 凭据是**只写**的：服务端不回传值、掩码或末尾字符。客户端只能显示“已连接/未连接”，不能显示“••••1234”，也不能在保存后缓存或展示明文。
- 服务端不再提供管理员集中配置。旧的后台环境变量入口已下线；客户端不要尝试访问 `/admin/*`，也不要让用户去找“管理员填凭据”。
- 频道仍可先创建再连接：**服务端不会阻止创建未连接凭据的频道**，但带凭据连接器未连接时，运行会失败并给出可读错误（见下）。客户端必须把“未连接”状态明确展示出来，并提供去连接的入口。
- 用户解绑/轮换后，服务端会在该运行的下一次 Shell 执行前重新校验；不需要客户端额外通知，但客户端刷新时必须以服务端最新状态为准。
- 客户端在登出、切换账号、重新登录后必须丢弃缓存中的连接状态并重新拉取；不同账号的状态绝不共用。

### 界面要求

遵循仓库的 iOS 界面约定（见 `AGENTS.md`）：

- 用“标题 + 控件”完成操作，不写解释性小字；服务端错误原因和必要的空态说明除外。
- 主操作放导航栏（“保存”/“完成”）或列表行内入口；**不要**在页面底部放整宽大按钮。
- 解绑属于破坏性操作：放在行内菜单/行尾入口并二次确认。
- 凭据输入使用安全输入（不自动大写、不自动纠错、不自动补全、关闭密码自动填充），不回显到日志、截图、分析事件或崩溃报告。
- 键名是服务端的稳定标识（如 `X_COOKIE`），可映射为友好的显示名，但提交时必须原样使用服务端返回的 `key`。
- 连接器连接状态不要只依赖频道里的 `collectorSkills`：它不包含凭据状态；用 `GET /api/v1/connectors` 的结果映射。

## 二、接口

除 `POST /api/v1/login` 外都要求：

```http
Authorization: Bearer <mobile session token>
Content-Type: application/json
```

手机端会话不能访问 `/admin/*`。

### 2.1 连接器目录与当前用户连接状态

```http
GET /api/v1/connectors?cursor=<offset>&limit=<n>
```

```json
{
  "items": [
    {
      "id": "skl_...",
      "name": "x-research",
      "kind": "skill",
      "description": "……",
      "iconUrl": null,
      "version": "<sha256>",
      "keys": [
        { "key": "X_COOKIE", "configured": true }
      ],
      "connected": true
    }
  ],
  "nextCursor": null
}
```

- 只返回当前可用且已批准的采集连接器；`keys` 是连接器许可的凭据键，`configured` 是**当前登录用户**的状态。
- `iconUrl` 可为 `null`；`keys` 可为空数组；空键时 `connected` 为 `true`。
- 不含脚本、正文、凭据值、掩码或批准键列表。
- 分页沿用全局约定：`cursor` 是整数偏移，`limit` 缺省 20，最大 100。
- 旧的 `/api/v1/collector-skills` 仍可用于频道创建时的技能枚举，但**不要**用它判断凭据状态。

### 2.2 一个连接器的凭据状态

```http
GET /api/v1/connectors/:id/credentials
```

```json
{
  "id": "skl_...",
  "name": "x-research",
  "keys": [
    { "key": "X_COOKIE", "configured": false }
  ]
}
```

- `id` 来自目录；不是自己的凭据时同样只返回自己的状态，不会暴露他人。

### 2.3 保存或更新一个凭据键

```http
POST /api/v1/connectors/:id/credentials
```

也可以使用 `PUT`，请求体和响应相同：

```json
{ "key": "X_COOKIE", "value": "auth_token=…; ct0=…" }
```

成功 `200`：

```json
{ "key": "X_COOKIE", "configured": true }
```

- 更新同一键直接再次 POST/PUT，无需先删除。
- 服务端校验：连接器当前可用且版本已批准；`key` 在该连接器的许可列表内；`value` 非空、不含控制字符、长度不超过 16384。
- `value` 只能通过 HTTPS 发送；客户端不得记录、展示或回传。
- 值中可以包含分号、等号和空格（Cookie 常见）；不要做 URL 编码、额外转义或截断。服务端按提交的原值保存，只拒绝全空白。
- 值里的换行会被 `400 invalid_credential` 拒绝；输入时应使用单行安全输入框。

### 2.4 解绑一个凭据键

```http
DELETE /api/v1/connectors/:id/credentials/:key
```

也支持 `?key=<KEY>` 或 JSON `{ "key": "<KEY>" }`。`key` 是服务端许可键（大写）。

成功 `200`：

```json
{ "key": "X_COOKIE", "configured": false, "changed": true }
```

- 幂等：本来未连接时返回 `changed: false`，`configured: false`。
- 解绑只影响当前用户自己。

### 2.5 错误

所有非 2xx 都是 `{"error":{"code":"…","message":"…"}}`，`message` 可直接展示。

| HTTP | code | 触发条件 / 客户端动作 |
|---|---|---|
| 401 | `unauthorized` | 会话过期或无效：清本地凭证回登录页 |
| 400 | `invalid_credential` | 值为空、含控制字符或超过 16384：保留输入让用户修正 |
| 400 | `credential_not_permitted` | 这个键不在当前连接器许可列表：刷新目录 |
| 400 | `invalid_credential_key` | 键格式不合法：按服务端返回刷新 |
| 403 | `skill_disabled` / `skill_deleted` / `collector_role_required` / `shell_entrypoint_required` | 连接器不可用或版本结构不满足：刷新目录并禁用入口 |
| 403 | `skill_approval_required` | 连接器版本尚未批准：提示暂时不可用，刷新目录 |
| 404 | `skill_not_found` | 连接器不存在或已删除：从列表移除，回到目录 |
| 405 | `method_not_allowed` | 仅排查，不应由正常界面触发 |

`GET /api/v1/connectors` 自身只返回可用连接器；如果保存时连接器刚好被停用/换版本，按上表处理。

## 三、频道与运行的要求

- 频道字段仍叫 `collectorSkillIds`，与目录里的 `id` 相同。创建/编辑频道时，对每个已选连接器用目录结果检查 `connected`。
- 已选但未连接的连接器必须显示“未连接”警示，建议提供“去连接”入口。服务端允许创建，但运行会失败；不要伪装为可正常运行。
- 频道主人是谁，就用谁的凭据；订阅者不需要也无法为别人的频道填凭据。
- 运行失败时服务端可能返回这些可读文本：
  - `尚未连接「x-research」：请在客户端填写 X_COOKIE 后重试`
  - `凭据无法解密：X_COOKIE，请在客户端重新填写`
  - `采集权限或版本已改变，请重新运行`
  客户端应直接展示服务端文本，并提供跳转到对应连接器详情的动作；不要自动重试或循环重建运行。
- 不要根据“凭据错误”自动清空用户已填写的频道；只更新目录状态。
- 没有凭据的连接器不应展示连接入口；有 `keys` 的连接器按行展示每个键的状态。

## 四、建议的交互

1. 在账号/设置或连接器入口提供“连接器”列表：显示名称、图标（有则显示）、`connected` 状态；有 `keys` 且 `connected=false` 的显示未连接标记。
2. 点开连接器详情：每个 `key` 一行，显示原始键名或友好名称 + “已连接/未连接”；已连接行提供“更新”（重新填值）与“解除连接”（二次确认）。
3. 输入页：导航栏右侧“保存”，空值禁用保存；失败显示服务端 `message`；成功只提示“已连接”，然后返回并刷新目录/详情。
4. 退出登录/切换账号时清空本地连接器状态缓存；重新登录后重新拉取。
5. 频道创建/编辑页的已选连接器列表显示连接状态；运行失败页展示服务端错误，并在错误属于凭据类时给出去连接的入口。

## 五、验收清单

1. A 用户登录后 `GET /api/v1/connectors` 显示连接器，A 未连接时为 `connected=false`，保存 X 凭据后变为 `true`，GET 响应不含凭据值或掩码。
2. A、B 两个用户分别保存同一连接器的不同值：A 的状态不影响 B；解绑 A 后 B 仍为 `connected=true`。
3. A 解绑后状态变 `false`，再保存可恢复；保存空串/超长/含换行得到 `400 invalid_credential`。
4. 未批准的键保存得到 `400 credential_not_permitted`；停用/未批准连接器得到对应 403；会话过期得到 401 并回登录页。
5. 无 `keys` 的连接器显示为已连接，且不出现连接入口。
6. 频道 owner 未连接时启用频道/手动运行，运行失败文本含“尚未连接”，客户端能跳到该连接器详情；客户端不自动重试。
7. 界面符合 iOS 约定：导航栏操作、无底部整宽按钮、无无意义说明小字、解绑有二次确认。
8. 保存与解绑不会在日志、分析、错误上报、截图或缓存中留下凭据值。

## 六、非目标

- 本版不提供管理员或运营代填用户凭据的入口；不要设计“管理员统一配置”或“平台共享凭据”。
- 不提供查看/复制已保存凭据的能力；服务端没有返回明文或掩码的接口。
- 不要把凭据写进频道提示词、日报正文、评论、Ask 消息或连接器 Skill 文件。
- 客户端不需要实现 OAuth 跳转；本期是直接填写服务端声明的凭据键。
