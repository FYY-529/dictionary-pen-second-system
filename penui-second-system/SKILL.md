---
name: penui-second-system
description: 词典笔「第二系统」(penui 单文件 C 帧缓冲 UI) 的改造、编译部署、真机验证全流程。当用户要改动或新增 penui 的功能（首页入口、书源搜索、AI 搜索、输入法、小游戏、亮度音量蓝牙、界面美化），或要推送源码、重启第二系统、截屏、注入点击做真机验证时使用。
---

# 词典笔第二系统（penui）改造与验证

一套在 Windows 本机通过 ADB 操作已破解词典笔的流程：本机改 `penui.c` → 推到设备 chroot 内 gcc 编译 → 部署到 `/usr/local/bin/penui` → 杀旧进程用 `enter.sh` 重启 → 截帧缓冲、注入点击、看日志验证。

## 项目坐标

| 用途 | 路径 |
|---|---|
| 源码（唯一主线，约 1 万行单文件） | `C:\Users\lenovo\adbpt\src\penui.c` |
| 部署副本（每次改完同步） | `C:\Users\lenovo\adbpt\deploy\penui.c` |
| 使用说明（每次改完追加一节） | `C:\Users\lenovo\adbpt\第二系统-使用说明.md` |
| ADB | `C:\Users\lenovo\adbpt\adb.exe` |
| 真机截图存档 | `C:\Users\lenovo\adbpt\fw\` |
| 设备 chroot | `/userdisk/alpine`（chroot 内 `/tmp` 即设备 `/userdisk/alpine/tmp`） |

## 第二支笔（YDPX7-2 CHN PLUS / RK3562）

第二支笔序列号 `ME80900009004913`，无 fbdev，走 DRM `card0`、触摸 `event4`、ALSA `card0`；第二系统在 `/userdisk/alpine` 的 `penui2`/`penplay`，并有 Ubuntu 24.04 chroot (`/userdisk/ubuntu`) 跑 Node 24 + `qq-native-client`。第二支笔的路径、编译、重启、截图、QQ 登录与踩坑全部见 `references/pen2.md`，不要套用下面第一支笔的 `/dev/fb0`、event2 或裸 `adb shell` 流程。

## 铁律

1. **先读现状再改**：单文件近万行，改前用 Grep 定位 `view` 枚举、`paint()`、`on_release()`、`go_url()` 和相关 render 函数；Edit 用带上下文的唯一锚点，不要整段重写。
2. **编译零 error 才部署**：看 `/tmp/cc.log` 里的 `error:`，有就修，不带着错部署。
3. **真机验证后才说完成**：截屏看界面、看 `/tmp/penui.log` 关键行；UI 类改动还要确认文字不截断、不重叠。
4. **设备内命令一律写脚本再执行**：PowerShell 里 `adb shell "chroot … \"…\""` 的引号极易炸——先把 sh 脚本 push 到 `/userdisk/alpine/tmp/xxx.sh`，再 `adb shell "chroot /userdisk/alpine /bin/sh /tmp/xxx.sh"`。`scripts\penui-build.ps1` 已按此实现。
5. **chroot 内用 chroot 内路径**：部署写 `/usr/local/bin/penui`，不能写 `/userdisk/alpine/usr/local/bin/penui`。
6. **重启用 `enter.sh` 隐藏窗口方式**：`rs.sh` 的 nohup 版实测不稳，不要用。
7. **每次改完三件套同步**：`src\penui.c` → `deploy\penui.c` → 使用说明追加一节（含验证结论）。
8. **风格延续用户要求**：界面要好看、耗电低、性能好；答复结论直接明确。

## 标准流程

1. **确认设备在线**：`& C:\Users\lenovo\adbpt\adb.exe devices`，应看到设备为 `device` 状态（此前记录的序列号 `7E81800008706732`）。
2. **读代码定位**：Grep `penui.c` 找现有入口（`go_url`、`paint`、`on_release`、`kb_open`、`kb_go`），对照 `references/penui-architecture.md`。
3. **改源码**：按 `references/feature-recipes.md` 对应配方改。
4. **编译**：`powershell -ExecutionPolicy Bypass -File scripts\penui-build.ps1`（push 源码 + 推编译脚本 + chroot gcc，出错打印 `/tmp/cc.log` 的 error 行并以非零码退出）。
5. **部署并重启**：`powershell -ExecutionPolicy Bypass -File scripts\penui-build.ps1 -Deploy`
   依次：push → 编译 → `cp /tmp/penui_test /usr/local/bin/penui` → `chmod 755` → `kill -9` 旧 `penui --watch` 与 `enter.sh` → 隐藏窗口启动 `adb shell sh /userdisk/enter.sh` → 等 9 秒 → `touch /userdisk/alpine/tmp/penui_open` → 等 3 秒 → tail 日志。
6. **真机验证**（`scripts\penui-ctl.ps1` 与 `scripts\penui-shot.ps1`）：
   - 打开第二系统：`scripts\penui-ctl.ps1 -Open`（等约 2 秒）
   - 截竖屏原图：`scripts\penui-shot.ps1 -Out fw\xxx.png`；横屏场景（输入法/斗地主/麻将）加 `-Rotate`
   - 注入点击：`scripts\penui-ctl.ps1 -Tap "80 55"`（逻辑坐标，横屏画布 560×172）
   - 直接触发搜索：`scripts\penui-ctl.ps1 -Search "4 合肥"`（1=B站 2=笔趣阁 3=晋江 4=百度 5=起点）
   - 看日志：`scripts\penui-ctl.ps1 -Log 30`
   - **截到的图必须用 Read 打开看内容**确认，而不是只看文件存在。
7. **收尾**：`Copy-Item src\penui.c deploy\penui.c -Force`；在使用说明末尾追加「第 N 节」记录改动与验证结论；交付时说清改了哪些文件、验证了什么。

## 命令速查

| 目的 | 命令 |
|---|---|
| 仅编译 | `scripts\penui-build.ps1` |
| 编译+部署+重启 | `scripts\penui-build.ps1 -Deploy` |
| 竖屏截图 | `scripts\penui-shot.ps1 -Out fw\a.png` |
| 横屏截图（旋转 270°） | `scripts\penui-shot.ps1 -Out fw\a.png -Rotate` |
| 远程打开/关闭第二系统 | `scripts\penui-ctl.ps1 -Open` / `-Close` |
| 点击逻辑坐标 (x,y) | `scripts\penui-ctl.ps1 -Tap "80 55"` |
| 滑动 | `scripts\penui-ctl.ps1 -Swipe "80 140 80 60"` |
| 搜索/书源测试 | `scripts\penui-ctl.ps1 -Search "1 斗破"`（1 B站 2 笔趣阁 3 晋江 4 百度 5 起点） |
| 看日志末尾 | `scripts\penui-ctl.ps1 -Log 40` |
| 设备内执行 sh | `scripts\penui-ctl.ps1 -ShFile .\x.sh` 或 `-Sh 'ls /tmp'` |
| 真实按住注入（事件设备） | 设备内 `tinject2 rawx rawy hold_ms`（见 `references/device-env.md`） |

所有脚本支持 `-Adb <路径>` 覆盖 adb 位置、`-Serial <序列号>` 指定多设备时的一台（不传时自动选唯一在线设备，多台则优先 `7E81800008706732`）。`-Tap/-Swipe/-Search` 的值要整体加引号（`powershell -File` 不会把逗号拆成数组）。

## 按任务查参考

- 设备路径、编译/重启/截图原理、触摸校准、坐标换算、注入钩子、远程触发文件 → `references/device-env.md`
- 源码骨架：画布/帧缓冲、视图枚举、paint/render/on_release 分发、列表几何、工具函数 → `references/penui-architecture.md`
- 新增首页入口、新增书源、新增小游戏、改输入法/AI、改亮度音量蓝牙、美化与省电 → `references/feature-recipes.md`
- 各站点实测可抓配方（笔趣阁/晋江/百度/B站/番茄/AI）与已证实死路 → `references/web-sources.md`

## 高频坑（必看）

- **`run_capture()` 曾把 <4KB 的输出一次都不读**：旧条件 `while (got + sizeof(buf) < outsz)` 会吞掉小输出，现改为按剩余空间读；改捕获类代码时保留修复。
- **判编译错**：`grep -n "error:" /tmp/cc.log` 结果为空才算通过，同时看 gcc 退出码（`penui-build.ps1` 两者都查）。
- **晋江搜索要 GBK 编码关键词**：用设备内 python3 生成到 `/tmp/jjenc.txt`；设备 `iconv` 不支持 `-t gbk`。
- **百度结果页约 1MB**：必须落盘 `/tmp/bds.html` 再扫描；结果链接 `baidu.com/link?` 要 curl 解 302 真实地址后再交给 lynx。
- **笔趣阁目录分页**：首页 `index.html` 与 `index_2..8.html` 并行抓后按章节号升序（`bqg_fetch_toc` + `bqg_sort`），否则第 1 章排不到第 1 位。
- **点击不中先查校准**：`/etc/penui-cal.txt`，重校准 `touch /userdisk/alpine/tmp/penui_cal`。
- **`tinject2` 真实按住注入**写 `/dev/input/event2` 的 `ABS_MT_SLOT/TRACKING_ID/POSITION_X/POSITION_Y/PRESSURE` + `BTN_TOUCH`，`tinject.c` 只是点按版。
- **改 `scripts\*.ps1` 后要存成 UTF-8 带 BOM**：本机 `powershell -File`（5.1）按 ANSI 读无 BOM 文件，中文会炸成语法错误。
- **多台 adb 设备在线**时不能用裸 `adb shell`（会报 `more than one device/emulator`），一律用上述脚本或自己加 `-s <序列号>`。