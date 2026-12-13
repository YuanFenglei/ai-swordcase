# Windows 便携版 Godot 启动排查

1. 【区分引擎和工程】若脚本在 `where godot` 后直接退出，先用编辑器的完整路径执行 `--version`，再用同一文件执行 `--path "<project.godot 所在目录>"`。本次两步均通过，随后从项目外目录运行启动脚本也打开了窗口。
2. 【定位便携版】本机的 `HKCU\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache` 保留了版本化编辑器的 `.exe.FriendlyAppName` 路径。该缓存可能为空或包含旧位置。启动器先尝试显式配置和 PATH，再对缓存候选核验文件存在与实际 `--version` 输出。
3. 【验证退出码】在 Windows PowerShell 5.1 中，将本机 Godot 的 `--version` 输出接到 `Select-Object -First 1`，读到了正确版本，退出码却是 `-1`。用 `Out-String` 读完输出后得到 `0`。运行 GUI 版时将标准输出接到 `Out-Host`，实测可等待窗口关闭，并在传入不存在的脚本时向批处理返回 `1`。

[原始排查与验证记录](../tasks/2026-12-02-Godot龙形Boss状态机试映台/process.md#修复-windows-启动入口)
