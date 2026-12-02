# 计划：亢金龙分层 AC 蓝图试映台 + 70% 动作资产与准成品 Demo 落地

## 1. 目标与边界

- **目标**：将 `projects/dragon_sandbox/` 从「单层 6 按钮资产播放器」全面升级为 **可视化分层 AC（Animator Controller）蓝图试映台 + 准成品龙形 Boss 演示 Demo**，并结合本机已有三维动作素材与非标骨骼重映射链路，一次性落地 **≥ 70% 的核心状态与过渡动作资产**（全部归属自有 94 骨骼模型 `L_龙盘旋.glb`）：
  1. **可视化分层 AC 蓝图**：3 个层级状态机（`P1 空中盘旋` / `地面压迫与破防` / `P2 狂暴下P`）；用户在蓝图画布点击同层状态节点时，按有向连线寻路并优先播放【过渡动画】再进目标状态；不支持硬切的跨阶段状态通过【层级切换器】（模拟掉血下 P / 升空落地）切换，切层时先播层级转场动画再进新层级入口状态。
  2. **70%+ 动作资产落地**：打通「三维切片摸底 → 非标骨骼 `curve` 模式重映射（自有 94 骨）→ 首尾/根位移清洗 → 少量程序化兜底」流水线，产出一套覆盖 3 层级核心状态与转场的 **11–13 段 94 骨骼 `.glb` 动作**（占全规划 15–16 槽位的 70%–85%），同时产出 **Blender 样条 IK 自动绑定脚本**供后续二次改型精修。
  3. **准成品 Demo 表现力**：参考 `kjwl.glb` 的挂点设计，在 Godot 中为 `L_龙盘旋` 补齐【头部口部 / 尾尖 / 砸地落点】功能挂点与帧事件反馈（前摇预警光效、判定窗提示、吐息/落雷/砸地占位特效、下 P 气场与轻量镜头微震，支持一键开关「演出反馈」以便纯检骨骼），并保留逐帧步进、倍速、自由相机与 `.glb` 拖放热替换（支持状态与过渡双槽位）。
- **范围边界（不做什么）**：
  - 不做玩家角色控制、输入系统、血条扣血数值战斗逻辑。
  - **严格版权与工程边界**：`tasks/2026-12-02-亢金龙动作提取/_local/网络下载/black-myth-wukong-kangjinlongfrom-the-vault/source/kjwl.glb` 及其贴图仅作本地研发学习、三维轨迹切片与重映射参考，**禁止**将其模型、贴图或原样 511 骨资产拷入 `projects/dragon_sandbox/assets/`；试映台运行模型与全部落盘动作均归属自有 94 骨 `L_龙盘旋.glb`。
  - 不修改 `projects/dragon_sandbox/assets/models/L_龙盘旋.glb` 的 94 骨骼结构与静止姿势。
  - 不擅自执行 `git commit` / `git push`。

## 2. 已核实上下文

- **目标工作区**：`f:\我的\万剑匣`
- **试映台现有代码与资产**：
  - `projects/dragon_sandbox/scenes/dragon_sandbox.tscn`：主场景，含 `DragonRoot/AnimationPlayer`、`AnimationTree`、`OrbitCamera`、`UI`。
  - `projects/dragon_sandbox/scripts/dragon_sandbox.gd`：主控脚本，当前硬编码 6 状态（`PROFILES`）并读写 `configs/state_configs.json`。
  - `projects/dragon_sandbox/scripts/playback.gd`：当前仅单层 6 节点 `AnimationNodeStateMachine`，仅靠 `xfade_time` 混合，无过渡动画节点与多层级概念。
  - `projects/dragon_sandbox/scripts/panel.gd`：当前左侧为 6 个按钮列表，无蓝图节点图与层级切换 UI。
  - `projects/dragon_sandbox/scripts/clip_loader.gd`：94 骨骼 `.glb` 运行时加载与严格校验器，**直接复用**。
  - `projects/dragon_sandbox/tools/author_clips.py`：94 骨骼程序化原型动作烘焙脚本（Python + NumPy + SciPy）。
  - `projects/dragon_sandbox/assets/anims/`：已有 6 段 94 骨骼动作（`Idle_Base.glb`、`Move_Approach.glb`、`Atk_Bite.glb`、`Atk_TailSweep.glb`、`Recovery_Pant.glb`、`Stagger_Down.glb`）。
