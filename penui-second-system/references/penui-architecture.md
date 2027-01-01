# penui.c 源码架构（约 9951 行单文件）

> 行号来自 9951 行版本，改动后会漂移；始终用 Grep 函数名定位。文件位于 `C:\Users\lenovo\adbpt\src\penui.c`。

## 1. 顶部宏与常量（1–86 行）

- 屏幕：`SCR_W 172`、`SCR_H 560`（竖屏物理）；横屏逻辑画布 `G_W 560`、`G_H 172`；顶栏 `TOPH 30`；正文行高 `LH 17`。
- 字体 `FONT_MAIN "/usr/share/fonts/Harmony.ttf"`；日志 `LOGFILE "/tmp/penui.log"`。
- 调色板：`C_BG 0xf4f7fb`、`C_CARD`、`C_LINE`、`C_PANEL`、`C_TXT 0x14202c`、`C_DIM`、`C_ACC 0x0a7a68`、`C_ACC_D`、`C_LINK 0x0b57d0`、`C_DANGER`、`C_PINK/C_ORANGE/C_AMBER/C_VIOLET/C_SKY/C_BLUE`（首页图标配色）。
- 亮度：`UI_BRIGHTNESS 72`、`BL_PATH /sys/class/backlight/backlight/brightness`、`BL_MAX`、`BL_CONF /etc/penui-brightness`、`BL_MIN 16`。

## 2. 帧缓冲与 2D 绘制

| 函数 | 位置 | 作用 |
|---|---|---|
| `fb_init` / `fb_vis_page` / `fb_pan_to` / `fb_build_rotated` / `fb_flush` | 296–425 | mmap `/dev/fb0`；双缓冲翻页（`fb_pages`、`fb_stride`、`fb_pad`）；`fb_build_rotated` 把 560×172 横屏画布旋转写入竖屏缓冲；`fb_flush` 推到显存 |
| `fb_snapshot` / `fb_restore` | 425–443 | 保存/恢复整帧（弹窗或切换时用） |
| `px` / `fill` / `rrect_fill` / `cardc` / `card` / `blend_px` | 443–507 | 点、矩形、圆角矩形、带左侧强调条卡片、半透明混合 |
| `draw_text(x,y,s,color,size)` / `text_width` / `draw_text_fit` / `button` | 620–702、4795 | FreeType 字形缓存（`gkey`/`font_init`），返回宽度；`draw_text_fit` 超宽截断加省略；`button(x,y,w,h,label,bg,fg,size)` 画圆角按钮 |
| `now_s()` | 702 | 单调时间（秒），用于帧耗时与超时 |

画布变量：`canvas`、`alt_land`、`canvas_w`、`canvas_h`。`paint()` 开头按视图决定横竖屏：`alt_land = (view == V_DDZ || view == V_MJ || view == V_INPUT)`。

## 3. 视图状态机

枚举（约 1031 行）：

```
V_HOME=0 V_PAGE=1 V_LINKS=2 V_INPUT=3 V_CAL=4 V_VIDEO=5 V_CONFIRM=6 V_LOADING=7
V_BRIGHT=8 V_GAMES=9 V_SNAKE=10 V_G2048=11 V_VOLUME=12 V_BT=13 V_DDZ=14 V_MJ=15
V_BOOKS=16 V_WAIT=17 V_MINE=18 V_GOMOKU=19 V_SUDOKU=20 V_JUMP=21 V_AI=22 V_AIHIST=23 V_DEEPSEEK=24
```

`V_AI` 为 AI 回答结果页，`V_AIHIST` 为 AI 会话历史列表页（`render_aihist()` / `aihist_tap()`，`aihist_confirm` 控制单条删除/清空确认弹窗），`V_DEEPSEEK=24` 为 DeepSeek 合并入口页（`render_deepseek()` / `deepseek_tap()`：继续历史对话 / 开启新对话，`ai_back_hist` 控制返回路径）。

全局 `static int view = V_HOME;`。`paint()`（8994）先画 `render_<View>()`，再 `fb_flush()`，单帧 >45ms 写日志。若 `last_tap_x >= 0 && !alt_land`，右下角叠加显示 `x,y` 调试文本（`last_tap_x` 置负可关闭）。

渲染函数：`render_home`(8861) `render_page`(8942) `render_links`(8978) `render_input`(4303) `render_cal`(1045) `render_video`(2907) `render_confirm`(2941) `render_loading`(2958) `render_brightness`(4621) `render_games`(8673) `render_snake`(5046) `render_g2048`(5231) `render_ddz`(6601) `render_mj`(7365) `render_books`(7628) `render_wait`(4237) `render_mine`(7803) `render_gomoku`(8050) `render_sudoku`(8264) `render_jump`(8571) `render_volume`(4710) `render_bt`(4824)；顶栏 `draw_topbar`(3028)。

## 4. 事件循环与点击分发

