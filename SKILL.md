---
name: dictionary-pen-second-system
description: 为安卓词典笔构建“不破坏原系统”的 Alpine 第二系统，完成 DRM 显示、触摸映射、自绘 UI、QQ/语音集成以及黑屏、触摸失效、闪屏、重复扫码等真机排障的可移植工作流。适用于任何具备文件读写与 shell/ADB 能力的 AI；当用户要求破解/改造词典笔、安装安卓或做第二系统、适配 QQ 或语音输入、排查词典笔无法开机/黑屏/闪屏/触摸没反应/每次都要扫码时使用。
---

# 词典笔第二系统：可移植工作流

本 Skill 面向任意 AI Agent。不依赖特定平台的工具名：只需文件读写、shell 与 ADB。Windows PowerShell、macOS/Linux bash、WSL 均可执行，按当前环境替换命令外壳。

## 硬性约束

1. **不刷写、不擦除原厂分区**；只使用 `/userdisk` 等用户数据分区和原厂已有的启动钩子。
2. 所有 ADB 命令必须带 `-s <SERIAL>`，避免误操作其他设备。
3. 修改前先备份关键文件，保留可恢复路径；设备命令尽量写成 `.sh` 脚本推到设备再执行，避免多层引号。
4. 不要私自给真实 QQ 好友/群发消息；不要把 QQ 号、联系人、聊天内容或任何账号/服务凭证写进技能、日志、回复或文档。
5. 没有用户确认，不部署未经真机验证的破坏性操作；所有功能以真机截图、进程状态和日志为准。

## 阶段 0：勘察与路线选择

先收集事实，再决定是否做 Android 或 Alpine：

```sh
adb devices -l
adb -s <SERIAL> shell 'getprop ro.product.model; uname -a; cat /proc/uptime; ls /userdisk'
adb -s <SERIAL> shell 'ls -l /dev/fb0 /dev/dri/card0 2>&1; head -40 /proc/bus/input/devices'
adb -s <SERIAL> shell 'ls -l /dev/binder* /dev/hwbinder* /dev/ashmem* 2>&1; grep -E "overlay|binder" /proc/filesystems; ls /sys/fs/cgroup'
```

路线判断：
- 有 `/dev/binder*`、`/dev/ashmem*`、overlayfs、cgroup：可考虑 Android/容器方案。
- **缺少 binder/ashmem/overlay/cgroup（常见于 RK3562 词典笔）：不要折腾 Android APK 或 redroid**（无法运行），也不要刷原系统；走 Alpine chroot 第二系统。
- 没有 `/dev/fb0` 但有 `/dev/dri/card0`：走 DRM 显示（connector/crtc + dumb buffer）。
- 触屏看 `/proc/bus/input/devices` 找到 `Handlers=... eventN`，以实际设备为准，不要假设 event2/event4。

## 阶段 1：建立第二系统骨架

1. 在 `/userdisk/alpine` 准备 Alpine arm64 rootfs，chroot 内 `/` 即 `/userdisk/alpine`，chroot `/tmp` 即设备 `/userdisk/alpine/tmp`。
2. 编写 `/userdisk/enter.sh`：
   - 挂载 `/proc`、`/sys`、`/dev` 到 Alpine；若有 Ubuntu 嵌套 chroot，直接把宿主 `/proc`、`/sys`、`/dev` bind 到 Ubuntu 并再 bind Alpine 的 `/ubuntu`，用 `grep ' /path ' /proc/mounts` 判断挂载，不要用 BusyBox `mountpoint`。
   - 同步 `/etc/resolv.conf`。
   - 启动守护：`chroot /userdisk/alpine /usr/local/bin/penui2 --watch >> /userdisk/alpine/tmp/penui.log 2>&1 &`