- **本机已有动作提取与重映射资源（核心杠杆）**：
  - `tasks/2026-12-02-亢金龙动作提取/_local/网络下载/black-myth-wukong-kangjinlongfrom-the-vault/source/kjwl.glb`：源版 511 骨（主链为 `pelvis -> spine_01..10 -> neck -> head` 与 `weiba_01..22`，另含 `FX_Atk*_zadi`、`Mouth`、`LazerPt`、`CAMERA_LOCK_TAIL` 等挂点），含 7 段 24 fps 全量三维动画（`AS_LYS_KJLDragon_Atk_00.001` 16.33s、`01` 24.17s、`02` 16.67s、`06` 37.50s、`07` 32.75s、`08` 31.875s、`09` 18.33s，共 177.6 秒 / 4,270 帧）。
  - `tasks/2026-12-02-亢金龙动作提取/动作复刻指引.md`：十三招时间段与物理/法术分类对照。
  - 上游非标骨骼复用链路（只读复用其脚本思路或直接调用）：`I:\怀旧服主干\Sword3-products\trunk\项目大脑\用户\luoyuan1\临时脚本\_云裂\动作链路验证\`
    - `tools/retarget_dragon.py`：已验证的 `curve` 模式非标骨骼重映射引擎（以世界 `+Y` 防翻肚皮，支持 `--start`、`--duration`、`--loops`、`--root-scale`）。
    - `tools/analyze_objaverse.py`：长动画轨迹与速度分布扫描参考。
    - `sources/objaverse/Chinese_dragon_57s.glb`（57.5s 东方龙盘旋腾跃，CC 公开库）与 `sources/` 下 `Mesh2Motion` 蛇/龙 CC0 动作（含 `sidewinding`、`roar`、`dance` 等）。
- **已验证工程经验**：
  - `knowledge/Godot 骨骼动画热替换与选中状态验证.md`：Godot 4.7.2 / 4.6.3 手动推进 `AnimationTree`、`TimeSeek` 逐帧定位、循环末尾去重与防拖放串槽约束。
- **前置约束**：
  - 全文件 UTF-8 编码；本机 Windows 已安装 Godot 4.7.2（`godot` 在 `PATH` 中）；默认 1280×800 窗口下 3D 龙体须清晰居中无遮挡。

## 3. 有序执行步骤

### 阶段一：三维切片摸底 + 产出 ≥ 70% 自有 94 骨动作资产（含过渡动画）

1. **步骤 1.1：三维长动画切片摸底**
   - 在 `tasks/2026-12-02-Godot龙形Boss状态机试映台/_local/slice_scan/` 编写轻量扫描脚本，分析 `kjwl.glb`（7 段 / 177.6s）及 `Chinese_dragon_57s.glb`（57.5s）的主链重心高度、水平速度、头尾角速度与姿态区间，输出一份 `slice_manifest.json` 与速览摘要，精准圈定以下动作的最佳起止秒段：
     - 空中盘旋待机 / 高速游走 / 怒冲扑咬 / 高位龙摆尾 / 龙电旋横扫 / 寒龙息或悬空落雷施法 / 俯冲落地 / 拉升起飞 / 下 P 仰天咆哮。
2. **步骤 1.2：非标骨骼重映射 + 程序化补齐（目标 ≥ 12 段 94 骨 `.glb`，覆盖率 ≥ 75%）**
   - 复用或扩展 `retarget_dragon.py`（在 `projects/dragon_sandbox/tools/` 下落盘独立可复用脚本或扩展 `author_clips.py`，确保工作区内自包含），以 `curve` 模式将精选秒段重映射到 `L_龙盘旋.glb`（94 骨骼，30 fps，水平根位移按试映台比例收束避免飞出视口，循环动作做首尾平滑过渡）；对重映射效果欠佳的短过渡或破防倒地片段，用 `author_clips.py` 精调补齐。
   - **目标动作资产清单（规划 15 槽位，本轮至少高质量落地 12 段，覆盖 80%）**：
     - **P1 · 空中盘旋层（4 槽）**：
       1. `Idle_Air.glb`（空中盘旋待机，循环——优先取 `Chinese_dragon_57s` 盘旋段重映射）
       2. `Move_Approach.glb`（蛇形俯冲游走，循环——已有并保留/优化）
       3. `Atk_Bite.glb`（怒冲扑咬，单次——切片重映射或精修）
       4. `Atk_TailWhip_Air.glb`（高位龙摆尾下拍，单次——切片重映射）
     - **地面压迫 / 破防层（4 槽）**：
       5. `Idle_Ground.glb`（贴地盘踞缠斗待机，循环——复用/微调 `Idle_Base`）
       6. `Atk_TailSweep.glb`（贴地龙电旋横扫，单次——切片重映射或精修）
       7. `Recovery_Pant.glb`（低头喘息破绽窗，单次——已有并保留/优化）
       8. `Stagger_Down.glb`（破防倒地硬直与起身，单次——已有并保留/优化）
     - **P2 · 狂暴下 P 层（4 槽）**：
       9. `Idle_Enrage.glb`（雷电蓄势高频待机，循环——高幅盘身呼吸）
       10. `Atk_ComboRush.glb`（狂暴连扑/连踩，单次——切片重映射）
       11. `Atk_LightningCast.glb`（悬空落雷/寒龙息施法，单次——切片重映射）
       12. `Atk_DragonSpin.glb`（龙电旋大横扫，单次——切片重映射或与横扫区分节奏）
     - **核心过渡动画（3 槽，全部落地）**：
       13. `Trans_Takeoff.glb`（地面 → 空中盘旋：蓄力抬头拉升腾空，~1.2s）
       14. `Trans_DiveLand.glb`（空中 → 地面压迫：压头俯冲落位，~1.1s）
       15. `Trans_Phase2Roar.glb`（下 P 狂暴转场：盘身仰天咆哮蓄势，~1.8s，优先取 `roar` / 咆哮切片重映射或精调）
   - 如有个别槽位（例如个别次级法术或同层连线过渡）暂留占位，须在配置中显式标为 `status: "placeholder"` 或留空 `transition_clip`，保证已落地高质量动作占比 **≥ 70%**，且全部通过 `clip_loader.gd` 的 94 骨骼一致性校验。
3. **步骤 1.3：产出 Blender 样条 IK 自动绑定母版脚本**
   - 新增文件：`projects/dragon_sandbox/tools/setup_blender_spline_ik.py`
   - 功能：在 Blender 中导入 `L_龙盘旋.glb` 后一键运行，自动为主脊柱（`Pelvis..Head`）与长尾（`Bone36..Bone28`）生成 NURBS 曲线与 5–6 个大控制点并挂载 `Spline IK` 约束，供后续人工二次改型精修重映射粗胚使用（本轮只需脚本语法清晰、骨骼名与 `L_龙盘旋.glb` 实测一致，若本机装有 Blender 可顺手做一次 headless 语法/执行校验）。

### 阶段二：重构可视化分层 AC 蓝图架构与运行时

4. **步骤 2.1：声明式分层 AC 配置文件**
   - 新增文件：`projects/dragon_sandbox/configs/ac_blueprint.json`
   - 包含 4 个顶层字段：
     - `clips`：统一注册所有状态与过渡片段（`glb_source`、`sample_label`、`asset_status`：`retargeted` / `authored` / `placeholder`）。
     - `layers`：3 个层级状态机（`P1_Air`、`Ground_Pressure`、`P2_Enrage`），每层定义 `id`、`label`、`entry_state`、`nodes`（含 `id`、`label`、`clip_id`、`loop`、`pos`、`play_rate`、4 个帧标记、`events` 演出事件列表）与 `edges`（含 `id`、`from`、`to`、`transition_clip`、`xfade_time`、`auto_exit`）。
       - **体现真实 AC 约束**：例如在 `Ground_Pressure` 层，`Stagger_Down`（破防倒地）只能从 `Recovery_Pant`（喘息破绽）切入，**不可从 `Idle_Ground` 直接硬切**；在 `P1_Air` 层，攻击播完自动沿 `auto_exit` 回 `Idle_Air`；跨层招式（如空中态切到地面倒地）必须先切换层级。
     - `layer_transitions`：层级间转场边（`from_layer`、`to_layer`、`label`、`transition_clip`、`xfade_time`、`target_state`），分别绑定 `Trans_DiveLand`、`Trans_Takeoff`、`Trans_Phase2Roar`。
     - `presentation`：演出开关默认值（挂点特效、震屏、判定帧提示）。

5. **步骤 2.2：分层 AC 运行时内核**
   - 新增/重构：`projects/dragon_sandbox/scripts/ac_runtime.gd`（替换或升级 `playback.gd`）。
   - 核心能力：
     1. 复用 `ClipLoader` 加载全部 `clips` 到 `AnimationPlayer`，缺失外部路径自动回退内置片段并回报提示。
     2. 手动推进 `AnimationTree`（`ANIMATION_CALLBACK_MODE_PROCESS_MANUAL`），每个 `clip_id` 独立 `Clip -> TimeSeek -> TimeScale` 子图，确保 `xfade` 融合、暂停、逐帧 `seek_frame`、倍速播放无回归。
     3. **蓝图点击寻路与过渡队列**：点击同层状态节点 `target` 时，BFS 搜索当前层 `edges` 最短有向路径；**不可达则拒绝硬切并发出清晰提示**；可达则按序执行队列——边有 `transition_clip` 时先播过渡动画（运行相位 `STATE_TRANSITION`），无则按 `xfade_time` 混合进入下一节点。单次动作播完自动沿 `auto_exit` 边回流。
     4. **跨层级切换（下 P / 切层）**：查找 `layer_transitions`，有 `transition_clip` 则进入 `LAYER_TRANSITION` 先播转场动画，播完自动切换 `current_layer`、进入 `target_state` 并刷新蓝图；无则 `xfade` 切入并提示【待补层级过渡动画】。
     5. **事件触发器**：每帧检测当前播放片段的帧号穿越（`windup_end_frame`、`hitbox_start_frame`、`hitbox_end_frame`、`recovery_start_frame` 及自定义 `events`），发出信号驱动准成品 Demo 演出反馈。
     6. **编辑目标锁定**：自动回流不覆盖用户手动选中的节点/连线/层级转场，确保拖放 `.glb` 绝不串槽。

### 阶段三：交互式 AC 蓝图画布 + 准成品 Demo 演出反馈

6. **步骤 3.1：交互式【AC 蓝图画布 + 层级切换器】UI**
   - 新增/修改：`projects/dragon_sandbox/scripts/blueprint_canvas.gd`、`projects/dragon_sandbox/scripts/panel.gd`、`projects/dragon_sandbox/scripts/dragon_sandbox.gd`。
   - **顶部层级切换条**：3 个层级按钮（`P1 空中盘旋` / `地面压迫与破防` / `P2 狂暴下P`），高亮当前层，层级转场中显示「正在下P/切层：<过渡动作名>」进度条；提供快速选中当前层级转场边的入口，方便拖放替换下 P 动画。
   - **左侧紧凑【AC 蓝图画布】**（宽 310–350px，自定义 `Control` 绘制圆角状态节点、带箭头有向连线、连线过渡标签）：
     - 单击状态节点：选中该节点并立即向 AC 发起状态机切换（显示正在过渡/排队路径/不可达提示）。
     - 单击连线标签：选中该连线，右侧展示 `xfade_time` 与 `transition_clip`（支持拖入 `.glb` 直接绑定/替换过渡动画，或一键清除回纯混合）。
     - 视觉状态区分：当前激活节点亮绿、正在播放过渡的连线亮琥珀/青色、排队路径次高亮、无通路拒绝切换时节点短暂红闪提示。
   - **右侧【动作调校】面板**：随选中对象（状态节点 / 状态连线 / 层级转场）动态切换参数区，保留 `xfade_time`、`play_rate`、4 项帧标记、GLB 来源显示、拖放提示、「演出反馈开关」与「保存配置」按钮（原子写入 `configs/ac_blueprint.json`）。
   - **底部时间轴**：保留播放/暂停、上一帧/下一帧、帧滑块、帧数与当前运行态描述（如 `[P1→P2 转场] Trans_Phase2Roar · 24 / 54 帧`），时间轴下方增加彩色区间条直观标出前摇/判定/后摇窗口。

7. **步骤 3.2：准成品 Demo 挂点与轻量化演出反馈**
   - 新增：`projects/dragon_sandbox/scripts/boss_vfx.gd`（挂载于 `DragonRoot`，通过 `BoneAttachment3D` 绑定到 94 骨的 `Bip001 Head`、`Bone28` 尾尖与地面根点）。
   - 演出效果（纯 Godot 内置 `GPUParticles3D` / `MeshInstance3D` / 发光材质 + 相机轻量微震，零外部贴图依赖，可一键开关）：
     - **前摇预警**：头部/尾尖短暂金色/青色蓄力光晕。
     - **判定激活**：`hitbox_start..hitbox_end` 期间在对应挂点（口部/尾尖）亮起红色打击拖尾/光环，并在 HUD 亮起「判定生效」指示灯。
     - **法术与下 P 演出**：`Atk_LightningCast` 触发场地随机/定点落雷光柱；`Trans_Phase2Roar` 触发青紫色雷电冲击波扩散 + 轻微镜头震动 + P2 场景环境光微调（偏冷雷暴氛围，切回 P1 恢复）。

### 阶段四：端到端验收与实机截图

8. **步骤 4.1：自动化集成测试与实机视觉验收**
   - 在 `tasks/2026-12-02-Godot龙形Boss状态机试映台/_local/` 编写自动化验证脚本，在 Godot 4.7.2 下运行。
   - 截取 1280×800 实机对照图（覆盖 P1 空中层、地面破防层、P2 狂暴层、下 P 咆哮转场与特效反馈），保存至 `tasks/2026-12-02-Godot龙形Boss状态机试映台/AC分层蓝图实机对照.jpg`。
   - 更新 `tasks/2026-12-02-Godot龙形Boss状态机试映台/process.md` 写入本轮过程、产出清单与验收证据，状态停留在 `**[状态]** 待验收`。

## 4. 已知坑与禁区

- **版权边界红线**：`kjwl.glb` 仅用于提取主链运动轨迹并重映射到自有 94 骨 `L_龙盘旋.glb`，绝不把 `kjwl.glb` 或其贴图放入 `projects/dragon_sandbox/assets/`。
- **Godot 4.7.2 `AnimationTree` 手动推进**：`travel()` 后须额外 `_advance(0.0)`；`seek_frame` 前须终止混合再 `TimeSeek` + `_advance(0.0)`；循环片段排除末尾重复帧。
- **重映射防翻肚皮与飞出镜头**：重映射 511 骨或 273 骨长龙动画到 94 骨 `L_龙盘旋` 时，务必用 `curve` 模式（世界 `+Y` 为参考）并对水平根位移做合理缩放与中心归位，防止龙体翻转或飞出默认观察镜头。
- **拖放热替换防串槽**：选中状态节点或连线后，即使自动回流到待机，拖入的 `.glb` 仍必须替换用户最后选中的槽位。
- **1280×800 构图**：左侧蓝图画布 ≤ 350px、右侧面板 ≤ 240px，确保 3D 龙体居中完整可见。

## 5. 验收命令与通过口径

- 运行命令：
  ```powershell
  # 1. 运行动作资产生成/重映射管线（验证 >= 12 段 94 骨 GLB 落盘）
  python projects/dragon_sandbox/tools/author_clips.py

  # 2. 在 Godot 4.7.2 下运行 AC 分层蓝图 + 演出 + 拖放自动化集成测试
  godot --headless --path projects/dragon_sandbox --script (Resolve-Path 'tasks/2026-12-02-Godot龙形Boss状态机试映台/_local/test_ac_v2.gd').Path

  # 3. 启动真窗口实机验收 1280x800 界面与演出
  godot --path projects/dragon_sandbox --resolution 1280x800
  ```
- **通过口径**：
  1. `projects/dragon_sandbox/assets/anims/` 落地 **≥ 12 段自有 94 骨骼 `.glb`**（含至少 3 段核心过渡动画，占全规划槽位 ≥ 70%），全部通过 `ClipLoader` 骨骼一致性校验，无 `kjwl.glb` 原资产混入工程目录。
  2. `projects/dragon_sandbox/tools/setup_blender_spline_ik.py` 产出且骨骼名与 `L_龙盘旋.glb` 完全一致。
  3. 自动化测试全部通过：3 层级加载、蓝图节点点击经过渡切换、不可达状态（如 `Idle_Ground` 直点 `Stagger_Down`）拒绝硬切并提示、跨层切换（如 `P1_Air -> P2_Enrage`）播完 `Trans_Phase2Roar` 自动进入 `P2_Enrage` 入口态与蓝图、演出事件按帧触发且可开关、逐帧/倍速正常、拖放替换状态与过渡 GLB 不串槽、保存 `ac_blueprint.json` 重启复原。
  4. 1280×800 实机对照图 `AC分层蓝图实机对照.jpg` 确认蓝图清晰、3D 龙体居中无遮挡、演出光效与氛围切换可见，零 Godot 报错。

## 6. 停下问人的条件（回退/阻塞门槛）

- 遇到以下情况时**停止继续猜测**，直接汇报当前证据并等待用户 / Antigravity 拍板：
  - `kjwl.glb` 511 骨主链结构与现有 `retarget_dragon.py` 假设差异过大，经一次适配仍出现严重扭曲或翻肚皮；
  - `godot` 运行时出现版本不兼容报错，或同一验收项连续失败 2 次；
  - 出现计划未覆盖的层级/状态取舍，或蓝图布局与 3D 视口在 1280×800 下无法兼顾。
