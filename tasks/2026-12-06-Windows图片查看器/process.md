归属：projects/图片查看器
本轮范围：新建 Windows 图片查看器项目，实现鼠标拖拽、滚轮上下滑动看图、缩放及连续长卷浏览功能并完成构建与测试验证。

1. **[状态]** 进行中
2. **[决策-1]** 选用 .NET 10 WPF (`net10.0-windows`) 原生桌面方案，零外部依赖，支持拖入文件/文件夹、左键拖拽平移、滚轮上下滑动（支持切换“上下滑动 / 缩放 / 切图”三种模式，`Ctrl+滚轮` 恒定以鼠标为中心缩放）、单图模式与连续长卷模式。
3. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 16/16 单元测试全部通过（自然排序、视口适配、拖拽平移边界钳制、定点缩放、目录/单图扫描）。
4. **[状态]** 待验收
5. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 或 `ImageViewer.exe` 实测界面拖拽与滚轮手感。
6. **[状态]** 进行中
7. **[纠偏][决策-2]** 用户明确“上下滑动”指滚轮直接切换上/下一张，一次性看完当前文件夹全部图片且不跨文件夹；将默认滚轮行为改为“切换上/下张”，并改为到首/尾张停止（不循环回绕）且在状态栏提示“已是第一张 / 已看完本文件夹全部 N 张图片”。（注：沙箱内 `.git/objects` 只读，跳过 `task_draft.py` 草稿留档）
8. **[验收]** 已完成 [MainWindow.xaml](../../projects/图片查看器/src/ImageViewer/MainWindow.xaml)、[MainWindow.xaml.cs](../../projects/图片查看器/src/ImageViewer/MainWindow.xaml.cs) 与 [canon.md](../../projects/图片查看器/canon.md) 修改；`ImageViewer.Tests` 16/16 单元测试通过。
9. **[风险]** `ImageViewer.exe`（PID 54536）当前正在运行并锁定了 `bin/Release/net10.0-windows/ImageViewer.exe`，导致 Release 主程序覆盖复制失败（MSB3027/MSB3021）。
10. **[下一步]** 请用户关闭正在运行的 `ImageViewer.exe` 后重新编译生成新版可执行文件。
11. **[验收]** 用户关闭旧进程后重新执行 Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 16/16 单元测试通过。
12. **[状态]** 待验收
13. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 实测默认滚轮上下切图看完当前文件夹全部图片且不跨文件夹的效果。
14. **[状态]** 进行中
15. **[决策-3]** 按用户新需求重构为【连续拼接画廊】：支持竖铺与横铺、按索引维持 10 张滑动窗口按需装卸、底部增加快速拖拽进度条与滚动条，并通过“拖拽期挂起加载 + 130ms 防抖 + 取消旧解码 + 2 张滞回缓冲 + 2 并发限流”解决反复快速拖拽导致图片反复装卸的问题。
16. **[验收]** `ImageViewer.csproj` Release 编译通过（0 警告 0 错误）；`ImageViewer.Tests` 33/33 单元测试全部通过（含 10 张滑动窗口范围、滞回防抖、大跨度跳跃卸载、`BeginScrub`/`EndScrub` 快速拖拽抑制与累计偏移二分定位）。
17. **[状态]** 待验收
18. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 实测竖铺/横铺连续拼接、滚动条与快速进度条拖拽及 10 张滑动窗口效果。
19. **[状态]** 进行中
20. **[决策-4]** 新增最近目录记录与可展开/缩起左侧边栏：通过 `RecentFolderStore` 将已打开目录纯路径列表持久化至 `%LocalAppData%\ImageViewer\recent_folders.json`（仅存路径字符串数组，去重且最多 30 条），支持点击直达、单项移除、清空及 `Ctrl+B` / 按钮展开缩起。
21. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 40/40 单元测试全部通过（含 `RecentFolderStore` 纯路径 JSON 持久化、大小写去重置顶、上限裁剪、删除清空与损坏文件容错）。
22. **[状态]** 待验收
23. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 实测左侧最近目录记录的持久化和展开/缩起效果。
24. **[状态]** 进行中
25. **[决策-5]** 新增最近目录按路径 `\` 自动整理（`RecentPathTreeBuilder`）：仅基于已打开过的目录路径在内存中按 `\` 分层并压缩未分叉未打开祖先路径（不扫描磁盘、不把未打开的根目录树搬进来），默认以树形视图展示且可切换回 `按时间` 列表。
26. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 48/48 单元测试全部通过（含 `RecentPathTreeBuilder` 单路径压缩、共同前缀分组、自然排序、父子同开与大小写去重）。
27. **[状态]** 待验收
28. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 实测打开多个目录后左侧自动按 `\` 整理展示与切换效果。
29. **[状态]** 进行中
30. **[决策-6]** 新增按格式 Windows 打开方式与默认应用注册：核心规范放 `FileAssociationSpec`，注册表写入放 `WindowsFileAssociation`（仅写入 HKCU，不伪造受保护的 `UserChoice` 哈希），并提供应用内 `系统关联` 设置弹窗、`--register`/`--unregister` 参数及 `注册WebP打开方式.bat` / `取消打开方式注册.bat`；同时在 `LoadFromPaths` 中补充 `UpdateLayout()` 确保双击文件启动时稳定滚动到目标图片并自动保存其目录路径。
31. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 54/54 单元测试全部通过（含新增 `FileAssociationSpec` 扩展名规范化、ProgID 与命令拼接测试）。
32. **[状态]** 待验收
33. **[下一步]** 请用户双击运行 `projects/图片查看器/注册WebP打开方式.bat`（或在应用内点 `系统关联`），并在 Windows 打开方式/默认应用里将 `.webp` 选为本应用一次即可双击默认启动。
34. **[状态]** 进行中
35. **[根因]** 1) 三个 `.bat` 脚本此前写入为 Unix LF (`\n`) 而非 Windows CRLF (`\r\n`)，且注册动作未实际落库（`HKCU\Software\WanjianImageViewer`、`WanjianImageViewer.webp`、`Applications\ImageViewer.exe` 均不存在）；2) `WindowsFileAssociation.cs` 此前只写了 `HKCU\Software\Classes\.webp\OpenWithProgids`，未同步写入资源管理器实际读取的 `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.webp\OpenWithProgids`（`RegistryValueKind.None`）。
36. **[验收]** 已重写全部 `.bat` 为 CRLF 并修复 `WindowsFileAssociation.cs`；Release 构建通过（0 警告 0 错误）、54/54 单元测试通过；已直接执行 `ImageViewer.exe --register .webp --silent`（退出码 `0`）并实测确认 `HKCU:\Software\Classes\WanjianImageViewer.webp\shell\open\command`、`HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.webp\OpenWithProgids`（含 `WanjianImageViewer.webp`）、`HKCU:\Software\RegisteredApplications`（含 `WanjianImageViewer`）及 `HKCU:\Software\Classes\Applications\ImageViewer.exe\shell\open\command` 全部已写入生效。
37. **[状态]** 待验收
38. **[下一步]** 请用户直接在任意 `.webp` 文件上右键 `打开方式 -> 选择其他应用`，选择「图片查看器」并点「始终」即可双击默认启动。
39. **[状态]** 进行中
40. **[决策-7]** 新增查看器内目录别名重命名功能：新增独立存储 `FolderAliasStore`（`%LocalAppData%\ImageViewer\folder_aliases.json`）与 `recent_folders.json` 完全分离，绝不修改磁盘真实目录名；在 `RecentPathTreeBuilder` 压缩阶段对别名节点保留别名而不拼接祖先前缀；并在 `按路径` / `按时间` 侧边栏项内增加 `✎` 按钮及右键菜单（`重命名（设置别名）` / `恢复原名`）与 `RenameAliasWindow` 弹窗。
41. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 62/62 单元测试全部通过（含 `FolderAliasStore` 独立存储、`RecentFolderStore` 纯路径隔离验证、`RecentPathTreeBuilder` 叶子/分组/单链压缩别名渲染、空白恢复原名与异常 JSON 容错）。
42. **[状态]** 待验收
43. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 实测侧边栏目录 `✎` 重命名别名、路径分离存储及恢复原名效果。
44. **[状态]** 进行中
45. **[决策-8]** 新增零解压只读 `.zip`/`.cbz` 图包能力（`ZipImageSession`）：≤256MB 压缩包一次性整包读入内存（不锁文件、不落盘）、>256MB 自动走共享只读流，过滤 `__MACOSX`/目录/非图片项并按自然顺序排列，像素解码继续复用 10 张滑动窗口与防抖调度；同步补齐单图加载失败标记 `IsLoadFailed`（占位提示切换为“文件已移动、加密或无法加载”，避免反复重试读盘）。
46. **[验收]** `ImageViewer.csproj` Release 构建成功（0 错误，前置 9 次重试 `MSB3026` 因用户关闭旧进程于第 9 次后成功覆盖 `ImageViewer.exe`/`ImageViewer.dll`/`ImageViewer.Core.dll`）；`ImageViewer.Tests` 75/75 单元测试全部通过（含新增 13 项 `ZipImageSession` 内存整包加载、零落盘校验、`__MACOSX`/文本过滤、自然排序、超阈值流模式回退、损坏/空包容错及树别名整合测试）。
47. **[状态]** 待验收
48. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 并拖入或打开 `.zip`/`.cbz` 图包实测零解压连续看图体验。
49. **[状态]** 进行中
50. **[根因][决策-9]** 用户反映选择 `F:\video\漫画\qita` 目录时提示未检测到图片；实测该目录内无散图而存放了 11 个 `.zip` 图包（其中 `凌薇 -4.zip` 含 335 张标准 `.jpg` 且 WPF 解码正常）。原因是此前“打开文件夹”仅扫描散图未扫描目录内 `.zip`/`.cbz`。现新增 `ImageFileScanner.EnumerateDirectoryArchives` 与 `RecentFolderStore.RecordMany`（默认上限扩至 200 条），当所选目录无散图但含 `.zip`/`.cbz` 时自动将其全部记录到左侧列表并立即打开首个图包；保持 `.jpg`/`.png` 系统默认打开方式完全不变。
51. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 77/77 单元测试全部通过（含新增 `EnumerateDirectoryArchives` 与 `RecordMany` 测试）。
52. **[状态]** 待验收
53. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 重新选择或拖入 `F:\video\漫画\qita` 目录，实测自动列出 11 个 `.zip` 图包并直接打开首包浏览的效果。
54. **[状态]** 进行中
55. **[决策-10]** 新增同时打开多个图包、文件夹与图片的支持：新建 `OpenBatchResolver` 统一解析混合多目标（各文件夹与图包分组顺序拼接、按总大小 256MB 预算决定内存/流模式、坏包跳过并提示、全量路径记入左侧列表）；`OpenFolderDialog` 开启 `Multiselect = true`，`GalleryImageItem` 支持按条绑定独立 `ArchiveSession` 与来源标签，外部多选拖拽到 `.exe`（`startupArgs`）或窗口内均可直接合并加载。
56. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 82/82 单元测试全部通过（含新增 5 项 `OpenBatchResolver` 多图包独立会话、多文件夹分组不交叉、混合异常包跳过、超 256MB 预算自动流模式回退与多散图测试）。
57. **[状态]** 待验收
58. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 或在外部多选多个 `.zip`/文件夹/图片直接拖入窗口或 `.exe` 上实测合并浏览效果。
59. **[状态]** 进行中
60. **[纠偏][决策-11]** 用户纠偏多选语义：多选多个图包/文件夹/图片时**不合并拼接内容**，而是将所有有效目标的路径全部收录进左侧列表，并按传入/选中顺序**只打开最先选中的那个有效目标**（图包则加载该图包、图片则加载其目录并定位到该图）。已重构 `OpenBatchResolver` 与 `MainWindow.xaml.cs` 严格保留输入顺序、仅打开首项、其余全部入侧栏列表。
61. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 82/82 单元测试全部通过（含更新后 `OpenBatchResolver` 5 项测试：多图包仅开首包+全入侧栏、多文件夹仅开首文件夹+全入侧栏、混合首项散图直达定位+全入侧栏、首包损坏自动回退次项、多散图直达首张）。
62. **[状态]** 待验收
63. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 或在外部多选多个 `.zip`/文件夹/图片拖入窗口或 `.exe`，实测全部收录左侧列表且仅打开首项的交互效果。
64. **[状态]** 进行中
65. **[决策-12]** 新增两项改进：1) 启动自动校验左侧列表（`RecentFolderStore.PruneMissing`）与孤立别名（`FolderAliasStore.PruneMissing`），仍在原位置的目录与 `.zip`/`.cbz` 保留，已移动或删除的自动清理持久化（仅在有移除项时写盘）；2) 在侧边栏与主画廊之间新增 `GridSplitter` 分割条，悬停显示左右拉伸光标 `SizeWE` 并支持左键按住拖拽调整目录栏宽度，折叠或全屏后自动记忆恢复并在窗口缩小时保护画廊最小宽度。
66. **[验收]** `ImageViewer.csproj` Release 构建通过（0 警告 0 错误）；`ImageViewer.Tests` 85/85 单元测试全部通过（含新增 3 项启动失效路径清理与孤立别名清理测试、无失效路径时不覆写磁盘验证）。
67. **[状态]** 待验收
68. **[下一步]** 请用户双击运行 `projects/图片查看器/启动看图器.bat` 实测两项能力：1) 移动或删除某已记录目录/图包后重启查看器自动清理；2) 鼠标悬停侧边栏与画布边界变为左右拉伸光标并左键拖拽调整目录栏宽度。

## 已改范围
- [projects/图片查看器/canon.md](../../projects/图片查看器/canon.md)
- [projects/图片查看器/NuGet.Config](../../projects/图片查看器/NuGet.Config)
- [projects/图片查看器/启动看图器.bat](../../projects/图片查看器/启动看图器.bat)
- [projects/图片查看器/注册WebP打开方式.bat](../../projects/图片查看器/注册WebP打开方式.bat)
- [projects/图片查看器/取消打开方式注册.bat](../../projects/图片查看器/取消打开方式注册.bat)
- [projects/图片查看器/src/ImageViewer.Core/ImageViewer.Core.csproj](../../projects/图片查看器/src/ImageViewer.Core/ImageViewer.Core.csproj)
- [projects/图片查看器/src/ImageViewer.Core/NaturalStringComparer.cs](../../projects/图片查看器/src/ImageViewer.Core/NaturalStringComparer.cs)
- [projects/图片查看器/src/ImageViewer.Core/ImageFileScanner.cs](../../projects/图片查看器/src/ImageViewer.Core/ImageFileScanner.cs)
- [projects/图片查看器/src/ImageViewer.Core/ViewportTransform.cs](../../projects/图片查看器/src/ImageViewer.Core/ViewportTransform.cs)
- [projects/图片查看器/src/ImageViewer.Core/SlidingWindowPolicy.cs](../../projects/图片查看器/src/ImageViewer.Core/SlidingWindowPolicy.cs)
- [projects/图片查看器/src/ImageViewer.Core/WindowLoadScheduler.cs](../../projects/图片查看器/src/ImageViewer.Core/WindowLoadScheduler.cs)
- [projects/图片查看器/src/ImageViewer.Core/GalleryLayoutCalculator.cs](../../projects/图片查看器/src/ImageViewer.Core/GalleryLayoutCalculator.cs)
- [projects/图片查看器/src/ImageViewer.Core/RecentFolderStore.cs](../../projects/图片查看器/src/ImageViewer.Core/RecentFolderStore.cs)
- [projects/图片查看器/src/ImageViewer.Core/RecentPathTreeBuilder.cs](../../projects/图片查看器/src/ImageViewer.Core/RecentPathTreeBuilder.cs)
- [projects/图片查看器/src/ImageViewer.Core/FileAssociationSpec.cs](../../projects/图片查看器/src/ImageViewer.Core/FileAssociationSpec.cs)
- [projects/图片查看器/src/ImageViewer.Core/FolderAliasStore.cs](../../projects/图片查看器/src/ImageViewer.Core/FolderAliasStore.cs)
- [projects/图片查看器/src/ImageViewer.Core/ZipImageSession.cs](../../projects/图片查看器/src/ImageViewer.Core/ZipImageSession.cs)
- [projects/图片查看器/src/ImageViewer.Core/OpenBatchResolver.cs](../../projects/图片查看器/src/ImageViewer.Core/OpenBatchResolver.cs)
- [projects/图片查看器/src/ImageViewer/ImageViewer.csproj](../../projects/图片查看器/src/ImageViewer/ImageViewer.csproj)
- [projects/图片查看器/src/ImageViewer/App.xaml](../../projects/图片查看器/src/ImageViewer/App.xaml)
- [projects/图片查看器/src/ImageViewer/App.xaml.cs](../../projects/图片查看器/src/ImageViewer/App.xaml.cs)
- [projects/图片查看器/src/ImageViewer/MainWindow.xaml](../../projects/图片查看器/src/ImageViewer/MainWindow.xaml)
- [projects/图片查看器/src/ImageViewer/MainWindow.xaml.cs](../../projects/图片查看器/src/ImageViewer/MainWindow.xaml.cs)
- [projects/图片查看器/src/ImageViewer/WindowsFileAssociation.cs](../../projects/图片查看器/src/ImageViewer/WindowsFileAssociation.cs)
- [projects/图片查看器/src/ImageViewer/FileAssociationWindow.xaml](../../projects/图片查看器/src/ImageViewer/FileAssociationWindow.xaml)
- [projects/图片查看器/src/ImageViewer/FileAssociationWindow.xaml.cs](../../projects/图片查看器/src/ImageViewer/FileAssociationWindow.xaml.cs)
- [projects/图片查看器/src/ImageViewer/RenameAliasWindow.xaml](../../projects/图片查看器/src/ImageViewer/RenameAliasWindow.xaml)
- [projects/图片查看器/src/ImageViewer/RenameAliasWindow.xaml.cs](../../projects/图片查看器/src/ImageViewer/RenameAliasWindow.xaml.cs)
- [projects/图片查看器/tests/ImageViewer.Tests/ImageViewer.Tests.csproj](../../projects/图片查看器/tests/ImageViewer.Tests/ImageViewer.Tests.csproj)
- [projects/图片查看器/tests/ImageViewer.Tests/Program.cs](../../projects/图片查看器/tests/ImageViewer.Tests/Program.cs)

69. 2026-12-09 沿用本任务检查直接打开 ZIP 后关闭主窗口。启动脚本指向的 Release EXE 分别打开 2,994 字节和 269,487,124 字节的 ZIP，各含 10 张 2048×2048 PNG。每包在窗口刚出现、标题显示图片后各关闭两轮。
70. **[验收]** 8/8 次正常关窗后进程以 0 退出，关闭请求至退出耗时 41–257 毫秒，每次均可立即独占打开原文件。已加载时大包两次均阻止独占打开，小包两次均允许。测试结束复查无 ImageViewer 进程。
71. **[风险]** OnClosed 同步释放已接管的 ZIP，读取条目与 Dispose 共用同一把锁。后台开包结果可能在关闭时仍未交回窗口，且取消调度后未等待正在解码的任务就处置了信号量。实测验证正常进程退出，未证明所有在途任务在 OnClosed 返回前收尾，也未实测上述竞态触发异常。本轮仅检查，原交互验收继续待用户复核。

## 已改范围

- [本次检查记录](process.md)
- [关窗验证脚本](_local/check-zip-close.ps1)
- [Windows 桌面程序关窗后的文件占用验证](../../knowledge/Windows桌面程序关窗后的文件占用验证.md)

72. **[状态]** 进行中
73. **[决策-13]** 正常关窗时停止接单、取消排队加载，等待已经启动的开包和解码任务，再释放资源并关闭窗口。修改前核心基线 85/85 通过。
74. **[验收]** 新建两个受控解码任务后关闭，旧实现未等待已被替换的任务，新增回归如期报错。改为跟踪所有在途调度，正常关窗异步等待它们与各打开批次结束，释放迟到的 ZIP 和当前 ZIP，清空位图引用后关闭。Release 构建 0 警告、0 错误，核心回归 87/87。
75. **[验收]** 最终一轮 Release EXE 外部关窗 8/8 以 0 退出，47–315 毫秒，均能立即独占打开样本。WPF 进程内另测两个时机，均重复发起关闭：已解码出图，以及工作线程持有大包句柄但 UI 尚未接收结果。两例均在 Closed 事件内成功独占打开 ZIP、确认画廊为空；已显示的位图引用也已清空。
76. **[状态]** 待验收

## 已改范围

- [主窗口的关闭与打开批次管理](../../projects/图片查看器/src/ImageViewer/MainWindow.xaml.cs)
- [解码队列取消与等待](../../projects/图片查看器/src/ImageViewer.Core/WindowLoadScheduler.cs)
- [打开批次取消检查](../../projects/图片查看器/src/ImageViewer.Core/OpenBatchResolver.cs)
- [核心回归](../../projects/图片查看器/tests/ImageViewer.Tests/Program.cs)、[Release 验证脚本](_local/check-zip-close.ps1)、[进程内验证程序](_local/close-probe/Program.cs)及[工程](_local/close-probe/CloseProbe.csproj)
- [项目约定](../../projects/图片查看器/canon.md)、[文件占用验证方法](../../knowledge/Windows桌面程序关窗后的文件占用验证.md)
