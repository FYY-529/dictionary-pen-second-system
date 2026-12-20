# QQ 与语音输入适配细节

## QQ 运行环境

- Ubuntu 24.04 arm64 chroot（例：`/userdisk/ubuntu`），Alpine 内通过 `/ubuntu` 访问。
- Node 24：如 `/opt/node24/bin/node`；npm 工程 `/opt/qqtest`；依赖 `qq-native-client` + 平台包 + `silk-wasm`。
- 启动命令必须用绝对 Node 路径：
  ```sh
  chroot /ubuntu /usr/bin/env -i HOME=/root PATH=/opt/node24/bin:/usr/bin:/bin \
    /opt/node24/bin/node /opt/qqtest/qq_login.mjs > /tmp/qq_login.log 2>&1 &
  ```
- 嵌套 chroot 的 `/proc`、`/sys`、`/dev` 必须存在，否则 SDK 报 `spawn ... ENOENT`。

## 后台服务职责

常驻 worker：登录 → `listFriends` / `listGroups` → 事件监听 → `getHistory` → 命令轮询；把状态写到输出目录给 UI：

- `qq_status`：`starting` / `prepared` / `qr` / `scanned` / `authenticated` / `syncing` / `ready` / `error...`
- `qq_qr.raw` / `qq_qr.png` / `qq_url`
- `contacts.tsv`：type、id、name、last preview、time、unread（按最近时间倒序）
- `chat.tsv`：mine(0/1)、time、name、text；`chat_peer.tsv`；`chat_status`
- `notice`、`cmd`、`qq_login.log`

持久化：`/opt/qqtest/data`（登录数据）与 `/opt/qqtest/ui_state.json`（联系人、预览、历史缓存、`seeded` 标记）。启动时清空 `out` 下的临时状态文件，但**绝不删 `data` 和 `ui_state.json`**。

## 登录持久化（重点）

1. 优先 `login({ method: 'restore' })`；认证后同步可能较慢，超时设 **45 秒**。
2. 超时只报错提示“恢复登录超时，请退出 QQ 后重试”，**不要自动触发 `reconnect({ method: 'qr' })`**，避免每次重新扫码。
3. 只有明确返回 `No restorable login record` 时才进入二维码登录。
4. 不要为了刷新会话数据去移动/删除 `data` 目录（会强制重新扫码）。
5. worker 退出/重进后仍保留登录状态；登录成功后写入 `AUTHENTICATED` / `RESTORE_OK` / `LOGIN_OK` 便于验证。

## 历史和发送

- `getHistory(peer, { limit: 30, reverse: true })`；缺 `reverse: true` 时仅返回 0~1 条。
- 首次会话列表预览：后台低并发（如 3）对联系人拉 `getHistory(peer,{limit:1,reverse:true})`，写入持久化；完成后 `ui_state.json` 写 `seeded: true`，之后跳过。
- 打开聊天：`open\t<type>\t<id>\t<name>`；发送：`send\t<text>`（群 `sendGroupMessage`，私聊 `sendPrivateMessage`）；刷新：`refresh`。
- 发送是真实外部副作用，必须经用户明确指定收件人和内容；测试只验证接口和 UI 动作，不私自发测试消息。
- 文本清洗过滤 emoji 区段，避免小屏缺字：`\u{1F000}-\u{1FAFF}`、`\u{2600}-\u{27BF}`、`\u{FE0F}`、`\u{200D}`。
- 小屏 UI：会话列表按最近时间排序并显示首字头像、预览、未读红点；聊天页气泡左右分布；绘制后重绘顶部栏防遮挡；键盘支持拼音、空格、删除、发送。

## 语音输入

- 语音脚本：`voice_asr.sh`、`voice_asr.py`；录音与 UI 输入协议按下方执行，识别服务由用户在设备本地自行配置。本 Skill 不包含任何语音服务配置、账号或凭证，也不要把凭证写入输出。
- 录音命令：
  ```sh
  arecord -D plughw:1,0 -f S16_LE -r 16000 -c 1 -d 3 -t wav /tmp/penui_voice_rec.wav
  ```
- 输出协议：写 `/tmp/penui_voice_out.txt`（`OK|<text>` 或 `ERR|<msg>`）与 `/tmp/penui_voice_done`；UI 读取后 `kb_push` 填入输入框并提示“语音已输入：…”，不自动发送。
- 常见错误码（示例）：3=wav 无效，4=鉴权失败，5=服务调用失败，6=空结果。
- 没有本地识别模型时，语音识别依赖用户自行配置的服务；本 Skill 不包含该配置，也不宣称离线可用。

## 排障要点

- `pkill -f '[q]q_login.mjs'` 不要与包含 `qq_login.mjs` 明文命令放在同一个 shell 调用中（会匹配自身）；优先通过 UI 的“退出 QQ”调用 `qq_stop_worker()`。
- 检查状态：
  ```sh
  tail -60 /userdisk/alpine/tmp/qq_login.log
  cat /userdisk/ubuntu/opt/qqtest/out/qq_status
  ls -la /userdisk/ubuntu/opt/qqtest/data
  ```
- 若 status 一直是 `syncing`：给足时间等待；检查 `/opt/qqtest/data` 是否有锁文件 `.qq-native-client.lock`；确认 `proc` 挂载正确。
- 不要输出真实 QQ 号、联系人名、群名或聊天内容到文档或回复中。
