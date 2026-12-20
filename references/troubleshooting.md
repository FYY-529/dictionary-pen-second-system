# 现场诊断与恢复手册

## 通用诊断顺序

1. 确认设备在线：`adb devices -l`，必要时重启 adb server 后重试。
2. 看进程状态：
   ```sh
   ps -o pid,stat,args | grep -E 'miniapp|penui2|enter.sh|guardian_run|node' | grep -v grep
   ```
   `T` 表示被 `SIGSTOP` 冻结；`S`/`R` 正常。
3. 看接管标记：`ls -l /userdisk/alpine/tmp/penui_active`。
4. 看显示与触摸：
   ```sh
   BL=/sys/class/backlight/backlight
   cat $BL/bl_power $BL/brightness $BL/actual_brightness
   TS=$(find /sys/devices -name ts_suspend 2>/dev/null | head -1)
   cat "$TS"
   ```
5. 看日志与内核：
   ```sh
   tail -40 /userdisk/alpine/tmp/penui.log
   dmesg | grep -iE 'sitronix|ST ERR|report_tp_unvalid|esd_mipi|drm:vop2|panel' | tail -30
   ```
6. 截图确认实际画面：写 `penui_shot`，拉取 `/userdisk/alpine/tmp/penui_shot.raw` 转 PNG 并查看。

## 情形 A：黑屏 / 看起来无法开机，但 ADB 在线

典型证据：原厂 `miniapp`/`runCapFrame` 为 `T`；`penui_active` 残留；`bl_power=4`；`actual_brightness=0`。

恢复：
```sh
touch /userdisk/alpine/tmp/penui_close
sleep 2
sync
```
等待日志出现 `takeover: ui child exit=0`、`scanner: resumed ...`、`takeover: native ui restored`。若屏幕仍黑，恢复背光：
```sh
echo 0 > /sys/class/backlight/backlight/bl_power
echo 72 > /sys/class/backlight/backlight/brightness
```
随后部署/重启修复版 `penui2`。

## 情形 B：屏幕亮但触摸没反应

典型证据：注入 `penui_tap`/`tinject2` 能操作 UI，但真实手指无效；`ts_suspend=true`；`dmesg` 有 `sitronix_ts_suspend`、无 resume 或固件错误。

处理：
1. 确认当前是否在第二系统 UI、CRTC 已输出。
2. 在 UI 循环运行至少 1.2 秒后检查 `ts_suspend`，为 `true` 才写 `0`。
3. 若驱动已经进入固件校验失败循环（`valid FW compare fail` / `IC Status doesn't update` / `esd_mipi_te_reset`）：
   - 先退出/停止 `penui2`（`penui_close`，必要时按 `/userdisk/enter.pid` 杀 enter + `pkill -f '[p]enui2 --watch'`）。
   - `rmmod sitronix_ts` → `insmod /vendor/lib/modules/sitronix-ts.ko`；确认 `/dev/input/event4` 重建。
   - `setsid sh /userdisk/enter.sh &`，再重新进入第二系统。
   - 仍不行请用户手动关机重启（不要自动化重启系统）。
4. 严禁通过 `echo spi0.0 > .../unbind` + `bind` 来重启驱动（会导致平台设备重复注册、触摸设备节点消失）。

## 情形 C：屏幕黑亮交替闪

典型证据：高频率采样 `bl_power/actual_brightness/brightness` 周期性跳变（如 72→0→75→72、`bl_power` 4→0）；`dmesg` 反复出现：
- `[ST ERR] valid FW (compare) fail`
- `[ST ERR] report_tp_unvalid!`
- `zk esd_mipi_te_reset`
- `[drm:vop2_crtc_atomic_disable]` / `atomic_enable`

根因通常是过早恢复触摸，或反复无条件重写背光。处理：
1. 停止 UI 会话（`penui_close`），检查/修正 `screen_keep_awake`：只在 `bl_power != 0` 时写 0；只在 `actual_brightness != user_brightness` 时写亮度。
2. 触摸恢复从 `--watch` 启动恢复里移除；仅在 UI 启动 ≥1.2 秒后每个 0.4 秒节拍检查 `ts_suspend`。
3. 按情形 B 第 3 步重载驱动清除异常状态，重启 `enter.sh` 并重新进入。
4. 连续监测 3–5 秒：状态只出现一次稳定值，`dmesg` 的 ESD 错误计数不再增加，才算通过。

## 情形 D：QQ 每次都要重新扫码

按顺序检查：
1. `/opt/qqtest/data` 是否仍在、是否被移动/删除；`ui_state.json` 是否保留。
2. 失败日志是 `RESTORE_MISS No restorable login record`（只能重扫）还是 `RESTORE_MISS restore timeout`（超时太短，错误地回退到二维码）。
3. 把恢复登录超时设为 45 秒；超时只写错误提示并退出，不调用 QR reconnect。
4. 启动后等 10–20 秒看日志是否 `AUTHENTICATED` → `RESTORE_OK` → `LOGIN_OK`；不要中途杀 worker。
5. 测试时不要在命令里同时出现 `qq_login.mjs` 明文和 `pkill -f '[q]q_login.mjs'`，避免自杀。

## 情形 E：语音识别意外结束

1. 检查 `/tmp/voice_asr.sh`、`voice_asr.py` 是否存在、可读；识别服务由用户自行在设备本地配置，本 Skill 不包含任何服务配置或凭证。
2. 手动录音测试：
   ```sh
   arecord -D plughw:1,0 -f S16_LE -r 16000 -c 1 -d 3 -t wav /tmp/test.wav
   ls -l /tmp/test.wav
   ```
   验证文件非空、peak 非静音。
3. 直接跑识别脚本看 `OK|` / `ERR|` 与返回码；日志确认 `voice start` 后有 `voice done`。
4. 没有本地识别模型时说明能力限制，不宣称离线可用，也不读取或输出任何服务配置或凭证。

## 安全回退

- 退出第二系统：`touch /userdisk/alpine/tmp/penui_close`（或已有退出 UI 按钮）。
- 如第二系统损坏但原厂正常：停止 `enter.sh`/`penui2` 即可；开机钩子只追加启动，不影响原厂。
- 不删除 `/userdisk/alpine` 之外的系统文件；所有诊断脚本和临时文件可清理在 `/userdisk/alpine/tmp/`。
