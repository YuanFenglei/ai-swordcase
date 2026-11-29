# Context Tower (Antigravity MCP App Plugin)

2D 会话上下文积木塔可视化插件，支持在 Antigravity 侧边栏（`aux_pane`）、左侧全局导航栏（`global`）以及对话流内打开。

## 功能特性

- **自动发现本地历史会话**：读取 `CONTEXT_TOWER_BRAIN_DIR`（默认 `C:\Users\Administrator\.gemini\antigravity\brain`，自动兼容 Junction 至 `D:\Antigravity History\brain`）下的所有 `transcript.jsonl`。
- **实时监控模式**：每 2.5 秒增量轮询当前会话的 `transcript.jsonl`，对话进行时积木实时掉落堆叠。
- **CHECKPOINT 精准压缩识别**：识别 `type: "CHECKPOINT"` 压缩节点，触发旧积木散落崩塌动画并单独生成绿色摘要基座，悬停可预览官方摘要正文。
- **默认 200K 警戒阈值**：提供 `200K / 500K / 800K / 1M` 快捷切换与自定义输入，与 Gemini 4 原生 `1M` 窗口清晰区分。
- **双击打开文件**：双击画布中的本地文件积木，尝试在 Antigravity 侧边栏直接打开对应文件。

## 本地重建前端

修改 `web/` 源码后运行：

```bash
npm run build
```

重新打开 Context Tower 视图即可加载最新 `dist/app.html`，无需重启 MCP 服务。
