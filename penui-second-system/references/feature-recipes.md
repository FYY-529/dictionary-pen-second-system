# 常见改动配方

> 所有配方都以 `references/penui-architecture.md` 为地图；改完都走 SKILL.md「标准流程」编译 → `-Deploy` → 截图/日志 → 同步 `deploy\penui.c` 与使用说明。

## 1. 新增一个首页内置入口（`s:xxx`）

1. `enum { V_HOME = 0, ... }`（约 1031 行）加 `V_XXX`。
2. `paint()` 加 `else if (view == V_XXX) render_xxx();`（若该页是横屏，把 `V_XXX` 加进 `alt_land = (view == V_DDZ || view == V_MJ || view == V_INPUT)` 条件）。
3. 写 `render_xxx()`：照 `render_home`/`render_brightness` 模板，开头 `fill(0,0,SCR_W,SCR_H,C_BG); draw_topbar();`，参数变化后调用 `paint()`。
4. 写 `xxx_tap(x,y)` 或在 `on_release()` 的合适位置加分支；**顶栏左侧返回分支**（`y < TOPH && x < 22`）默认 `view = V_HOME`，无需额外处理。
5. `go_url()` 加：
   ```c
   if (url && !strncmp(url, "s:xxx", 6)) { /* 初始化状态 */ view = V_XXX; paint(); return; }
   ```
   注意顺序：带前缀包含关系的要放前面（如 `s:brightness` 不能排在 `s:bright` 前却匹配 `s:bright` 之类的坑；参照现有 `s:bright` 在 `s:bt` 之前）。
6. 设备 `/userdisk/alpine/etc/penui-home.txt` 追加一行 `显示名|s:xxx`（用 `-ShFile` 脚本写设备文件，或 `echo '显示名|s:xxx' >> ...`）。`home_accent()` 按 `url`/`name` 给个颜色，避免全是默认色。
7. 若要带搜索框：走输入法——`go_url` 里 `kb_open(N)`，`kb_open` 加标题，`kb_go` 加提交分支。

## 2. 新增/改造一个搜索书源

见 `references/web-sources.md` 第 8 节清单。要点：先写一个设备内探测脚本（`-ShFile`）用 curl 验证页面结构，再写解析；大页面落盘；GBK 页面先 `gbk2utf8`；列表结果统一塞进 `v_title/v_bv` 走 `V_VIDEO`。

## 3. 新增一个小游戏

1. 枚举加 `V_XXX`，`paint()` 加 `render_xxx()`。
2. 状态机 + 渲染 + 点击：`xxx_reset()`、`xxx_step()`（定时推进，由 `ui_loop` 的 tick 路径调用或渲染时基于 `now_s()` 计算）、`render_xxx()`、`xxx_tap(x,y)`。
3. `render_games()` 网格里加一张卡片（名字两字 + 高分/图标），`games_tap()` 对应坐标里 `view = V_XXX; xxx_reset(); paint();`。
4. `on_release` 顶栏返回分支的 `if (view == V_SNAKE || ... ) view = V_GAMES;` 里追加 `V_XXX`。
5. 最高分/存档：复用 `game_scores_load/save` 或 `diff_load/save` 的配置文件模式（`/etc/penui-*`）。
6. 横屏游戏（如扑克/麻将类，逻辑 560×172）把 `V_XXX` 加进 `alt_land`，并用 `game_topbar`、`game_panel`、`game_draw_back`。

## 4. 棋盘/棋牌类 AI 改动

- 斗地主三档：`dd_diff` 0/1/2 对应普通(`dd_find_beat`/`dd_ai_lead`)、困难(`dd_hard_*`)、噩梦(`dd_nm_*`，带队友/敌人判断 `dd_nm_teammate/enemy_min`)；改难度时先改选择入口 `dd_ai_choose(p, out)`。
- 麻将：`mj_is_win` 判断胡牌（含红中当万能、七对/顺子），`mj_ai_pick_discard` 弃牌打分，`mj_find_chi` 吃牌。
- 验证必须打到结算：用 `-Tap` 走几手或临时注入，日志/截图确认胜负结算弹窗显示正常（历史 bug：噩梦难度与胜负结算曾出错，已修）。

## 5. 输入法与搜索提交

