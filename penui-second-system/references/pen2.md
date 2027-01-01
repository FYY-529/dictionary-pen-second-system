# 第二支词典笔（YDPX7-2 CHN PLUS / RK3562）

> 与第一支笔（`7E81800008706732`、fbdev `/dev/fb0`、event2）不是一套硬件接口。所有命令必须带 `-s ME80900009004913`，不要误操作另一台小米手机 `b8c504cb`。

## 设备与路径

- 型号 `YDPX7-2 CHN PLUS`，OS 4.9.7，RK3562，4 核 A53 / RAM 992MB + 1024MB swap，`/userdisk` 约 44G。
- ADB：`C:\Users\lenovo\adbpt\adb.exe`；本地源码/脚本在 `C:\Users\lenovo\adbpt\pen2\`。
- 第二系统 Alpine chroot：设备 `/userdisk/alpine` = chroot `/`；chroot `/tmp` = 设备 `/userdisk/alpine/tmp`。
- 显示：无 fbdev，`/dev/dri/card0` connector 124（DSI-1），CRTC 68，mode `280x936@60`，pitch 1152（288 像素，末 8 像素填充），逻辑画布 `172x560` BGRA。
- 触摸：`/dev/input/event4`（`sitronix_ts_spi`），原始 X 0..279 / Y 0..935，逻辑映射 `171/279`、`559/935`；`tinject2 rawx rawy hold_ms` 注入，读取 `/tmp/penui_touch.pos` 兜底。
- 音频：ALSA card 0 `rockchip-aw883xx`，控制 `Master`、`aw_dev_0_rx_volume`、`Speaker`、`aw_dev_0_switch`；card 1 是 mic。
- 部署二进制：`/userdisk/alpine/usr/local/bin/{penui2,penplay}`，脚本 `{bili_search.sh,fq_chap.sh,penplay.sh}`。
- 宿主入口：`/userdisk/enter.sh`（本地 `enter2.sh`）、`/userdisk/bt_helper.sh`；pid 文件 `/userdisk/enter.pid`、`/userdisk/bt_helper.pid`。
- 编译：`cc2.sh`（penui2）、`ccplay2.sh`（penplay）在 `/userdisk/alpine/tmp/`；设备内编译约 2 分钟。
- 触发文件：`penui_open` 打开、`penui_close` 退出、`penui_tap` 写 `x y` 逻辑点击、`penui_swipe` 写 `x1 y1 x2 y2`、`penui_shot` 截图到 `penui_shot.raw`（用 `shot2.ps1` 转 PNG）。
- `enter.sh` 会挂载 Alpine 的 proc/sys/dev，并把宿主 `/proc`、`/sys`、`/dev` 直接 bind 到 `/userdisk/ubuntu/{proc,sys,dev}` 和 `$R/ubuntu/{proc,sys,dev}`，再把 `/userdisk/ubuntu` bind 到 `$R/ubuntu`，并同步 resolv.conf。**不能**从 `/userdisk/ubuntu/proc` 再 bind 到 `$R/ubuntu/proc`：重启后 `/userdisk/ubuntu/proc` 只是 ext4 上的空目录，嵌套 chroot 里会没有 proc，导致 QQ SDK 报 `spawn /opt/node24/bin/node ENOENT`。判断挂载状态用 `grep ' /path ' /proc/mounts`，BusyBox `mountpoint` 对 bind 目录会误报 not a mountpoint。
- 重启守护用本地 `restart_pen2.sh`：按 `/userdisk/enter.pid` 杀旧 enter，不可用 `pkill -f 'enter.sh'`（会匹配到 adb shell 自己的命令行而自杀）。
- 开机自启：原厂 `/etc/init.d/S99_run_test_scripts` 会检测并后台运行 `/userdisk/skip_re/skip_login.sh`；该文件（本地 `skip_login.sh`）只做 `setsid sh /userdisk/enter.sh &`，不改系统分区。设备重启后若进不了第二系统，先查 `enter.sh`/`penui2 --watch` 是否在跑；手动模拟可先杀旧守护再执行 `/etc/init.d/S99_run_test_scripts start`。注意 `enter.sh` 不会由 init 自动拉起，除非上述钩子存在且可执行。

## 首页与坐标

- 首页网格：两列，列中心 x≈45 / 127；`HOME_Y0=98`、`HOME_PITCH=74`、`HOME_HEIGHT=67`；行中心 y≈131/205/279/353/427/501/575。内容超出一屏可上下滑。
- `load_home()` 只接受 `http`、`x:`、`p:`、`b:`、`s:`，新增自定义 scheme 必须把 scheme 加进白名单（长度与 `strncmp` 一致），否则该条会被静默丢弃。

## 输入法升级（2026-12-23）

- 方案决策：保留 `penui2` 原生输入法并升级，不换第三方输入法。原因：原生实现与 Freetype/DRM 触控、语音输入深度集成，百度云拼音异步（0.9s 连接 / 1.8s 超时）+ 本地词库兜底，零额外进程；fcitx5/ibus/Sogou 依赖 X11/Wayland 输入法框架，本机只有裸 DRM + 自绘 UI，1GB 内存也吃紧，移植成本和风险都远高于补齐现有限制。
- 已同步第一支笔输入法改造：`IME_MAXC 80`、`IME_NET_MAX 8`、`IME_CAND_BYTES 256`；新增 `ime_page` 候选翻页（每页 6 个）、页码按钮 `n/total>` 位于逻辑 `(509..556, 30..50)`，点击循环翻页；`kb_pick` 按页码偏移；`ime_merge_all` 夹紧页码；`ime_clear_comp`/`ime_comp_changed` 重置 `ime_page`；`kb_reset` 重置 `kb_page`。
- 完整本地字库：`IME_SYLS` 替换为 `C:\Users\lenovo\adbpt\ime_syls_generated.inc`（406 音节、每音节最多 80 字，约 35KB，3500 常用字 + 生僻字；旧表每音节仅约 4 字）。生成脚本 `C:\Users\lenovo\adbpt\gen_ime_full.py --patch` 只改第一支笔源码，第二支笔如需重生成要手动同步 `.inc`。
- 数字/符号页：字母页底行改为 `中/英 + z..m + 123 + 空格`；点击 `123` 切换 `kb_page=1`：顶行 `1 2 3 4 5 6 7 8 9 0`，第二行 `. / : - _ @ ? ! = +`，底行 `abc`、`空格`(span 2)、`(`、`)`、`#`、`&`、`%`、`,`、`删除`；`abc` 返回字母页。`KbKey.kind == 4` 负责切页（`kb_do_key` case 4），按键值用 kind 0 走 `kb_input_direct`；中文拼音组合中按数字/符号会先提交当前候选（`.` 等 URL 符号会先落下原始拼音串）。
- 模式提示：第二支笔 0~6 模式分别定制了占位与状态条（1 番茄、2 B站、3 AI、4 笔趣阁、5 晋江、6 百度、0 网址）。
- 按键映射实测（1 轮真机验证，逻辑横屏 560x172 → 物理 172x560 的映射为 `port_x = 171 - ly, port_y = lx`，`raw_x = port_x * 279 / 171`，`raw_y = port_y * 935 / 559`）：用 `chroot /userdisk/alpine /tmp/tinject2 rawx rawy ms` 依次点击 `123`（逻辑 471,150）、数字 `5`（251,70）、`(`（197,150）、删除（526,150）、`abc`（31,150）、拼音 s/h/i（s 87,109 / h 307,109 / i 416,69）、翻页按钮（532,39）、第二页首候选（44,39）：输入栏正确显示 `5(`，清空后输入 `shi` 得到 61 个候选（`1/11>`，云拼音参与），翻页到 `2/11>` 后点首候选得到「时间」。`tinject2` 是 musl 二进制，必须在 `chroot /userdisk/alpine` 内执行；没有 `/etc/penui-cal.txt` 时走默认线性映射。横屏键盘截图在 `C:\Users\lenovo\adbpt\pen2\ime2_*_rot.png`。