- `ui_loop()`(9457)：读 `/dev/input/event2` 的 `input_event`，维护 `down`、`px/py`、`dx/dy`、`prx/pry`（原始坐标），抬起时经 `map_pt` 换算逻辑坐标后调用 `on_release(x, y, dx, dy)`。
- `on_release()`(9179) 判断顺序（新增交互前先看清顺序，在正确分支里加）：
  1. 打开 0.35 秒内的点击直接忽略（防误触）；
  2. `exit_confirm` 弹窗：左按钮取消、右按钮 `exit(0)`、点左上角取消；
  3. `V_CAL`：记录 4 个校准点；
  4. `V_CONFIRM`（视频播放确认）：左「播放」右「取消」；
  5. `V_LOADING`：左上或中间按钮取消播放；
  6. `V_INPUT` → `kb_tap(x, y)`；
  7. `y < TOPH`（顶栏）：左侧 `x < 22`（横屏 `< 46`）为返回/退出：`V_HOME` 弹退出确认；游戏类回 `V_GAMES`；书库返回；其他回 `V_HOME`。右侧是各视图自己的按钮（游戏难度条、重开、书源切换、键盘、亮度/音量保存等）；
  8. 各列表/页面主体：`V_VIDEO` 列表点击与滚动、`V_HOME`（9417）、`V_LINKS`、`V_PAGE` 等。
- `V_HOME` 点击：按 `home_pitch` 求 `idx = (y - HOME_Y0 + home_scroll) / home_pitch`，调用 `go_url(bm_url[idx])`；`abs(dy) >= 14` 时滚动列表；底部按钮 `SCR_H-34` 是返回原系统提示。
- `scroll_to()`、`home_scroll / home_max_scroll`、`scroll_y`（正文）——加可滚动列表时照 `render_home` 里的滚动条算法写。

## 5. 首页与 URL 路由

- `load_home()`(1169)：读 `/etc/penui-home.txt`，每行 `显示名|目标`，`#` 注释跳过；目标前缀白名单：`http`、`p:`（B站/视频列表模板）、`b:`（番茄小说书库/榜单 API）、`s:`（内置功能）、`x:`。读不到时回退两条默认项。`s:books` 已被跳过。
- 当前首页配置（`penui-home.txt`，12 项）：哔哩哔哩热门 `p:…`、B站搜视频 `s:bili`、番茄小说榜 `b:…`、番茄搜书名 `s:fq`、笔趣阁搜书 `s:bqg`、晋江搜书 `s:jj`、百度搜索 `s:bd`、AI 搜索 `s:ai`、小游戏中心 `s:games`、蓝牙配对 `s:bt`、音量调节 `s:volume`、亮度调节 `s:bright`。
- `go_url(url)`(9034) 路由：
  - `s:bqg` → `kb_open(4)`；`s:jj` → `kb_open(5)`；`s:bd` → `kb_open(6)`；`s:fq` → `kb_open(1)`；`s:ai` → `kb_open(3)`；`s:bili` → `kb_open(2)`；
  - `s:bright`/`s:volume`/`s:bt`/`s:games` → 初始化对应状态后切视图；
  - `b:` → `load_books(url+2)` 进 `V_VIDEO`（`list_mode=1`）；
  - `p:` → `load_videos(url+2)` 进 `V_VIDEO`（`list_mode=0`，`v_can_page=1`）；
  - `baidu.com/link?` → curl `-w '%{redirect_url}'` 解 302 真实地址再继续；
  - 其余 → `load_page(url)` 进 `V_PAGE`。
- `home_accent(url, name)`(8843)：按目标/名称给首页图标配色（新增内置 `s:` 项时给它加一条颜色）。
- `kb_open(mode)`(4158)：mode 0 通用网址输入、1 番茄搜书名、2 B站搜视频、3 AI 搜索、4 笔趣阁搜书、5 晋江搜书、6 百度搜索；`kb_go()`(4171) 按 `kb_mode` 分派到 `load_fq_search` / `load_bili_search` / `ai_search_go` / `bqg_search` / `jj_search` / `bd_search`。

## 6. 列表、书库与阅读

- `V_VIDEO` 列表：`MAXVID 10`，一屏 10 条：`LIST_Y0 = TOPH+6 = 36`、`LIST_H 38`、`LIST_PITCH 44`、`LIST_BOT = SCR_H-64`；第 i 条中心 `y = 36 + i*44 + 19`。`list_mode`：0=视频 1=书 2=章；`search_mode`；`v_pn` 页码。
- 视频：`parse_bili_videos`(1335)、`load_videos`(1366)、`load_bili_search`(1384)；`start_playback`(2994)、`cancel_playback`(2978)、`render_confirm`（默认静音播放，`start_playback` 打 `force vol 0` 日志）。
- 番茄：`load_books`(2484)、`parse_fq_books`(2542)、`load_fq_search`(2574)、`reload_search_page`(2597)、`load_chapters`(2429)、`open_chapter`(2381)、`prefetch_chapter`(2371)。
- 通用正文：`load_page`(805)/`load_page_depth`(810)、`layout_page`(713)、`scroll_to`(1140)、`goto_prev_chapter`(9143)/`goto_next_chapter`(9158)；`render_page` 里 `[n]` 形式链接染 `C_LINK`，点链接 `go_url(refs[n-1])`。
- 三新书源（详见 `web-sources.md`）：`src_search`(2318) 统一入口（`chap_source` 2/3/4），`bqg_*`（1759–2048）、`jj_*`（2050–2259）、`bd_search`(2261)；结果都填进同一套 `v_title/nvid/v_api` 列表，章/书 ID 存在统一数组里。