3. 开机自启：优先复用原厂已有 init 钩子（例如 `/etc/init.d/S99_run_test_scripts` 调用 `/userdisk/skip_re/skip_login.sh`），只追加启动入口，不改系统分区。
4. 写 `/userdisk/restart_pen2.sh`：按 pid 文件杀 enter，不要用 `pkill -f 'enter.sh'`（会匹配 adb shell 自身）；再启动 enter。
5. 记录 pid 到 `/userdisk/enter.pid`，重启用 re-mount 脚本或 `restart_pen2.sh`。

## 阶段 2：显示、触摸与自绘 UI

- **显示**：打开 DRM `/dev/dri/card0`，查 connector/crtc/mode；用 dumb buffer + `setcrtc`。逻辑画布必须按屏幕实际分辨率换算（可在主机侧缩放到设计稿）。
- **触摸**：读取 `eventN` 原始 `ABS_X/ABS_Y`（或 `ABS_MT_POSITION_X/Y`），先映射到逻辑 UI 坐标；用校准文件或逻辑比例记录。输出必须用 `input_sync`。
- **文件触发 IPC**（便于任意 AI 与脚本验证）：
  - `penui_open`：打开第二系统；`penui_close`：退出回原厂。
  - `penui_tap`：写 `x y`；`penui_swipe`：写 `x1 y1 x2 y2`。
  - `penui_shot`：触发截图；可选 `tinject2 rawx rawy hold_ms` 走真实 event 注入。
- **接管原厂 UI**：进入第二系统时记录并 `SIGSTOP` 原厂 `miniapp`，暂停扫描守护；退出时 `SIGCONT` 恢复原厂 UI、恢复扫描；用 `/tmp/penui_active` 标记接管中。
- **异常退出恢复**：`--watch` 启动时发现 `penui_active` 残留，应 `SIGCONT` 原厂 `miniapp`、unlink 标记、恢复扫描守护，避免原厂界面长期冻结。
- **UI 循环**：单文件 C（或等价实现）+ 明确 view 状态机 + `on_release` 分发；改动前先 Grep 现有 view/render/on_release，不要整段重写。

## 阶段 3：屏幕、触摸与黑屏 / 闪屏规则（关键）

先记录实际路径，不要硬编码：
- 背光：`/sys/class/backlight/<name>/{brightness,actual_brightness,bl_power,max_brightness}`。
- 触摸休眠：优先查驱动 sysfs（例如 `/sys/devices/platform/.../sitronix_ts_spi.0/ts_suspend` 或 `grep -r ts_suspend /sys`）。

规则：
1. **只在实际需要时写背光**：`bl_power != 0` 才写 `0`；`actual_brightness != user_brightness` 才写目标亮度。每 0.4 秒无条件重写会导致肉眼闪烁。
2. **第二系统运行期间每 0.4 秒保活背光**，防止原厂休眠把 `bl_power` 置 4 或亮度置 0。
3. **触摸恢复必须晚于画面恢复**：进入 UI 且 `setcrtc` 成功后，至少等 1.2 秒，检测 `ts_suspend` 为 true/1 才写 `0` 恢复。不要放在 `--watch` 启动恢复里；CRTC 关闭时过早写 `0` 会触发 `valid FW (compare) fail` → `report_tp_unvalid` → 内核 ESD 屏幕重置循环（表现为黑亮交替闪）。
4. **禁止**用 unbind/rebind 驱动来恢复触摸：probe 可能重复注册平台设备导致 `/dev/input/eventN` 消失。若已进入固件校验失败/ESD 循环：停止 penui2 → `rmmod sitronix_ts` → `insmod /vendor/lib/modules/sitronix-ts.ko`（路径/模块名按实际）→ 重启 `enter.sh`；不行则让用户手动断电重启。
5. **区分“屏幕亮但触摸死”和“真黑屏”**：
   - ADB 在线、原厂/第二系统进程为 `T` 态、`bl_power=4`、`actual_brightness=0`：背光被休眠 + 原厂界面被冻结 → 保活屏幕、恢复原厂进程。
   - 屏幕亮但触摸无反应：查 `dmesg | grep -i sitronix`、`ts_suspend`；**注入点击成功不代表真实触摸正常**（注入绕过硬件）。
   - 闪屏：查 `dmesg | grep -E 'ST ERR|report_tp_unvalid|esd_mipi|valid FW'` 与背光状态是否在变；按规则 3/4 处理。