## 入口手势与进入确认页（2026-12-23）

- 入口手势从左上角改为**右下角连点三下**：`watch_loop()` 判断条件为 `x >= SCR_W - 60 && y >= SCR_H - 60`（竖屏逻辑 172x560 即 `x>=112, y>=500`），3 秒内累计 3 次抬起即触发；左上角旧位置不再有任何响应。日志仅在右下 100x100 区域打印 `corner-tap ... n=1/2/3`。`/tmp/penui_open` 仍作为自测触发钩子，走完整确认流程（`need_confirm=1`）。
- 进入确认页：`do_takeover(secs, start_url, need_confirm)` 中 `--watch` 传 1，`--takeover` 自测传 0。触发手势后先暂停 miniapp/扫描头并接管屏幕，再 fork 确认子进程 `entry_confirm_run()` 显示极简确认页：顶部绿色细条、居中标题「进入第二系统」、副标题「是否进入？」、白色卡片内的「取消 / 确定」两个按钮；**没有任何提醒/劝学文案**。截图 `C:\Users\lenovo\adbpt\pen2\entry_confirm2.png`。
- 确认页坐标（竖屏逻辑）：卡片 `12,256,148,104`；取消按钮 `22,280,58,50`，确定按钮 `92,280,58,50`；命中区域 `entry_confirm_hit()` 为取消 `x 16..84, y 276..336`，确定 `x 88..158, y 276..336`，点空白无反应。60 秒无操作自动取消；`/tmp/penui_close` 可取消，`/tmp/penui_tap` 可写逻辑坐标测试点击，`/tmp/penui_shot` 可截确认页。
- 取消路径：`screen_release()` → `fb_close()` → `SIGCONT miniapp` → 等 400ms → `scanner_resume()` → 日志 `takeover: entry cancelled` / `native ui restored (cancelled)`；确认前不会创建 `/tmp/penui_active`，不会误改原系统。确定路径才创建 `/tmp/penui_active` 并启动正常 UI 循环（含电源键独占、电量显示、退出确认等）。
- 真机验证（1 轮，`chroot /userdisk/alpine /tmp/tinject2 rawx rawy ms`）：① 连点左上角（raw 49,50 ×3）无接管；② 连点右下角（raw 237,887 ×3，逻辑 x145,y530）日志 `corner-tap ... n=3` → `gesture detected` → `need_confirm=1`，截图确认页正常；③ 点取消（raw 83,510，逻辑 x50,y304）日志 `res=-1` → `entry cancelled` → `native ui restored (cancelled)`，miniapp 回到 `S`、无 active；④ 再右下三击后点确定（raw 197,510，逻辑 x120,y304）日志 `res=1` → `entry confirmed` → 正常进入首页且 `power: opened ... rk805 pwrkey grab=1`；⑤ 用 `/tmp/penui_close` 退出并恢复原厂界面，验证后设备停在原厂系统。
- 注意：确认页子进程不抓电源键；进入后才 `power_open()` 独占。若点取消/超时后原厂界面恢复，触摸事件队列已由确认子进程 drain；不要去掉 `touch_drain()`，否则三击的余波可能落到原系统。

