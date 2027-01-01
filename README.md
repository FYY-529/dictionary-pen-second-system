# 词典笔第二系统 Skills

两套**自用**的有道词典笔「第二系统」AI Agent Skill，源于多支词典笔的真机改造记录：一套是可移植的通用工作流，一套是单文件 C 帧缓冲 UI（penui）的具体实现流程。

```
SKILL.md                          dictionary-pen-second-system：通用可移植工作流
references/
  device-profile.md               第二支笔（YDPX7-2 / RK3562）实测路径、坐标、音频参数
  adb-credentials.md              各型号 ADB 密码兜底表 + 三支笔实测状态（不含明文）
  qq-voice.md                     QQ 常驻服务 / SDK 参数 / 语音输入脚本细节
  troubleshooting.md              黑屏、触摸失效、闪屏、重复扫码的现场诊断与恢复
  visual-demos.md                 演示 / 动效视频配图的画面规范

penui-second-system/              单文件 C 帧缓冲 UI（penui）的改造、编译部署、真机验证
  SKILL.md                        主流程 + 命令速查 + 高频坑
  references/
    device-env.md                 本机 / 设备 / chroot 三端路径，编译重启截图原理，注入钩子
    penui-architecture.md         源码骨架：画布、视图枚举、render/on_release 分发、几何
    feature-recipes.md            新增首页入口 / 书源 / 小游戏 / 输入法 / AI / 亮度音量蓝牙
    web-sources.md                各站点实测抓取配方（笔趣阁 / 晋江 / 百度 / B站 / 番茄 / 起点 / AI）
    pen2.md                       第二支笔全量踩坑记录（QQ、键盘映射、存档、休眠）
  scripts/
    penui-build.ps1               推到 chroot 内 gcc 编译（-Deploy 编译 + 部署 + 重启）
    penui-shot.ps1                截帧（-Rotate 横屏旋转 270°）
    penui-ctl.ps1                 打开/关闭、逻辑坐标点击滑动、搜索测试、看日志、执行 sh
```

## 安装

把仓库内容放到 AI Agent 的 skills 目录，保持 `SKILL.md` 位于每个 Skill 的根目录：

```text
<你的 skills 目录>/
├── dictionary-pen-second-system/   ← 本仓库根目录的 SKILL.md + references/
└── penui-second-system/            ← 本仓库 penui-second-system/
```

## 使用

直接让 Agent 读取对应的 `SKILL.md`：通用工作流按阶段 0–5 执行（勘察 → 骨架 → 显示触摸 UI → 应用适配 → 真机验证）；penui 流程按「改源码 → 推设备编译 → 部署重启 → 截图注入验证」执行。两者都只依赖文件读写、shell 与 ADB，不绑定特定平台工具。

## 说明

- **不包含任何 API Key**：AI / 语音等在线服务配置由用户在设备本地 `/etc/penui-ai.conf` 自行填写，仓库里只有占位符和协议说明。
- **不包含 ADB 明文密码**：`references/adb-credentials.md` 只记录型号、密码门状态与免密 root 做法，个人明文密码保存在本机私有笔记；仓库转私有后才会补入明文。
- 不刷写、不擦除原厂分区，只使用 `/userdisk` 等用户数据区和已有启动钩子；改动前先备份并保留恢复路径。
- 功能以真机为准：进程状态 + 日志关键行 + 实际查看截图 + 真实手指触摸反馈，缺一不算完成。