## 7. 输入法（横屏 `V_INPUT`）

`kb_build/kb_key_rect/render_input`(4279–4303)、`kb_tap`(4542)、`kb_input_*`、`kb_backspace`、`kb_toggle_lang`、`kb_go`。中文是连续拼音 + 异步候选：`kb_push`、`ime_local_get`(3951)、`ime_start_async`(4035)、`ime_tick`(4116)、`ime_parse_response`、`ime_merge_all`、`ime_finish_comp`；语音：`voice_start`/`voice_tick`/`voice_finish_from_file`(3916–4025)。`kb_mode` 决定提交动作，见第 5 节。

## 8. AI 搜索

`ai_load_conf`(2620，读 `/etc/penui-ai.conf`，兼容豆包/DeepSeek 等 OpenAI 风格接口)、`ai_call_remote`(2777)、`ai_parse_content`、`bing_snippets`(2707)、`ai_search_go`(2840)。运行中视图 `V_WAIT`（`render_wait`），结果拼成 `body` 后进 `V_PAGE` 正常阅读。

## 9. 小游戏

公共：`game_scores_load/save`(4919/4933)、`diff_load/save`(5321/5334)、`render_games`(8673) 九宫格入口、`games_tap`(8796)、顶栏 `game_topbar`、`game_panel`。每个游戏一套 `render_X` + `X_tap` + 状态/`X_tick`：

| 游戏 | 函数范围 | 备注 |
|---|---|---|
| 贪吃蛇 | `snake_*` 4953–5125 | 定时 `snake_step` |
| 2048 | `g2048_*` 5126–5290 | |
| 斗地主 | `dd_*` / `ddz_*` 5397–6841 | 三档 AI：普通 `dd_find_beat/dd_ai_lead`、困难 `dd_hard_*`、噩梦 `dd_nm_*`；`dd_eval` 牌型评估；`dd_do_play`/`dd_bid`/`dd_end_game`；横屏 560×172 |
| 麻将 | `mj_*` 6842–7627 | 含红中、顺子胡、吃碰杠；`mj_is_win`、`mj_ai_turn`、`mj_tick` |
| 扫雷 | `ms_*` / `render_mine` / `mine_tap` 7710–7928 | |
| 五子棋 | `gm_*` / `render_gomoku` / `gomoku_tap` 7929–8175 | |
| 数独 | `sd_*` / `render_sudoku` / `sd_tap` 8176–8404 | |
| 跳一跳 | `jp_*` / `render_jump` / `jump_tap` 8405–8672 | 按住蓄力物理 `jp_start_jump/jp_press/jp_tick` |

加游戏时：枚举加 `V_XXX` → `paint` 加分支 → 写 `render_xxx`/`xxx_tap` → `render_games` 网格里加入口 → `games_tap` 加点击 → `on_release` 顶栏返回分支的 `V_SNAKE || ...` 列表里加上它。

## 10. 系统设置与守护进程

- 亮度：`brightness_load/save/set`(113–153)、`render_brightness`(4621)、`brightness_tap`(4664)。
- 音量：`volume_load/save/set/hw`(250–295)、`render_volume`(4710)、`volume_tap`(4758)。
- 蓝牙：`bt_send_cmd`(154)、`bt_poll_files`(163)、`render_bt`(4824)、`bt_tap`(4871)，通过 `BT_ACTIVE/BT_STATE/BT_DEVS` 等文件与外部脚本通信。
- 启动/守护：`find_proc`(9667)、`find_cmd`(9694)、`scanner_gpio_off/stop/resume/recover`(9727–9796)、`ui_run`(9799)、`rawlog`(9810)、`watch_loop`(9828)（监听手势 + `/tmp/penui_*` 触发文件）、`do_takeover`（接管屏幕；先弹 `entry_confirm_paint()`/`entry_confirm_run()` 确认页，取消则恢复快照与扫描器）、`crash_handler/crash_install`(9636/9653)、`logline`(9624)。

## 11. 改动时的通用约定

- 新增全局状态放在相关模块上方，命名跟现有风格（`x_` 前缀）。
- 线程/异步：没有线程，全是 `fork` 子进程 + `tick` 轮询文件。
- 耗时网络操作前先切 `V_WAIT`/`V_LOADING` 并 `paint()` 让用户看到提示。
- 所有外部命令经 `popen`/`system` 调 `curl`；捕获短输出用 `run_capture`（已修复 <4KB 读空 bug：按剩余缓冲读）。
- 文本工具：`utf8_next/clen/trunc/copy`、`sanitize`、`strip_html_tags`、`html_unescape`、`json_unescape`、`url_encode`、`b64_dec`、`gbk2utf8`、`plain_range`、`classic_html_to_text`。