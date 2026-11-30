# Antigravity 代理启动快捷方式

1. **归属**：无，属本机 Windows 桌面工具。
2. **本轮范围**：为 Antigravity 配置独立的代理启动快捷方式。

## 过程记录

1. 桌面新增 `Antigravity（代理启动）.lnk`，目标为本机 `%LOCALAPPDATA%\Antigravity-Launcher\launch-with-proxy.cmd`。
2. **[验收]** 回读快捷方式并核对 EXE 与启动参数。用脚本中的变量访问 gstatic，实测对端端口 17890，CONNECT 200，HTTP 204。
3. **[风险]** 当时未验证应用内登录与对话。
4. **[下一步]** 使用代理版快捷方式前先完全退出已有 Antigravity 实例。
5. **[状态]** 已完成

## 已改范围

- [任务记录](process.md)