## 小游戏存档与数独 12 关（2026-12-23/24）

- **数独扩充为 12 关**：`SD_PUZZLES[]` 从 3 题增至 12 题，每档难度 3 关（入门/进阶/挑战/大师，`SD_NAMES[12]` 与题库一一对应），全部经唯一解校验；标题显示「第 n/12 关 · 难度」。顶栏右侧按钮由「换题」改为「选关」：打开 4×3 选关面板（关卡格子坐标 `x=14+(i%3)*50, y=86+(i/3)*70, 44x62`，关闭按钮 `(36..136,376..410)`），可直接跳到任意关。新游戏从 `/etc/penui-sudoku-next.dat` 记录的下一关开始，`sd_load()` 每次加载都会把下一关写回该文件。游戏内「换一题/下一题」仍循环。
- **8 款小游戏每款 3 个存档槽**：新增视图 `V_GSAVE=22`，点击小游戏中心任意卡片先进入存档选择页（`render_gsave/gsave_tap/gsave_open`），页内有「新游戏」按钮 + 3 个存档卡片。空槽显示「空档」，点击空槽直接用该槽开新游戏；点已占用槽读取并恢复；「新游戏」优先用第一个空槽，满档时覆盖 `saved_at` 最旧的槽（毫秒时间戳 `gs_now_ms` 用 `CLOCK_REALTIME`）。页面底部有存档说明文案。截图 `gsave_final.png`、`gsave_select.png`。
- **存档文件**：`/etc/penui-sv-<gid>-<slot>.dat`（slot 0..2）。`gid` 顺序：0 贪吃蛇、1 2048、2 斗地主、3 麻将、4 扫雷、5 五子棋、6 数独、7 跳一跳。文件为 88 字节 `GameSaveHead`（magic `0x50454E53`、`GS_VER=2`、gid、slot、`saved_at` 毫秒、`summary[64]`）+ 各游戏快照结构体（同编译器/同架构原始结构写入）。`gs_read_head` 校验 magic/ver/gid/slot/saved_at 和摘要；`gs_load` 再读 payload；各 `*_load_slot` 校验字段范围，损坏/版本不符时按空槽处理，选择读取失败则回退开新游戏。
- **自动保存时机**：每个游戏动作（`on_release` 分发调用 `game_save_active`）、顶栏返回前（保存后清 `active_game=-1, active_slot=-1`）、`ui_loop` 每 0.8 秒周期保存（覆盖贪吃蛇移动/跳一跳落地/斗地主麻将 AI 落子）、`/tmp/penui_close`/超时/双击电源键退出前。各游戏的「重开/换题/选关」等顶栏操作也会写回当前槽。跳一跳腾空中的 `jp_state=1/2` 不入档，入档时归一为 0，读档回到起跳前平台；斗地主/麻将读档后重新设置 `dd_ai_due/mj_ai_due = now_s()+0.65`。存档摘要时间按北京时间显示（`gmtime((saved_at/1000)+8*3600)`，因为 chroot 内 `localtime` 输出 UTC）。
- **注意/坑**：`GS_VER` 改动会使旧存档失效；快照结构若改字段必须同步升版本。`time(NULL)` 只有秒级精度，满档覆盖按毫秒 `saved_at` 选最旧，不要改回秒。`gsave_start_new_in` 先设 `active_game/active_slot` 再调用各游戏 reset/start 并保存；`mj_start` 内会摸牌给玩家，`sd_load` 会推进下一关游标。读取旧存档不要走 `sd_load`（否则会更改 `penui-sudoku-next.dat`），直接恢复 `sd_val/sd_sol/sd_giv`。选择页摘要用 `第X/12关·难度·已填N/81` 紧凑格式，完整宽度 `SCR_W-44` 显示，避免被截断。
- **验证结论**：8 款新游戏均生成对应存档文件；8 款逐一读档日志 `save: <game> restored ...` 正常且进程存活；2048 连续新游戏依次写入 slot0→1→2，第 4 次全覆盖 slot0（日志 `save: new gid=1 slot=0`），满档截图 `gsave_2048_full.png`；数独新游戏→选关第 12 关（大师）→填一格→返回→存档摘要显示「第1/12关·入门·已填31/81」并可读取恢复已填进度；最终截图 `gsave_final.png`。测试存档已清空，设备留在原厂系统。

