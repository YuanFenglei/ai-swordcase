# 异环后台日常代理工具改装方案

**[状态]**: 进行中

## 1. 目标与验收条件

- **核心目标**：基于 `MaaNTE` 改装一套可完全在后台运行（不抢占前台焦点、尽量不干扰键鼠）的《异环》（NTE）日常自动化代理工具。第一版优先保证稳定完成每日 100 活跃度及常规收菜，并在保证稳定性的前提下尽量压缩日常耗时。
- **验收条件**：
  1. 游戏窗口处于后台（可被其他窗口遮挡、不最小化）时，全程不抢占前台焦点。
  2. 日常代理主流程可端到端跑通：开 `F1` 进副本 → 后台自动战斗消耗体力 → 领取每日活跃度奖励、邮件、环期赏令。
  3. 单次日常稳定凑满 100 活跃度，且主力配队战斗连招流畅、耗时可控。
  4. 通过任务计划程序或常驻单进程解决反复弹 UAC 的问题。
- **关联工作路径与证据源**：
  - 基础工程（GUI / 框架 / 定位 / 导航）：`F:\tools\MaaNTE`（资源版本 `1.7.1`，GUI `MXU 2.1.3`）
  - 战斗与日常参考工程：`F:\tools\ok-nte`（本地版本 `v1.2.10`，`611728e`）
  - 后台能力探针与对照样本：`F:\tools\NTE-Probe`
  - 已验证独立示例（后台钓鱼）：`F:\tools\NTE-Fishing`
  - 前序探索 Codex 会话：`C:\Users\luoyuan\.codex\sessions\2026\12\17\rollout-2026-12-17T22-24-20-01a28463-c379-75e3-9932-57c310ee7281.jsonl`（线程 ID `01a28463-c379-75e3-9932-57c310ee7281`）

---

## 2. 已拍板的关键决策与原因

### 2.1 权限与 UAC 策略
- **原因**：《异环》（`HTGame`）以管理员权限（High IL）运行，受 Windows UIPI 隔离限制，普通权限进程对游戏窗口发 `PostMessage`/`SendMessage`/`SetWindowPos`/`PrintWindow` 会被系统拒绝（仅 `FramePool` 截图可读）。此前反复弹 UAC 是因为探测脚本每次执行后即退出并重新 `Start-Process -Verb RunAs`。
- **方案**：
  - **日常使用**：通过 Windows 任务计划程序创建“使用最高权限运行”的任务，由入口脚本调用 `schtasks /run /tn "<任务名>"` 实现 **0 弹窗启动**。
  - **开发与架构**：主 GUI 进程提权一次后保持常驻，所有子任务在同一管理员进程或继承令牌的子进程中执行，避免重复 UAC。

### 2.2 后台输入与截图闭环策略
- **后台截图**：采用 `MaaFramework` `FramePool`（支持游戏窗口完全被遮挡时持续刷新画面）。
- **后台键盘与战斗操作**：采用纯 `PostMessageW`（实测普攻、长按重击、E 技能、跳跃、切人、`F1`/`M`/`Esc` 全程不抢焦点、不动鼠标）。
- **后台 UI 点击与滚轮（已拍板）**：**采用方案二 —— `SetCursorPos` 极短借用 + 立即恢复（`both` 模式）**：
  - **原因**：UE/Slate 按钮命中检测会读取 `GetCursorPos()` 而非仅看窗口消息 `lParam`。`Alt + 左键` 纯窗口消息实测在大世界和 UI 下均无效；`PostMessageWithWindowPos`/窗口平移对齐方案受限于全屏/贴边/多屏异 DPI 且未遮挡时会有窗口跳动；`AnchoredTouch`（`WM_POINTER` 合成触摸）虽不移动鼠标和窗口，但在被遮挡时会短暂置顶窗口且“前往”按钮跳转行为与鼠标点击存在差异（停留在 `map` 而未出 `tp` 详情）。
  - **实现规范**：借用指针前先通过 `idle()` 等待用户鼠标静止且无物理键鼠按下，短借移动 → `PostMessage` 按下/松开或发 `WM_MOUSEWHEEL` → `finally` 立即还原原坐标（实测点击耗时约 `21~42ms`，滚轮约 `26ms`）。

### 2.3 移动、定位与坐骑策略
- **第一版主策略**：**以 `F1` / 大地图传送为主 + 末端短距步行收敛**；**暂不将“召唤坐骑/载具跑图”作为主力**，留作二期优化。
  - **原因**：异环都市立体地形（高架、隧道、护栏、动态车流与行人）复杂，2D 路点极易撞墙卡死；载具高速行驶会导致小地图缩放剧烈变化使纯视觉模板失锁；即便用游戏自带“都市智驾”，也只能停在马路边且需额外维护上下车状态机，末端仍须步行收敛。
