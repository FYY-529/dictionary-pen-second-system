# 设备环境与操作原理

## 1. 两端路径对照

| 作用 | 本机（Windows） | 设备（adb shell） | chroot 内（`/userdisk/alpine`） |
|---|---|---|---|
| 源码 | `C:\Users\lenovo\adbpt\src\penui.c` | `/userdisk/alpine/tmp/penui.c` | `/tmp/penui.c` |
| 编译脚本 | 由 `penui-build.ps1` 生成并 push | `/userdisk/alpine/tmp/penui_cc.sh` | `/tmp/penui_cc.sh` |
| 编译日志 | — | `/userdisk/alpine/tmp/cc.log` | `/tmp/cc.log` |
| 编译产物 | — | `/userdisk/alpine/tmp/penui_test` | `/tmp/penui_test` |
| 部署可执行文件 | — | `/userdisk/alpine/usr/local/bin/penui` | `/usr/local/bin/penui` |
| 运行日志 | — | `/userdisk/alpine/tmp/penui.log` | `/tmp/penui.log` |
| 首页书签配置 | — | `/userdisk/alpine/etc/penui-home.txt` | `/etc/penui-home.txt` |
| AI 配置 | `C:\Users\lenovo\adbpt\penui-ai.conf.example`（示例） | `/userdisk/alpine/etc/penui-ai.conf` | `/etc/penui-ai.conf` |
| 触摸校准 | — | `/userdisk/alpine/etc/penui-cal.txt` | `/etc/penui-cal.txt` |
| 亮度配置 | — | `/userdisk/alpine/etc/penui-brightness` | `/etc/penui-brightness` |
| 字库 | — | — | `/usr/share/fonts/Harmony.ttf` |
| 帧缓冲 | — | `/dev/fb0`，页偏移 `/sys/class/graphics/fb0/pan` | — |
| 触摸事件 | — | `/dev/input/event2` | — |

**注意**：设备有多个 adb 设备在线时（如同时插了别的安卓设备），必须 `adb -s 7E81800008706732`。三个脚本会优先选序列号 `7E81800008706732`，找不到而只有一台则用那一台，多台且都不是则报错要求 `-Serial`。

## 2. 架构与进入方式

- 设备是已 root 的 Android 词典笔，原厂系统之外在 `/userdisk/alpine` 跑着一个 Alpine Linux chroot，含 `gcc`、`curl`、`lynx`、`python3`、`freetype`。
- `penui` 是单文件 C 程序：直接 mmap `/dev/fb0` 画 172×560 的 32bpp 竖屏（横屏页旋转写入），读 `/dev/input/event2` 的 MT 触摸事件。
- 两种运行模式：`penui --watch` 常驻守护（监听隐藏手势：左上角 3 秒内连点 3 次 → 接管屏幕）和 `penui --ui [url]`。
- `/userdisk/enter.sh` 负责拉起 chroot 环境里的 `penui --watch`。重启第二系统 = 杀掉旧的 `penui --watch` 与 `enter.sh`，重新后台跑 `enter.sh`。
- 用户手动进入：手指连点屏幕左上角 3 次。远程进入：`touch /userdisk/alpine/tmp/penui_open`（或 `penui-ctl.ps1 -Open`）。
- 进入前会先显示确认页（「确定 / 取消」+ 温馨提示，60 秒超时自动取消）；测试确认页可用 `/tmp/penui_tap` 或 `tinject2` 真实触摸，取消会完整恢复原厂画面并继续 `watch_loop()`。

## 3. 编译与部署

编译命令（chroot 内）：

```sh
gcc -O2 -Wall -Wno-unused-function -o /tmp/penui_test /tmp/penui.c -I/usr/include/freetype2 -lfreetype
```

- 用 `scripts\penui-build.ps1`：**先在本地生成 LF 换行的 `penui_cc.sh`，`adb push` 到 `/userdisk/alpine/tmp/penui_cc.sh`，再 `adb shell "chroot /userdisk/alpine /bin/sh /tmp/penui_cc.sh"`**。脚本把 gcc 输出重定向到 `/tmp/cc.log` 并追加 `gcc_exit=$?`；脚本检查 `error:`/`undefined reference`/`fatal error` 行和 `gcc_exit=0`，否则退出码 2。
- `-Deploy`：再 push 一个 `penui_deploy.sh`（`cp /tmp/penui_test /usr/local/bin/penui; chmod 755 ...`）到 chroot 里执行，不写 `/userdisk/alpine/usr/local/bin/penui`（chroot 视角没有这个前缀，设备侧曾报 No such file）。
- 重启序列（与 `rel.ps1` 一致，实测稳定）：
  1. `ps | grep -E 'penui --watch|enter.sh' | grep -v grep`，逐行取 PID `kill -9`；
  2. `Start-Sleep 2`；
  3. `Start-Process adb.exe -ArgumentList 'shell','sh /userdisk/enter.sh' -WindowStyle Hidden`（**必须隐藏窗口后台跑，否则阻塞**）；
  4. 等 9 秒（`-OpenWait`）；
  5. `touch /userdisk/alpine/tmp/penui_open`；
  6. 等 3 秒（`-PostWait`），`tail -n 8 /userdisk/alpine/tmp/penui.log` 确认新进程起来。