## 电量显示与双击电源键退出（2026-12-23）

- 电量：读取 `/sys/class/power_supply/battery/capacity` 与 `status`（`Charging`/`Full` 视为充电中）。`battery_refresh()` 缓存容量/充电态，`ui_loop` 每 20 秒刷新一次，首页电量变化会重绘；`draw_battery_indicator()` 画 16x10 电池壳 + 12x6 按比例填充 + 正极 + 10px 百分比，充电时填充/数字用绿色。
- 显示位置：首页右上角（电量约 `55%`；为腾出空间首页标题改为 16px 的「第二系统」，返回键左移到 x=6..28）；`draw_topbar()` 在没有右侧操作按钮的页面也显示电量并自动缩短标题避让；亮度/音量/蓝牙/扫雷/五子棋/数独/跳一跳/链接/正文等已有操作按钮的页面保留按钮、不显示电量。截图 `C:\Users\lenovo\adbpt\pen2\home_batt2.png`。
- 电源键硬件：`/proc/bus/input/devices` 中 `rk805 pwrkey` 对应 `/dev/input/event0`，`EV_KEY` + `KEY_POWER`(116)。`power_open()` 在 UI 循环启动时打开设备、`ioctl(fd, EVIOCGRAB, 1)` 独占抓取（避免双击同时被原厂 Android 当成息屏/截图/相机键），并 `power_drain()` 清掉进入前的残留事件；只在 UI 子进程/`--ui` 里抓，`--watch` 绝不能抓，否则退出回原系统后电源键会失效。
- 双击退出：`power_poll()` 非阻塞读取 `event0`，同一个按键按下事件值 `value==1` 在 0.65 秒内出现两次即触发。`ui_loop` 开头处理退出：清输入法组合/语音、若有 `play_pid` 调 `cancel_playback()`、`power_close()` 释放 grab 并 return；UI 子进程退出后 `do_takeover` 释放 DRM、`screen_release()` 恢复原亮度、`SIGCONT` 恢复 `miniapp`、`scanner_resume()` 恢复看护器，`watch` 回到等待下一次手势，屏幕显示原厂系统，不会自动重进第二系统。播放中等待 `penplay` 的阻塞 `waitpid` 已改成 `WNOHANG` + `power_poll()` 的 30ms 轮询，看视频时双击也能立即退出。
- 验证方法：正式日志应为 `power: opened /dev/input/event0 name='rk805 pwrkey' grab=1`。安全实测用 `C:\Users\lenovo\adbpt\pen2\pwr_virt.c` 在 Alpine 内编译成 `/tmp/pwr_virt`（`/dev/uinput` 创建名为 `penui test pwrkey` 的虚拟设备，输出 `/tmp/pwrvirt_dev`，通过 `/tmp/pwrvirt_fifo` 的 `press` 命令发键；测试钩子 `/tmp/penui_pwrdev` 写该节点时 `power_open()` 会优先打开它，正式使用无此文件）。实测间隔 150ms 连发两次后日志 `power: double-press detected` → `power: exit second system` → `takeover: native ui restored` → `watch: session ended`；`miniapp` 状态从 `T` 变回 `S`，`/tmp/penui_active` 消失，3 秒后未自动重进。验证后必须删除 `/tmp/penui_pwrdev`、`pwrvirt_*`、`pwr_virt*`。
- 注意：通过 `/tmp/penui_close` 退出不会打 `power: closed`（未打日志），但 `power_close()` 已释放 grab；从退出确认弹窗点「退出」走 `exit(0)`，进程结束内核自动释放 grab。

