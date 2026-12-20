# 工具目录

本目录收敛仓库常用工具与快捷入口，原工程与插件保持各自原位不变。

| 入口 | 用途 | 指向位置 |
| --- | --- | --- |
| [启动图片查看器.bat](启动图片查看器.bat) | 双击启动图片查看器，或直接将图片 / 文件夹 / `.zip` 拖到脚本上打开 | [projects/图片查看器](../projects/图片查看器/canon.md) |
| [万剑匣工作台入口.bat](万剑匣工作台入口.bat) | 菜单入口：一键安装/刷新 Codex 插件、重建插件产物、查看工作台打开说明 | [功能/万剑匣工作台](../功能/万剑匣工作台/README.md) / [.agents/plugins/wanjian-workbench](../.agents/plugins/wanjian-workbench/plugin.json) |
| [task_draft.py](task_draft.py) | 任务草稿留档与回退工具（`python 工具/task_draft.py save <task目录> "<说明>"`） | 本目录 |

## 快捷提示

1. **图片查看器系统关联**：如需重新注册或取消 `.webp` 打开方式，可使用 [注册WebP打开方式.bat](../projects/图片查看器/注册WebP打开方式.bat) / [取消打开方式注册.bat](../projects/图片查看器/取消打开方式注册.bat)，或在查看器内点「系统关联」。
2. **万剑匣工作台唤起**：
    1. **Antigravity**：插件已随仓库零配置挂载，在聊天中直接说「打开万剑匣工作台」或点侧栏插件面板。
    2. **Codex**：首次或移动仓库后运行 `万剑匣工作台入口.bat` 选 `1` 安装/刷新，然后在本地 Codex 聊天输入「打开万剑匣工作台」。
