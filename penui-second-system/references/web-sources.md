# 网络书源/抓取配方（实测结论）

> 设备内没有常规浏览器可用，正文统一走 `lynx`（`load_page`），列表/书源走 `curl` + 手写字符串解析。以下 URL、头、解析锚点均为真机跑通后的现状，改站点前先用 `scripts\penui-ctl.ps1 -ShFile` 在设备里现 curl 一遍确认。

## 0. 通用约定

- UA 常量（penui.c 约 1563 行）：
  - `UA_MOB` = iPhone Safari 16 的 UA；`UA_PC` = Windows Chrome 120 的 UA。
- curl 习惯用法：`curl -4 -ksSL --max-time 20 -A '<UA>' [额外头] '<url>' 2>/dev/null`。部分站点要 `-e '<referer>'`。
- 抓取失败先 `sleep(1)` 重试一次（笔趣阁搜索就这样做）。
- **GBK 站点**（晋江）：先 `curl_get` 拿到原始字节，再 `gbk2utf8(raw, n, u8, TEXTMAX)`（内部 iconv，`UTF-8//IGNORE` 容错）后再做字符串匹配。
- **关键词编码**：UTF-8 站点用 `url_encode`；晋江要 GBK 百分号编码——设备 `iconv` 不支持 `-t gbk`，所以用设备里 `/usr/bin/python3 -c 'import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1].encode("gbk")))' '<kw>' > /tmp/jjenc.txt`，再读回。
- **大页面落盘**：`curl -o /tmp/xxx.html`，再用 `bqg_read_file(path, buf, size)` 读入（百度结果页约 1MB，`run_capture` 缓冲装不下会截断）。
- 解析工具：`span_text(start,end,out,sz)` 去标签取纯文本、`src_trim`、`html_unescape`、`utf8_copy`、`utf8_trunc`、`src_trim`。
- 统一列表数据结构：`v_title[]/v_bv[]/v_url[]/nvid`（`MAXVID=10`），`list_mode`（0 视频 1 书 2 章 3 网页结果）、`list_source`（0 番茄 2 笔趣阁 3 晋江 4 百度 5 起点）、`chap_source`、`bk_id[]/bk_name[]/bk_n/bk_page/bk_more`（长目录）、`bk_src/bk_book` 缓存键。
- 统一收尾：正文装进 `body` 后调 `src_chapter_finish()`（排版、重置滚动、切 `V_PAGE` 的 `novel_page` 模式）。

## 1. 笔趣阁（bqg221.com，src=2）

| 步骤 | 配方 |
|---|---|
| 搜索 | `POST https://www.bqg221.com/search.html`，`-e https://www.bqg221.com/`，`--data-urlencode 's=<kw>'`。响应是 UTF-8。结果锚点 `href="/biquge/<数字id>/"`，取 `<a>` 文本作书名，去重后填入 `v_bv[i]=<id>`、`v_title[i]=书名`。`bqg_search()`(1759) |
| 目录 | 目录分页是「最新章节在前」，需 `bqg_fetch_toc(bookid)`(1900)：并行 curl `https://www.bqg221.com/biquge/<id>/`（存 `/tmp/bqtoc_0.html`）与 `index_2..8.html`（`& ... & done; wait`），逐个 `bqg_read_file` 交 `bqg_toc_parse()`(1813) 去重收集，再 `bqg_sort()`(1859) 按章节 id 数值升序（`bk_key`）排好。`bqg_load_chapters()`(1929) 每页切 10 条给 `v_bv/v_title`，`chap_total=bk_n`，`v_can_page`。日志 `bqg toc total=`、`bqg chapters n= pn= total=` |
| 正文 | `bqg_open_chapter(cid)`(1999)：`https://www.bqg221.com/biquge/<book>/<cid>.html`。有的章节是 JS 混淆（响应含 `qsbs.bb(`），`bqg_decode_into()`(1955) 解码；可能还有分页 `<cid>_2.html`、`<cid>_3.html` 循环拼接直到取不到。最后 `bqg_strip_intro()`(1981) 去掉书页自带的「本书名称/作者/简介」块，再 `src_chapter_finish()` |

## 2. 晋江文学城（m.jjwxc.net，src=3）