## QQ 已移除（2026-12-23）

- 已从第二支笔第二系统中彻底去除 QQ：首页 `QQ 登录|qq:login`、`penui2.c` 中的 `V_QQ`/`V_QQ_CHAT`、`qq:` 路由、`render_qq`/`qq_render_chat`、`kb_mode == 7` 以及 QQ 轮询/worker 启停代码全部删除；源码与部署二进制中 `qq` 关键词计数均为 0。
- 已删除设备上的 `/userdisk/ubuntu/opt/qqtest`（约 378MB，含 Node SDK 及登录数据）、`/userdisk/ubuntu/root/.config/QQ`、`/userdisk/ubuntu/tmp/qq_*.log`、`/userdisk/ubuntu/tmp/npm_qq.log`、`/userdisk/alpine/tmp/qq_login.log` 以及 `/userdisk/qq_*.sh` 诊断脚本。保留通用 Node 运行时 `/opt/node24`。
- 首页现为 12 个入口（6 行 2 列）：B站热门 / B站搜索、番茄小说榜 / 番茄搜书名、笔趣阁搜书 / 晋江搜书、百度搜索 / AI 搜索、小游戏 / 蓝牙配对、音量调节 / 亮度调节；不再有 QQ 入口。
- `enter.sh` 的 Ubuntu bind 挂载逻辑保持不变；BusyBox `mountpoint` 对 bind 目录会误报，判断挂载用 `grep ' /userdisk/alpine/ubuntu ' /proc/mounts` 或比对 inode。