- **实时定位方案复用**：
  - 优先复用 `MaaNTE` 内置的 `auto` 双后端（`F:\tools\MaaNTE\agent\custom\action\MapTeleport\check_teleport_required.py`）：
    1. **首选被动网络抓包解码**（`F:\tools\MaaNTE\agent\custom\action\Navi\nte_coordinate_api.py`，`API_VERSION = "1.4.0"` + `coordinate_position.py`）：旁路嗅探 UE5 上行移动包，60Hz 输出高精度 3D 坐标 `(x, y, z)` 与控制旋转（底图映射误差约 `0.22px`），依赖 `Npcap` 或管理员 `pktmon`。
    2. **降级纯视觉小地图匹配**（`F:\tools\MaaNTE\agent\custom\action\Navi\map_locator.py` + `angle_predictor.py`）：在 `11264×11264` 大地图上做 3 档缩放 `(268, 530, 660)` 模板匹配，无 Z 轴，全局搜索仅覆盖 `GLOBAL_SEARCH_REGIONS` 两个矩形区域。
  - **安全红线**：《异环》接入了腾讯 ACE 内核级驱动反作弊，**严禁读内存或 Hook 注入**。

### 2.4 第一版日常 100 活跃度编排
实测 `F1` 探索指南第 2 页（节点 `20/40/60/80/100`）已观测到的待办条目如下：
- `累计消耗180点本性像素`：**+60**
- `累计击败5个敌人`：**+20**
- `释放3次极轨攻击`：**+20**
- `任意消费1次方斯`：**+20**
- `赠送1次礼物`：**+20**
- 第 6 张卡片右侧截断（显示 `提升1...`，未完整观测）

**第一版核心编排**：
1. **主线保底**：`F1` 进体力本（40 体力/把）并纯后台自动战斗，同步拿满 **消耗 180 本性像素（+60）+ 击败 5 个敌人（+20）+ 释放 3 次极轨攻击（+20）= +100 活跃度**。
2. **收菜清理**：自动领取邮件、F1 活跃度奖励、F2 环期赏令（后续可按需扩展消费 1 次方斯、一咖舍、异象家具）。

### 2.5 战斗连招与配队策略
- **聚焦范围**：第一版不追求覆盖全图鉴约 20 名角色，**只把用户日常刷本用的 1 套主力配队（4 人）做到最快最稳**。
- **代码复用顺序**：
  1. 先拉取/核对上游最新 `BnanZ0/ok-nte` 与扩展仓库 `BnanZ0/ok-nte-char-code`（本地 `F:\tools\ok-nte` 为 `v1.2.10`，仅内置 10 名角色：`零`、`薄荷`、`九原`、`早雾`、`娜娜莉`、`浔`、`小吱`、`安魂曲`、`法帝娅`、`真红`）。
  2. 能直接复用的角色轴直接移植其 `Planner` / `CustomChar` 逻辑（适配为后台 `PostMessageW` 输入）。
  3. 未覆盖的新角色，按“异能环合满切人触发入轨/环合反应 + 卡 CD 倾泻 E/Q（极轨终结）+ 音频/闪避反击”的速刷轴补齐并实测打本耗时。

---

## 3. 阶段验证记录与原始证据