| 步骤 | 配方 |
|---|---|
| 搜索 | 关键词 GBK 编码（见上）→ `https://m.jjwxc.net/search?kw=<enc>`，`UA_MOB`。响应 GBK，`gbk2utf8` 后找 `href="/book2/<数字id>"`，取锚文本（含书名与作者信息，`utf8_copy` 存入，JS 端会截断显示）。`jj_search()`(2050) |
| 目录 | `https://m.jjwxc.net/book2/<bookid>?more=0&whole=1`（**必须带 `?more=0&whole=1`**，否则只给部分目录），`UA_MOB`，GBK→UTF-8 后匹配 `href="/book2/<bookid>/<cid>"`，`jj_clean_name()`(2116) 清洗锚文本（去掉「12.」「[14月前更新]」「[锁]」等，遇全角空格/摘要截断），存 `bk_id/bk_name`。`jj_load_chapters()`(2148) |
| 正文 | `https://m.jjwxc.net/book2/<book>/<cid>`，`UA_MOB`，GBK→UTF-8。标题取 `<h2 class="big o">…</h2>`，正文取 `<ul class="content_ul"> … </ul>` 之间 `span_text`。取不到（VIP 章）给提示「VIP 章节需要登录购买，免费章节可以直接看」。`jj_open_chapter()`(2215) |

## 3. 百度搜索（www.baidu.com，src=4）

| 步骤 | 配方 |
|---|---|
| 搜索 | 必须用完整的 PC 浏览器头，否则直接验证码页：`UA_PC` + `Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8` + `Accept-Language: zh-CN,zh;q=0.9,en;q=0.8` + `Upgrade-Insecure-Requests: 1` + `Sec-Fetch-Dest: document` + `Sec-Fetch-Mode: navigate` + `Sec-Fetch-Site: none`，`-o /tmp/bds.html 'https://www.baidu.com/s?ie=utf-8&wd=<url_encode(kw)>'`。`bd_search()`(2261) |
| 解析 | 读 `/tmp/bds.html`（分配约 1.2MB），找 `<h3` 到 `</h3>` 区间里的 `href="http`（排除 `baidu.php`），标题 `span_text`，存入 `v_title[]`、`v_url[]`，`list_mode=3`、`list_source=4`；列表页底部提示改「点结果看网页正文」 |
| 打开结果 | `on_release` 里 `list_mode == 3` 时 `go_url(v_url[idx])`；`go_url` 检测到 `baidu.com/link?` 就 `curl -4 -ksS -o /dev/null -m 15 -A UA_PC -w '%{redirect_url}' '<url>'` 解出 302 真实地址（日志 `bd real url:`），再 `load_page` 交给 lynx 渲染。百度结果页为编码/GBK 混杂，lynx 自己处理 |

## 4. B站热门/搜索（`p:` 模板，list_mode=0）

- `go_url("p:<模板url>")` → `load_videos(url)`(1366)，模板支持 `{pn}`（页码占位，`build_pn_url`）和 `{off}`（(pn-1)*10）。`parse_bili_videos()`(1335) 解析 API JSON 里的标题/`bvid`。
- 搜索：`load_bili_search(kw)`(1384)，`v_pn` 翻页，`search_mode=1`。
- 播放：点条目进 `V_CONFIRM`（`render_confirm` 提示默认静音），确认后 `start_playback(i)`(2994) 以 `force vol 0` 播放（日志 `play video <i> bv=... (force vol 0)`），`V_LOADING` 可取消。之前的验收要求是连续 20 次打开视频均静音。

## 5. 番茄小说（`b:` 书库 API，list_mode=1，list_source=0）

- `go_url("b:<apiurl>")` → `load_books(url)`(2484) + `parse_fq_books()`(2542)。
- 搜索：`load_fq_search(kw)`(2574)，`reload_search_page()`(2597) 用于翻页/重试。
- 目录/正文：`load_chapters(bookid)`(2429)、`open_chapter(id)`(2381)、`prefetch_chapter(id)`(2371 预取下一章)。

## 6. AI 搜索（`s:ai`，kb_mode=3）