- 关键词输入：`V_INPUT`（横屏）→ `kb_tap` → 拼音组字走 `ime_*` 异步候选；`kb_go()` 根据 `kb_mode` 提交：0 通用打开 URL/搜索，1 番茄，2 B站，3 DeepSeek，4 笔趣阁，5 晋江，6 百度，7 起点。
- 输入法数字页与候选翻页：`kb_page`（0 字母 / 1 数字符号），字母页第 3 行第 8 列「123」切换；数字页首行 `1..0`、次行 `. / : - _ @ ? ! = +`、底行 `abc / 空格 / ( ) # & % , / 删除`。`IME_SYLS[]` 由 `gen_ime_full.py` 从 `pinyin.txt` + `common3500.txt` 生成（406 音节、9171 字位、每音节 24–80 字）；`IME_MAXC 80`、`IME_CAND_BYTES 256`、`IME_NET_MAX 8`。候选条每页 `KB_CANDN 6` 个，右侧 `1/N>` 可点翻页，`ime_page` 随候选变化归零/夹紧，`kb_pick()` 按 `ime_page*6` 取字。
- DeepSeek 连续对话与合并入口：`ai_search_go()` 使用 `ai_hist_q/ai_hist_a` 最近 6 轮，`ai_call_remote()` 发送 system+history+当前问题；`V_DEEPSEEK = 24`（`render_deepseek()` / `deepseek_tap()`）是首页唯一 DeepSeek 入口，两张卡分别进入历史列表（`V_AIHIST`）或 `ai_chat_reset(); kb_open(3)` 开启新对话。`ai_back_hist` 标志：从历史打开回答后返回历史列表，历史列表返回 DeepSeek，新对话返回首页；`V_AI` 顶栏「新会话」重置上下文与标志；`s:ai` 旧路由重定向到 `V_DEEPSEEK`，`s:aihist` 仍可直达历史列表。
- AI 会话历史：`V_AIHIST=23`（`render_aihist()` / `aihist_tap()`）；每次回答成功 `ai_store_sync()` 写入 `/etc/penui-ai-hist.dat`（`AiStore`：12 个会话 × 6 轮，`.tmp` 后 rename；懒加载 `ai_store_load()`）。列表标题「历史对话」，卡片显示标题/轮数/北京时间/最新问题与红色「删除」，右上角「清空」；点击卡片 `ai_hist_open()` 恢复上下文到 `V_AI`，删除/清空都走 `aihist_confirm` 二次确认；删除当前会话会重置 `ai_hist_n/ai_turn_no/ai_cur_sess`。Alpine chroot 无 `/etc/localtime`，时间用 `gmtime(updated + 8*3600)` 显示北京时间。
- 新增搜索入口时别改 `kb_tap` 几何，除非明确要调键盘布局（`kb_build` 三行十列 `KbKey`，`kb_key_rect` 算位置）。
- 中文输入相关调试：日志搜索 `ime` / `kb` 关键字；`render_input` 顶部显示当前模式标题 `cur_title`；真机触发书源测试钩子支持 `1 关键词`（B站搜索，可检查 `video N: BV... 标题` 日志与 `/tmp/bili_search.json` 一致性）。

## 6. 页面/正文/阅读体验

- 页面渲染 `render_page`：行高 `LH 17`、字号 13、链接行染 `C_LINK`、右侧滚动条、底部 `novel_page` 时是「上一页/下一页」按钮而非状态栏。
- 翻章：`goto_prev_chapter/goto_next_chapter`；预取：`prefetch_chapter`（番茄），笔趣阁/晋江按需取。
- 长文本上限 `TEXTMAX`、`LINEMAX`、`SRC_MAXCH` 在书源区顶部定义，扩容注意所有 `malloc(TEXTMAX)` 都一致。
- 选章键盘：目录页（`list_mode==2`）顶部动作「选章」→ `chpick_on` 状态、`render_chapter_picker()` + `chpick_tap()`；`on_release` 在 `V_VIDEO && chpick_on` 时优先拦截点击，避免穿透到目录。改完在真机输入一次章号确认 `chpick jump num=... pn=... idx=...` 日志。
- 阅读历史：新增书源若要让首页「继续阅读」可用，需在 `open_chapter()` 里设置 `chap_cur_id/chap_cur_name/chap_global`，并让 `src_chapter_finish()` 在排版完成后调用 `read_hist_save()`；滚动保存由 `scroll_to()` 统一处理。历史文件 `/etc/penui-read.conf`，字段见 `references/web-sources.md` 第 9 节。回读恢复流程在 `go_url("s:continue")`（先 `read_hist_load` → 设置 `v_pn/chap_idx/chap_global/hist_restore_scroll` → `load_chapters` → `open_chapter`）。

## 7. UI 美化与性能/耗电

- 视觉语言：浅底 `C_BG`，白卡片 `cardc(x,y,w,h,accent,ac)`/`card()` 带圆角与左强调条，主题绿 `C_ACC 0x0a7a68`，正文深色 `C_TXT`，次要 `C_DIM`，字号 9–15（标题 15、正文 13、条目 12–13、提示 9–10）。
- 宽度只有 172：多字标题用 `draw_text_fit` 截断；同行多按钮要算好 x 范围并留 4px 间距；`TOPH 30` 顶栏、底部按钮在 `SCR_H-34` 一带；列表页底部留 64（`LIST_BOT`）。
- 动效克制：只在关键交互加，别做常驻定时重绘。
- 性能：事件驱动，不忙等；只在状态变化时 `paint()`；`paint()` 自带 >45ms 慢帧日志（`paint %.0fms view=`），验证时看日志有无慢帧。大内存一次 `malloc` 复用（`body`、`TEXTMAX`），不要在绘制循环里分配。
- 功耗：亮度默认 `UI_BRIGHTNESS 72`、最低 `BL_MIN 16`；回原系统时恢复亮度（`saved_brightness`）；视频默认静音 `force vol 0`。

## 8. 文档同步（必做）

`C:\Users\lenovo\adbpt\第二系统-使用说明.md` 已有 39 节，按顺序追加「第 N 节」，格式沿用现有小节：功能说明、入口路径、涉及函数/文件、验证记录（真机截图文件名 + 关键日志）。首页书签/新配置项若变化，也更新「首页书签」一节。

## 9. 设备内探测脚本模板

`probe.sh`（本地写、`scripts\penui-ctl.ps1 -ShFile .\probe.sh` 执行）：

```sh
#!/bin/sh
UA='Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
curl -4 -ksSL --max-time 20 -A "$UA" -o /tmp/probe.html 'https://example.com/search?q=test'
wc -c /tmp/probe.html
grep -o 'href="[^"]*"' /tmp/probe.html | head -20
```

先 `head -c 600 /tmp/probe.html` 看有没有验证码/跳转，再决定解析锚点。