## 黑屏/触摸失效（已修）

- 原厂休眠会写 `bl_power=4`、亮度 0，并暂停 sitronix 触摸：`/sys/devices/platform/ff220000.spi/spi_master/spi0/spi0.0/sitronix_ts_spi.0/ts_suspend` 变成 `true`。第二系统冻结 miniapp 后原厂无法恢复，表现为黑屏或亮屏但触摸完全没反应（`tinject2` 仍能点，因为注入绕过硬件）。
- `penui2` 的 `screen_keep_awake()` 每 0.4 秒检查并写回 `bl_power=0`、亮度，同时检查 `ts_suspend`，为 `true`/`1` 时写 `0` 触发 `sitronix_ts_resume`；`--watch` 启动也执行一次。
- 关键：恢复 `ts_suspend=0` 必须在 DRM 已输出画面、启动后至少等 1.2 秒再调用，且不要放在 `--watch` 启动恢复里；CRTC 关闭期间写 0 会导致 `[ST ERR] valid FW (compare) fail`、`report_tp_unvalid`、`zk esd_mipi_te_reset` 循环，表现成屏幕黑亮交替闪。`penui2` 现在只在 UI 循环启动 1.2 秒后检查并恢复，`--watch` 启动只处理背光。
- **不要**用 unbind/rebind `sitronix_ts_spi`：驱动的 probe 会重复注册平台设备（`kobject tried to init an initialized object`），导致 `/dev/input/event4` 消失，只能重启恢复。如果已经进入固件校验失败/ESD 循环，可先停掉 penui2，再 `rmmod sitronix_ts && insmod /vendor/lib/modules/sitronix-ts.ko` 重载驱动（实测能恢复 event4，之后再 `setsid sh /userdisk/enter.sh` 重启守护）。

## 已知小问题

- 番茄正文页顶部偶尔出现字面 `\r\r` 行。
- `make_penplay2.py` 没有同步后期对 `penplay2.c` 的 card0 音量补丁，复用生成器前需先同步。
- 设备亮度原始值未记录，`UI_BRIGHTNESS=72` 为当前值。
- 蓝牙页与 `bt_helper.sh` 尚未完整真机验证。

## 小说全章节、独立存档、热门离线书库与 B 站搜索修复（2026-12-24）