| 阶段 / 验证项目 | 结果 | 核心数据与备注 | 原始证据 |
|---|---|---|---|
| 后台战斗与大世界按键 | ✅ 通过 | `PostMessageW` 下 `W/S`/普攻/重击/E 技能/跳跃/切人/`M`/`Esc` 全部生效；1840~2322 次采样零抢焦点、零动鼠标（仅按 `M` 开图时游戏自身会居中指针，可在探测后恢复） | [results.txt](file:///F:/tools/NTE-Probe/results.txt)、[round3.txt](file:///F:/tools/NTE-Probe/round3.txt) |
| 后台 UI 点击对照 | ✅ 锁定方案二 | `both`（`SetCursorPos` 短借+恢复）借用指针 `21~37ms`；`track`（双次窗口对齐）零指针移动但有边缘/多屏局限 | [后台点击对照.csv](file:///F:/tools/NTE-Probe/后台点击对照.csv)、[finaltest.log](file:///F:/tools/NTE-Probe/finaltest.log) |
| `Alt + 左键` 与 `AnchoredTouch` 探测 | ❌ Alt 无效 / ⚠️ 触摸有差异 | 大世界及 UI 下 `Alt + PostMessage` 均未触发；`AnchoredTouch` 在 `go` 点“前往”进入 `map`（未出 `tp` 详情），且被遮挡时会短暂置顶窗口；2740 次采样全程未抢焦点 | [alt_click_probe.py](file:///F:/tools/NTE-Probe/alt_click_probe.py)、[alt_click_probe.log](file:///F:/tools/NTE-Probe/alt_click_probe.log) |
| F1 活跃度列表后台短借实测 | ✅ 通过 | `click_both` 约 `42ms`、`scroll_both` 约 `26ms`，成功开启 `F1` 并截取第 2 页活跃度任务清单 | [f1_activity_probe.py](file:///F:/tools/NTE-Probe/f1_activity_probe.py)、[f1_activity_probe.log](file:///F:/tools/NTE-Probe/f1_activity_probe.log)、[f1_02_activity.jpg](file:///F:/tools/NTE-Probe/f1_02_activity.jpg)、[f1_03_vscroll1.jpg](file:///F:/tools/NTE-Probe/f1_03_vscroll1.jpg)、[f1_04_vscroll2.jpg](file:///F:/tools/NTE-Probe/f1_04_vscroll2.jpg) |
| 后台完整小闭环原型（钓鱼） | ✅ 通过 | 连续 6 竿纯后台抛竿/提竿/控条/结算成功 | [fishing.py](file:///F:/tools/NTE-Fishing/fishing.py)、[使用说明.md](file:///F:/tools/NTE-Fishing/使用说明.md) |

---

## 4. 未解决问题与下一步

### 待用户确认
1. **日常刷本主力配队**：请确认 1~4 号位分别用哪几位角色，以及想优先刷哪类本（经验/甲硬币/材料/空幕）。
2. **180 体力与 40 体力本的差额处理**：若账号体力上限或当前体力为 `180`、每把副本固定消耗 `40`，打 4 把消耗 `160`、还差 `20` 才能拿到“消耗 180 本性像素（+60）”——需确认是打满 5 把（200 体力）、找 20 体力消耗点，还是用其他日常任务（如消费/送礼）补齐 100 活跃度。

### 下一步计划
1. 待用户报出主力配队后，对照/拉取上游最新 `BnanZ0/ok-nte` 与 `BnanZ0/ok-nte-char-code`，提取或编写该配队的速刷连招轴。
2. 在 `F:\tools\NTE-Probe` 跑通一轮 **“F1 打开探索指南 → 进本 → 后台自动战斗 → 回 F1 领活跃度奖励”** 端到端小闭环并测算耗时。
3. 基于 `F:\tools\MaaNTE` 搭建第一版独立增强工程，并配置任务计划程序免 UAC 弹窗启动。

---

## 5. 2026-12-18 蜂群全栈研发与真机验收阶段总结

- **独立新工程落地**：脱离 MaaFramework 纯 Python 自研，代码已落位 [`f:\我的\NTE-Assistant`](file:///f:/我的/NTE-Assistant)（含 FastAPI+WS 后端与 React Flow 深色三栏工作台），全仓 77 个 `.py` 文件 `py_compile` 0 错、89/89 单测通过、前端构建通过，全程严守零读内存/Hook 与零环石/方斯消耗红线。
- **核心突破**：一次性免 UAC 任务计划守护（`NTEAssistantDaemon`，`127.0.0.1:18421`）稳定在线；通过 `WM_ACTIVATE(WA_ACTIVE) + WM_SETFOCUS + WM_SETCURSOR` 根治 UE5 后台 `CommonButtonBase` 吞点击；通过 Windows `pktmon` 旁路解包实时输出 3D 坐标 `(x, y, z, yaw)`；完成 Combat Engine v2（P0 闪避反击 / P1 追怪对齐 / P2 爆发 / P3 常规）并在明音技能本「心电感应」实机 4 场全胜；纯后台经 F1「前往」绕过 F5 3D 射线拾取实机收一咖舍 `+81,061` 方斯。
- **交接与续作文档**：
  - 路线图与需求架构：[`ROADMAP.md`](file:///f:/我的/NTE-Assistant/ROADMAP.md)
  - 本阶段成果与启动指南：[`PROGRESS.md`](file:///f:/我的/NTE-Assistant/PROGRESS.md)
  - 未解决卡点与实机清单：[`BLOCKERS.md`](file:///f:/我的/NTE-Assistant/BLOCKERS.md)
