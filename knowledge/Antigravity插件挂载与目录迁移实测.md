# Antigravity 本地全局插件挂载与 Windows 目录迁移实测

## 同一份 MCP App 接入本地 Codex

在 Windows 的 Codex CLI 0.170.0 上，插件列表显示已启用后，还需用新会话的 `mcpServerStatus/list` 检查工具是否注册。本次首次安装时列表显示已启用，但新会话没有对应服务。改用 `.codex-plugin/plugin.json` 显式引用 `./.mcp.json` 后，新会话发现 7 个工具，并通过 `mcpServer/tool/call` 和 `mcpServer/resource/read` 读到仓库数据和界面 HTML。对于从服务文件位置推导仓库根的插件，可以在本机安装时生成连接配置，直接指向原仓库里的服务，避免把插件安装缓存识别成工作目录。见[本次实测](../tasks/2026-11-30-万剑匣工作台Codex兼容/process.md)。

验证 Codex 侧面板时，应分别查看空白新标签页的快捷方式列表和聊天中的应用卡片。本次桌面实测中，前者未列出万剑匣，后者提供【在标签页中打开应用】。点击后右侧出现工作台标签及仓库内容。见[桌面验收记录](../tasks/2026-11-30-万剑匣工作台Codex兼容/process.md)。

> 来源记录：[会话 c19c1411](conversation://c19c1411-9f7f-4394-8f2f-7f2ea87ba6af)（Windows 11 + Antigravity 2.0 / `agy` CLI）

## 1. 本地仓库插件全局挂载（双端兼容方案）

- **前提**：仓库内插件（如 `.agents/plugins/wanjian-workbench`）依赖 `server.cjs` 的 `__dirname` 向上相对推导仓库根 `REPO_ROOT`，不能直接文件拷贝到 `~/.gemini/config/plugins/`（拷贝后相对路径脱离仓库根即失效）。
- **实测踩坑（失效条件）**：
    - 仅在 `~/.gemini/config/plugins/<name>` 建立 NTFS 目录联接（`mklink /J`）时，`agy plugin list` 与 Node.js `realpath` 均可正常识别，但后台 Go 语言服务 `language_server.exe` 的 `GetAllPlugins` 扫描插件父目录时跳过 Windows Reparse Point 子项，导致全局视图不加载该插件。
- **有效做法**：
    1. 在 `~/.gemini/config/plugins.json` 声明仓库插件父目录（`entries: [{ "path": "F:/.../万剑匣/.agents/plugins" }]`），使 `language_server.exe` 直接扫描真实子目录并注册为 `CUSTOMIZATION_SCOPE_USER_GLOBAL`。
    2. 同时保留 `~/.gemini/config/plugins/wanjian-workbench` 目录联接，使 `agy plugin list / validate` CLI 管理命令一致可见，且同工作区打开时自动按路径去重不冲突。

## 2. Windows C 盘反重力目录落盘与联接注意项

- **硬链接去重**：`%LOCALAPPDATA%\agy\bin\agy.exe` 与 `~/.gemini/bin/agy.exe` 默认为同一文件的 NTFS 硬链接（约 228 MB）；跨盘迁移至目标盘后需重新建立同盘 `HardLink`，否则目标盘占用翻倍，且 C 盘须两端均迁出后才会真正释放空间。
- **区分同名无关目录**：`%APPDATA%\gemini` 为 Google Gemini 桌面端快捷键/窗口配置目录，不属于 Antigravity，迁移时勿误动。
- **PowerShell 5.1 联接清理红线**：Windows PowerShell 5.1 的 `Remove-Item -Recurse` 存在穿透 Junction 风险；移除目录联接本身必须使用 `cmd.exe /c rmdir "<联接路径>"`。