- **全章节目录**：笔趣阁 `bqg_toc_max_page()` 扫描目录页分页链接并把上限放到 60 页（每页约 100 章，覆盖 4096 章上限）；`bqg_fetch_toc()` 先抓 `index.html`，再按每批 4 页并行抓 `index_2..N.html`，最多重试 3 轮，凑齐后按章节号排序。实测《凡人修仙传》(bookid 32308) `maxp=24 n=2451`，目录页 `1/246页`，跳章 `500` 可跳到第 500 条目录。**注意**：笔趣阁自身存在重复/缺号章节（如 32308 重复第485章、缺486章），所以按列表第 500 条对应站内标题“第四百九十八章”，不是跳章 bug。晋江 `jj_load_chapters()` 抓 `m.jjwxc.net/book2/<bid>?more=0&whole=1` 一页列全（《天官赐福》实测 252 条，顺序即第 1→252 章），同时识别免费 `/book2/<bid>/<n>` 与 VIP `/vip/<bid>/<n>?ctime=...`（VIP 章 id 存为 `v<n>`）；VIP 正文仍受站方付费墙限制。番茄同路径沿用原解析。
- **每书源独立阅读存档**：`/etc/penui-nhist-<site>.dat`（0 番茄、1 古典、2 笔趣阁、3 晋江、5 热门），每书源最多 `NHIST_MAX=6` 本；`NovelHistFile` 按 `site` 隔离，记录书名、book_id、章节 0-based 下标、总章数、SavedAt、最近阅读时间。进入任何在线书源前先到 `V_NSRC` 确认页（`nsrc_tap`：上半「读取存档」→ `V_NHIST`，下半「搜索新书」→ 横屏拼音键盘），页内说明“每个书源独立保存 / 自动记住章节与阅读位置 / 每个书源最多保留 6 本”。存档列表点条目即重新抓目录并打开同一章；点底部「搜索新书」直接开键盘。空存档页提供「搜索新书」按钮。阅读正文、返回目录/首页、退出前都会 `nhist_save_current()`。
- **离线热门小说**：`C:\Users\lenovo\adbpt\pen2\build_hot_books.py` 从 TTL/镜像数据集把 20 本高人气完本书解析为 `<slug>.txt` + `.idx`（章节标题正则允许标点，跳过“卷/部/集”分卷行），输出 `hot_out/hot_manifest.json`（20 本、16124 章、约 176.4MB）。打包推送并解压到设备 `/userdisk/alpine/etc/penui-hot/`（40 个文件、169.1MB），`HOT_MAXBOOK=20`、`HOT_MAXCH=4096`。书单：凡人修仙传、雪中悍刀行、庆余年、将夜、诛仙、求魔、仙逆、择天记、大道朝天、飞升之后、道君、龙蛇演义、搜神记、蛮荒记、仙葫、尘缘、十州风云志、大唐行镖、人道纪元、幽冥仙途。首页新增 `热门小说|s:hot`（`V_HOT`，每页 10 本共 2 页），点书进目录（`1/N页`），顶栏「跳章」按钮进入 `V_CHGO=26` 数字键盘（3 列 4 行，键中心 x=34/86/138，y=180/234/288/342；确定 (138,342)，删除 (34,342)），标题左侧“输入章号”、右侧“共 N 章”。热库阅读也会写同 site=5 的独立存档。
- **首页配置**：`penui-home.txt` 更新为 13 个入口（6 行 2 列 + 第 7 行 1 个）：B站热门 / B站搜索、番茄小说榜 / 番茄搜书名、热门小说 / 笔趣阁搜书、晋江搜书 / 百度搜索、AI搜索 / 小游戏、蓝牙配对 / 音量调节、亮度调节。首页 `HOME_Y0=98, HOME_HEIGHT=67, HOME_PITCH=74`，热门小说 `(45,275)`、笔趣阁 `(125,275)`、晋江 `(45,350)`。
- **B 站搜索标题错位修复**：解析 JSON 时严格按 `bvid` 与 `title` 成对取出并保序（不再用会错位的独立正则拼接），标题追加 `html_unescape()` 处理 `&amp;` 等实体。实测搜索“凡人修仙传”返回 8 条，bvid 顺序与 B 站 API 完全一致（0 `BV1mBUrzMEU8`→1 `BV13xUUz8Etn`→…→7 `BV1UD766GEFF`），列表截图与 API 一致。
- **其他 UI 收尾**：章节页顶栏不再拼接 `·N章` 避免书名截断；跳章页改为“输入章号 / 共 N 章”分行；`render_nsrc()` 存档副标题改为紧凑格式 `已有%d本·%s`（宽度 84），长书名不再把“最近：”挤没；笔趣阁搜索 bookid 偏移修复为 `href="/biquge/"` 后 `h+14`（原 `h+15` 会吃掉首位数字导致打开错书）。
- **验证结论（共 3 轮，达到上限）**：第 1 轮发现 bookid 截断并修；第 2 轮验证全章节（凡人修仙传 2451 章）、跳章 500、独立存档自动保存/读取恢复、B 站搜索 8 条顺序一致、热门第 2 页及《道君》目录、晋江/番茄确认页；第 3 轮重启后再次进入，确认 `V_NSRC` 显示“已有1本·凡人修仙传”无截断、`V_NHIST` 存档条目仍在、点击后日志 `bqg toc total=2451` → `bqg open …/9134808.html` → `nhist save site=2 book=32308 ch=499`，正文恢复第 500 条。最终截图 `nv3_nsrc.png`、`nv3_nhist.png`、`nv3_restored.png`（第 2 轮为 `nv2_*.png`）。测试产生的 `penui-nhist-*.dat` 已清理，设备已退出第二系统回到原厂界面。
- **决策备忘**：这 20 本热门来自镜像数据集而非番茄/起点实时榜单，如需即时榜单要另换数据源；番茄、晋江 VIP 正文仍受付费墙限制。