- 配置 `/etc/penui-ai.conf`（模板见 `C:\Users\lenovo\adbpt\penui-ai.conf.example`）：`provider=deepseek|doubao`、`api_key=...`、`model=...`、`endpoint=...`（可选，有默认）、`reasoning_effort=none|low|high|max`（可选）。只支持 ASCII，等号不要加引号。
- DeepSeek 官方当前模型名 `deepseek-flash` = DeepSeek-V4.1-Flash-1214（旧 `deepseek-chat` 已弃用）；高推理用 `reasoning_effort=high`，请求体 `max_tokens=4096`、curl 超时 90 秒。免费 Pollinations 回落不带 `reasoning_effort`。
- `ai_load_conf()`(3126) → `ai_call_remote()`(约 3440) 走 OpenAI 风格 `/chat/completions`，`ai_json_messages()` 组装 system + 最近 6 轮会话历史 + 当前问题；`ai_parse_content()` 取最终 `content`（注意不是 `reasoning_content`）；未配置或失败时回退 `bing_snippets()`（必应 RSS/摘要，免 Key）。
- 多轮会话：`ai_hist_q/ai_hist_a[6]`、`ai_chat_reset()`、`ai_chat_append()`；`ai_search_go()`(约 4050) 在历史非空时跳过必应摘要、只把追问交给模型结合上文回答；结果页底栏 `上翻 / 继续问 / 下翻`，顶栏 `新会话`（清空上下文并 `kb_open(3)`）；`go_url("s:ai")` 进入时也清空上下文。
- 会话历史：成功回答后 `ai_store_sync()` 自动保存到 `/etc/penui-ai-hist.dat`（宿主 `/userdisk/alpine/etc/penui-ai-hist.dat`，`AiStore` 最多 12 会话 × 每会话最近 6 轮，`.tmp` 后 rename）；首页「AI 历史|s:aihist」进入 `V_AIHIST=23`，`render_aihist()`/`aihist_tap()` 列表卡片（标题/轮数/北京时间/最新问题/删除按钮）；点击卡片 `ai_hist_open()` 恢复上下文进 `V_AI`，右上角「清空」；删除/清空均二次确认，删除当前会话会清空活动上下文；日志关键字 `ai hist save/del/open/clear`。Alpine chroot 无 `/etc/localtime`，时间用 `gmtime(updated + 8*3600)` 显示北京时间。
- 入口：`ai_search_go(q)`，过程视图 `V_WAIT`，结果塞进 `body` 进 `V_PAGE` 自定义排版 `V_AI`。日志会输出 `ai remote provider=... model=... effort=... hist=N` 与 `ai done ... hist=N turn=N`；验证截图存 `fw\ai_chat_*.png`、`fw\ai_hist_*.png`。

## 7. 已验证死路（不要重试，除非站点改版后重新验证）

| 目标 | 现象 |
|---|---|
| `bqg70.com` | 书页全部 404 |
| `bqg128.com` | 目录/书页靠 JS 跳转，curl 拿不到真实地址 |
| `m.baidu.com` | 必需验证码 |
| `www.baidu.com` 不带完整浏览器头 | 必出验证码页 |
| `baike.baidu.com` | 403 |
| 晋江 PC 版 `onebook.php` | 页面无章节链接（改用 `m.jjwxc.net`） |
| 设备内 `iconv -t gbk` | 不支持，改用设备 python3 |
| 古典书库（`s:books`） | 入口已删除（`load_home` 跳过该行，`go_url` 分支保留但不可达） |
| 依赖 JS 运行的网页入口 | 设备无浏览器 JS 引擎，只能原生 C 重写（如小游戏） |

## 9. 起点中文网（m.qidian.com，src=5，2026-12-22 实测）

> 关键结论：`www.qidian.com` 全部 202 反爬（返回 `probe.js` 空壳）；必须用手机站 `m.qidian.com`，`UA_MOB` + `Referer: https://m.qidian.com/`，curl 一律加 `--compressed`（目录 1.7MB 源码压缩后 185KB、0.8 秒）。