- `C:\Users\lenovo\adbpt\rs.sh` 是设备内 `cp + kill + nohup` 版本，实测重启不稳，废弃。

## 4. 远程控制文件（chroot `/tmp`，脚本里写设备路径 `/userdisk/alpine/tmp/...`）

| 文件 | 内容 | 效果 |
|---|---|---|
| `penui_open` | 空（touch） | 打开第二系统界面 |
| `penui_close` | 空 | 切回原厂系统 |
| `penui_kb` | 空 | 打开输入键盘 |
| `penui_cal` | 空 | 进入触摸校准界面（依次点 4 个校点） |
| `penui_tap` | `x y`（逻辑坐标） | 直接走 `on_release(x, y, 0, 0)` 注入一次点击 |
| `penui_swipe` | `x1 y1 x2 y2` | 注入滑动 |
| `penui_search` | `<1|2|3|4|5> 关键词` | 跳过键盘直接跑搜索（1 B站 / 2 笔趣阁 / 3 晋江 / 4 百度 / 5 起点）并进 `V_VIDEO` |

`scripts\penui-ctl.ps1` 封装了以上全部：`-Open -Close -Kb -Cal -Tap "x y" -Swipe "x1 y1 x2 y2" -Search "4 合肥" -Log N -Status`（多值参数整体加引号，用空格分隔）。

## 5. 触摸坐标与校准

- 逻辑坐标系：普通视图 172×560 竖屏；横屏视图（输入法 `V_INPUT`、斗地主 `V_DDZ`、麻将 `V_MJ`）是 560×172。
- 触摸原始坐标（MT_X、MT_Y）→ 屏幕坐标的线性模型（保存在 `/etc/penui-cal.txt`）：

  ```
  screen_x = -0.0128·MT_X + 0.9263·MT_Y + 5.64
  screen_y = -0.9819·MT_X - 0.0363·MT_Y + 555.47
  ```

- 实测换算点：逻辑 `(80,55)` 对应 raw `(507,87)`。
- 校准流程：`touch /userdisk/alpine/tmp/penui_cal` 进入 `V_CAL`，按屏幕提示点 4 个点，`cal_finish()` 最小二乘拟合写回 `penui-cal.txt`。
- 点击不中/漂移：先查 `penui-cal.txt` 是否存在，再重校准；`tinject2` 注入用 raw 坐标，`penui_tap` 用逻辑坐标。

## 6. 真实触摸注入（设备内 C 工具）

- `tinject2.c`（在 `C:\Users\lenovo\adbpt\`）：往 `/dev/input/event2` 写 `ABS_MT_SLOT / ABS_MT_TRACKING_ID / ABS_MT_POSITION_X / ABS_MT_POSITION_Y / ABS_MT_PRESSURE` 加 `BTN_TOUCH`，能**真实按住**指定毫秒，用于验证长按、拖动、滚动惯性。用法：`tinject2 rawx rawy hold_ms`。
- `tinject.c`：仅点按版本。
- 编译（设备 chroot 内）：`gcc -O2 -o /tmp/tinject2 /tmp/tinject2.c`。

## 7. 截图原理

- `/dev/fb0` 双缓冲：`/sys/class/graphics/fb0/pan` 格式如 `0,1`，第二个数是当前显示页 y 偏移（页号）。
- `cat /dev/fb0 > /userdisk/alpine/tmp/x.raw` 拉到本机，取偏移 `yoff * 172 * 4` 起 `172*560*4` 字节，拷入 `Format32bppArgb` 位图存 PNG。
- 横屏页（输入法/斗地主/麻将）在帧缓冲里是竖着存的，需 `Rotate270FlipNone` 得到 560×172 的正常方向（`penui-shot.ps1 -Rotate`）。
- 截完图一定用 Read 查看图片内容，确认渲染结果。

## 8. 日志与排错命令

- 日志：`/userdisk/alpine/tmp/penui.log`（程序内宏 `LOGFILE "/tmp/penui.log"`；`logline()` 追加）。
  - `tap view=%d x=%d y=%d dx=%d dy=%d`：每次 `on_release` 都会打，验证点击是否到达及坐标是否正确。
  - `paint %.0fms view=%d nlines=%d sy=%d`：单帧绘制超过 45ms 才打，用来发现卡顿。
  - 书源日志：`bqg search: ...`、`bqg search n=`、`bqg toc total=`、`bqg chapters n= pn= total=`、`bqg open ... -> n qsbs=...`、`bd real url: ...` 等。
  - 崩溃：`crash_handler` 会写信号与地址到日志。
- 常用排查：
  - 进程在不在：`ps | grep -E 'penui|enter.sh' | grep -v grep`
  - 日志：`scripts\penui-ctl.ps1 -Log 30`
  - 设备内执行脚本：`scripts\penui-ctl.ps1 -ShFile .\probe.sh`（自动转 LF、push 到 `/userdisk/alpine/tmp/penui_task.sh`、chroot 执行并回显）
  - 设备上有 `python3`（用于 GBK 编码等），`iconv` 不支持 `-t gbk`。