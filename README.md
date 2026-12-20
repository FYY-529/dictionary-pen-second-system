# 词典笔第二系统 Skill

可移植的 AI Agent Skill：为词典笔构建“不破坏原系统”的 Alpine 第二系统，完成 DRM 显示、触摸映射、自绘 UI、QQ / 语音输入适配，并排查黑屏、触摸失效、闪屏、重复扫码等问题。

## 目录结构

- `SKILL.md`：主工作流与硬性约束
- `references/device-profile.md`：设备档案与实测参数模板
- `references/qq-voice.md`：QQ 与语音输入适配细节
- `references/troubleshooting.md`：现场诊断与恢复手册
- `references/visual-demos.md`：演示配图规范（可选）

## 安装

将本仓库目录放入你的 AI Agent 的 skills 目录，确保 `SKILL.md` 位于该 Skill 的根目录。

例如：

```text
<你的 skills 目录>/dictionary-pen-second-system/
├── SKILL.md
└── references/
```

## 使用

直接让 Agent 读取 `SKILL.md`，并按其中的阶段 0–5 执行即可。该 Skill 面向任意具备文件读写、shell 与 ADB 能力的 AI Agent，不依赖特定平台的工具名。

## 说明

- 不包含任何 API 密钥、语音服务配置或账号凭证。
- 语音识别服务需由用户在设备本地自行配置。
- 操作前请先完整阅读 `SKILL.md` 的硬性约束；不要刷写原厂分区，并保留备份与恢复路径。