## 阶段 4：应用适配

### QQ（完整可用标准）

- 方案：Ubuntu 24.04 arm64 chroot（如 `/userdisk/ubuntu`）+ Node 24 + `qq-native-client`；Alpine 通过 `/ubuntu` bind 访问输出目录。
- 必须使用绝对 Node 路径（如 `/opt/node24/bin/node`）；裸 `node` 会导致 SDK 子进程 `spawn node ENOENT`。
- 后台常驻服务负责：登录 → `listFriends/listGroups` → 事件监听 → `getHistory` → 命令轮询；输出状态/联系人/聊天/通知文件，UI 轮询显示。
- **登录持久化**：
  - 保存登录数据目录（如 `/opt/qqtest/data`）与 UI 状态文件；绝不为了刷新会话而移动/删除 `data`。
  - 启动先 `login({method:'restore'})`；超时给足（建议 45 秒），超时只报错并提示重试（或退出 QQ 后重进），**不要自动回退到二维码**。
  - 只有明确 `No restorable login record` 才进入二维码登录。
- **历史消息**：`getHistory(peer,{limit:30, reverse:true})`；不带 `reverse:true` 往往只返回 0~1 条。
- **会话列表**：按最近消息时间倒序；首次可在后台低并发拉每个联系人最近一条做预览，并持久化 `seeded` 标记，之后启动不再全量扫描。
- **发送**：命令协议 `send\t<text>`；群聊 `sendGroupMessage`，私聊 `sendPrivateMessage`；真实发送必须经用户明确同意。
- **UI 细节**：聊天页气泡绘制后重绘顶部栏防遮挡；过滤 emoji 避免小屏缺字；发送键盘支持中文拼音、空格、删除、发送。

### 语音输入

- 录音参数不要写死 `hw:1,0`：若 `arecord -D hw:1,0 -c 1` 报通道不支持，改用 `plughw:1,0 -f S16_LE -r 16000 -c 1 -d 3 -t wav`。
- 脚本输出协议：`OK|<text>` / `ERR|<msg>` 写结果文件并写 done 标记；UI 在 done 后读取并填入输入框，不自动发送。
- 语音识别服务由用户自行在设备本地配置；本 Skill 不包含、不保存、不读取任何语音服务配置或凭证；无本地识别模型时明确标注能力限制，不要假装离线可用。

## 阶段 5：真机验证清单

每次改动后至少验证：
1. 设备在线且序列号正确；进程状态（enter/watch/UI/原厂）符合预期。
2. 日志关键行（启动、接管、退出、恢复）；`dmesg` 无新增触摸固件/ESD 报错。
3. 触发 `penui_shot` 截图并实际查看画面；不要只看文件存在。
4. 注入点击验证 UI；至少一次用户真实手指触摸反馈（必要时请用户确认）。
5. 连续采样背光状态 3–5 秒确认不闪：`bl_power,actual_brightness,brightness` 不变。
6. 退出回原厂界面、再进入第二系统，确认原厂未损坏、可恢复。

## 按需读取参考

- `references/device-profile.md`：第二支笔（YDPX7-2 / RK3562）实测路径、坐标与模块参数模板。
- `references/adb-credentials.md`：各型号 ADB 密码兜底表、三支笔的实测状态与免密 root 做法（含明文，仅限私有仓库）。
- `references/qq-voice.md`：QQ 常驻服务、状态文件、SDK 参数与语音脚本细节。
- `references/troubleshooting.md`：黑屏、触摸死、闪屏、重复扫码的现场诊断与恢复步骤。
- `references/visual-demos.md`：为演示/动效视频制作配图时的画面规范（可选）。