| 步骤 | 配方 |
|---|---|
| 搜索 | `get /search?kw=<url_encode(kw)>`（会跳到 `/soushu/<kw>.html`），锚点 `href="//m.qidian.com/chapter/<bid>/0/"`、`title="<书名>在线阅读"`。`qd_search()`(2413) 解析 10 本填入 `v_title/v_bv`，`list_mode=1; list_source=5`，日志 `qd search n=10 len=...` |
| 目录 | `get /book/<bookid>/catalog/` → `-o /tmp/qdtoc.html`，读入 4MB 缓冲扫描 `class="_chapterItem_"` 锚点（顶部「最新章节」区块 `_secondHeader_` 需跳过）；每项含 `data-cid`、`<h2>标题</h2>` 和免费/VIP 标记（免费锚文本有 `> 免费 `，付费是 `> App免费 `）。`qd_fetch_toc()`(2486) 存 `bk_id/bk_name/bk_vip`；`qd_clean_title()`(2396) 去掉「第四卷 风起海外 第九百…」的卷名前缀。`SRC_MAXCH=3200` |
| 章节列表 | `qd_load_chapters()`(2547) 从 `bk_id/bk_name/bk_vip` 按页切 10 条；目录底部页码显示 `第 X/Y 页`；VIP 行右侧橙色 VIP 小标、不显示 `›` |
| 正文 | `get /chapter/<bookid>/<cid>/`，免费章正文在 `<main>` 内，`<p>` 分段；`html_block_text()` 把 `<p>/</p>/<div>/<li>/<br>` 转成换行后 `src_chapter_finish()`。`qd_open_chapter()`(2573) 的 h1 也要过 `qd_clean_title()`。VIP 章 `vipStatus=1`，`<main>` 只有约 100 字试读，正文前加「【VIP 试读】本章为起点 VIP 章节，完整内容需登录购买。」 |
| 入口 | `s:qd` → `kb_open(7)`（kb_mode=7）；`src_search()`/`reload_search_page()`/`load_chapters()`/`open_chapter()`/`go_url()` 均已支持 src=5；测试钩子 `/tmp/penui_search` 支持 `5 关键词` |
| 章节选择 | `render_video()` 目录页顶部动作「选章」→ `render_chapter_picker()`(4089) 数字键盘 + `chpick_tap()`(4120)（`CHPICK_Y0=148`，行距 54，列步长 50，按钮 42×46，第4行 清空/0/确定）；输入 1..chap_total 跳章：`v_pn=(n-1)/10+1, chap_idx=(n-1)%10, chap_global=n-1` |
| 阅读历史 | `/etc/penui-read.conf` 字段 `source/book/book_name/idx/total/chap_id/chap_name/scroll`；`read_hist_load()`(1780)/`read_hist_save()`(1807) 写 `.tmp` 后 rename；`open_chapter()` 记当前 id/标题，`src_chapter_finish()` 排版后恢复 `hist_restore_scroll` 并保存；`scroll_to()` 结束也保存；首页 `继续阅读|s:continue` 读历史恢复并走 `load_chapters→open_chapter` |

- 验证脚本/截图：`fw\qd_*.png`；目录 2611 章 15–20 秒的老问题已由 `--compressed` 解决。
- `penui-ctl.ps1 -Search` 已允许首位书源编号 5。

## 10. 新增一个书源的落地清单

1. 写 `xxx_search(kw)`：置 `nvid=0; list_mode=1; list_source=N; v_can_page=0;`，结果填 `v_bv[i]`（书 id）与 `v_title[i]`，结尾 `logline("xxx search n=%d", nvid)`。
2. 写 `xxx_load_chapters(bookid)` / `xxx_open_chapter(id)`，并在 `load_chapters()`/`open_chapter()` 里加 `if (chap_source == N)` 分派；`src_search(kw, src)` 加分支；`reload_search_page()` 加上 `list_source == N`。
3. `kb_open()` 加 mode 标题、`kb_go()` 加提交分支、`go_url()` 加 `s:xxx` 分支、`kb_tap`/返回逻辑里如有按 mode 判断的地方补上。
4. 设备 `/userdisk/alpine/etc/penui-home.txt` 加一行 `显示名|s:xxx`，`home_accent()` 给个图标色。
5. 用 `-Search` 钩子或键盘在真机走通「搜索 → 目录 → 正文」三步并截图确认；再追加使用说明章节。