# 设备档案与实测参数（模板）

> 以下以第二支词典笔 YDPX7-2 CHN PLUS（RK3562，OS 4.9.7，Android 伪装 `occam`）为实测记录；其他设备必须重新探测，不要直接照抄路径。

## 识别信息

- 型号：`YDPX7-2 CHN PLUS`；平台：RK3562，4×Cortex-A53，约 1GB RAM + swap；`/userdisk` 约 44G。
- 序列号：用 `adb devices -l` 读取实际值，下文以 `<SERIAL>` 代替（所有 ADB 命令带 `-s <SERIAL>`）。
- ADB：宿主机路径按环境替换，如 `C:\...\adb.exe` 或 `adb`。

## 关键路径

| 用途 | 路径 / 接口 |
|---|---|
| 第二系统根 | `/userdisk/alpine`（chroot 内 `/`） |
| chroot tmp | `/tmp` = 设备 `/userdisk/alpine/tmp` |
| Ubuntu chroot | `/userdisk/ubuntu`，Alpine 内 `/ubuntu` |
| 入口脚本 | `/userdisk/enter.sh`，pid `/userdisk/enter.pid` |
| 开机钩子 | `/userdisk/skip_re/skip_login.sh`，由 `/etc/init.d/S99_run_test_scripts` 启动 |
| 重启守护 | `/userdisk/restart_pen2.sh`、`/userdisk/remount_restart.sh` |
| UI 二进制 | `/userdisk/alpine/usr/local/bin/penui2`、`penplay` |
| 编译脚本 | `/userdisk/alpine/tmp/cc2.sh`（约 2 分钟），产物 `penui2_test` |
| 日志 | `/userdisk/alpine/tmp/penui.log`、`qq_login.log`、`penui_voice_*.log` |

## 显示

- 无 `/dev/fb0`；DRM `/dev/dri/card0`，connector 124（DSI-1），CRTC 68，mode `280x936@60`，pitch 1152。
- 逻辑画布 `172x560` BGRA（宽高比 0.307，贴合 280x936）。
- 背光：`/sys/class/backlight/backlight/{brightness,max_brightness,actual_brightness,bl_power}`；`bl_power=4` 为息屏，写 0 后还要写 `brightness` 恢复；`UI_BRIGHTNESS=72`，`BL_MIN=16`，可选 `/etc/penui-brightness` 覆盖。
- 屏幕保持逻辑：
  ```c
  blp = read_int(BL_POWER, 0);
  if (blp != 0) write_int(BL_POWER, 0);
  act = read_int(BL_ACT, -1);
  if (act != user_brightness) write_int(BL_PATH, user_brightness);
  ```
  仅在需要时写，避免闪烁。

## 触摸

- `/dev/input/event4`，`sitronix_ts_spi`；原始 X `0..279`，Y `0..935`；逻辑映射 `171/279`、`559/935`。
- 注入工具：`tinject2 rawx rawy hold_ms`（chroot 内 `/tmp/tinject2`）；`penui_tap` / `penui_swipe` 写逻辑坐标。
- 触摸休眠控制：`/sys/devices/platform/ff220000.spi/spi_master/spi0/spi0.0/sitronix_ts_spi.0/ts_suspend`（读取 `true/false`；写 `0` 触发 `sitronix_ts_resume`，写 `1` 触发 suspend）。
- **重要**：该 sysfs 只能在画面（CRTC）已正常输出、UI 启动至少 1.2 秒后检查；若 `true` 才写 `0`。不要在 `--watch` 启动时或 CRTC 关闭时写，否则出现 `[ST ERR] valid FW (compare) fail`、`report_tp_unvalid`、`zk esd_mipi_te_reset` 循环 → 屏幕闪。
- **禁止 unbind/rebind**：会导致 probe 重复注册平台设备 `sitronix_ts_spi.0`（`kobject tried to init an initialized object`），`/dev/input/event4` 消失。
- 固件异常恢复：停掉 `penui2` 后 `rmmod sitronix_ts && insmod /vendor/lib/modules/sitronix-ts.ko`，重建 `/dev/input/event4` 后重启 `enter.sh`；若仍异常让用户手动重启设备。

## 原厂进程与接管

- 典型进程：`guardian_run /usr/bin/runDictPen`、`miniapp`、`guardian_run /usr/bin/runCapFrame`、`run_input_event_monitor`。
- 接管时：`kill(miniapp, SIGSTOP)` + 暂停 `runCapFrame` guardian + 停扫描子进程；写 `/tmp/penui_active`。
- 退出时：恢复原厂 UI（`SIGCONT`）与扫描守护；删除标记。
- 黑屏诊断：`miniapp`/guardian 处于 `T` 态、`/tmp/penui_active` 残留、`bl_power=4`、`actual_brightness=0` → 退出/恢复第二系统并恢复背光。

## 音频

- card 0：`rockchip-aw883xx`（播放）；card 1：`rockchip,pdm-rk817codec-adc`（录音）。
- 录音：`arecord -D plughw:1,0 -f S16_LE -r 16000 -c 1 -d 3 -t wav <out.wav>`（`hw:1,0` 不支持单声道）。

## 首页与坐标（示例）

- 首页网格两列：逻辑中心 x≈45 / 127；`HOME_Y0=98`、`HOME_PITCH=74`、`HOME_HEIGHT=67`；行中心 y≈131/205/279/353/427/501/575。
- 配置 `/userdisk/alpine/etc/penui-home.txt`，格式 `显示名|scheme:`；新增自定义 scheme 必须加入白名单，比较用 `strncmp(url, "qq:", 3)` 不要带结尾 NUL 长度。
- 横屏（输入法/键盘）画布 `560x172`（132x46 逻辑）；横屏截图需旋转 270° 才正立。
