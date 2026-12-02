# 计划：亢金龙 AC 全套过渡动画补齐 + 双视频 0.1s 精切与 Blender 可细分资产交付（v3）

## 1. 目标与边界

- **核心定位**：制作人明确表示 **「不想调参数，只想做动作」**。本轮所有工作聚焦在 **【做出丰富、连贯、肉眼可辨的真实过渡动画】** 以及 **【可直接在 Blender 中细分润色的样条 IK 工程】**，把当前试映台从「17/18 同层连线为空、跨层用程序化正倒放凑数」升级为 **【核心状态切换几乎全程有真实过渡动画、起止姿态自然桥接、无需调参即可直接预演动作】** 的准成品 Demo。
- **技术路线结论（已评估定案）**：
  - **不走**「提示词 → Tripo3D / 视频 AI → Blender」路线：Tripo3D 不支持按文本给自有 94 骨无翼东方龙生成自定义过渡动作；视频 AI 只是把 B 站 1080p 真游戏实机重新画成更容易畸变的 2D 视频，仍无法直出 3D 骨骼。
  - **采用「双视频 0.1s 定向精切 + 结构化动作规格单 → 本机 240s 三维龙库精准重映射为主 + Blender 样条 IK 预摆兜底 + 首尾姿态桥接」双通道**：
    1. 用两个 B 站真游戏视频按 **0.1 秒（10 fps）** 精切出全部 13 个目标过渡窗口的高清连帧条，摸清真实力学与发力节拍；
    2. **通道 A（优先）**：对照规格单，从本机已有 240+ 秒三维龙库（`kjwl.glb` 177.6s + `Chinese_dragon_57s.glb` 57.5s + `Mesh2Motion` 蛇/龙 CC0 库）按 0.1s 精度检索真正匹配的起手/收招/升空/俯冲/咆哮段，经 `curve` 模式重映射到自有 94 骨 `L_龙盘旋.glb`（**彻底废除跨层正倒放程序化曲线**）；
    3. **通道 B（兜底）**：三维库缺失的特殊过渡（如受创踉跄、撑地甩头起身），由规格单给出 5–7 个关键帧控制点，通过本机 **Blender 5.3.0 + `setup_blender_spline_ik.py`** 自动为 6 脊柱 Hook + 6 尾 Hook 打关键帧并烘焙为 94 骨 `.glb`，**同步落盘 `.blend` 精修工程**，供后续打开 Blender 直接细分；
    4. **附赠动作描述文本**：在规格单中顺带沉淀每段过渡的中英文运动描述，留作日后若尝试外部 AI 工具时的复用参考，但本轮主产线不依赖外部 AI 生成。
- **范围边界（不做什么）**：
  - 不新增复杂的参数微调控件（相反，右侧调参面板默认折叠/精简，让界面聚焦蓝图与 3D 动作预览）。
  - **严格版权红线**：两个 B 站参考视频、`kjwl.glb` 仅存放在 `tasks/.../_local/` 做研发分析与轨迹重映射源，**绝不**将 `kjwl.glb` 模型/贴图或视频帧拷入 `projects/dragon_sandbox/assets/`；所有落盘动作均归属自有 94 骨 `L_龙盘旋.glb`。
  - 不修改 `L_龙盘旋.glb` 骨架与静止姿势；不擅自 `git commit` / `git push`。

## 2. 已核实上下文

- **目标工作区**：`f:\我的\万剑匣`
- **双视频参考源**：
  - 视频 1（已有本地 1080p/30fps）：`tasks/2026-12-02-亢金龙动作提取/_local/参考视频.mp4`（`BV1SZWCe4EQH`，237s，13 招逐招拆解，适合看同层起手/收招/破防）。
  - 视频 2（本轮通过 `yt-dlp` 下载至 `_local/` 只读分析）：`https://www.bilibili.com/video/BV1nwWLecESR/`（实测标题：`妖王亢金龙BOSS战过场动画和片尾CG...`，456.9s，含完整实战连招衔接、高空盘旋俯冲与下 P 过场特写）。
- **本机可用工具与素材**：
  - `yt-dlp`（已在 `PATH`）、Python `imageio_ffmpeg.get_ffmpeg_exe()`、`cv2`、`PIL`、`numpy`、`scipy`。
  - Blender 5.3.0（上一轮已验证可 headless 运行 `projects/dragon_sandbox/tools/setup_blender_spline_ik.py`）。
  - Godot 4.7.2（`godot` 在 `PATH` 中）。
  - 三维动作库：`tasks/2026-12-02-亢金龙动作提取/_local/网络下载/black-myth-wukong-kangjinlongfrom-the-vault/source/kjwl.glb`（7 段 / 177.6s）、`Chinese_dragon_57s.glb`（57.5s）及 `I:\怀旧服主干\Sword3-products\trunk\项目大脑\用户\luoyuan1\临时脚本\_云裂\动作链路验证\sources\` 下 `Mesh2Motion` 蛇/龙 CC0 资产（含 `roar` 等）。
- **现有试映台痛点（已实测定位）**：
  - `projects/dragon_sandbox/configs/ac_blueprint.json`：18 条同层边中 **17 条 `transition_clip` 为空**（仅 `P1_Air_0_2` 绑了 0.6s 的 `Trans_Coil`）。
  - `projects/dragon_sandbox/tools/bake_blueprint.py`：跨层 3 段过渡未采用三维切片，反而用程序化曲线，且 `Trans_DiveLand` 直接是 `Trans_Takeoff` 倒放；重映射攻击片段首尾强用 `0→1→0` 包络拉回 `neutral`，造成与过渡衔接断节。
  - `projects/dragon_sandbox/scripts/blueprint_canvas.gd`：连线只显示编号 `1..6`，无法一眼区分「有过渡动画 / 纯混合」。

## 3. 有序执行分计划

### 分计划 1：双视频 0.1s 定向精切 + 全量三维库过渡扫描与规格单
- **输出目录**：`tasks/2026-12-02-Godot龙形Boss状态机试映台/_local/transition_ref/`
- **步骤 1.1（获取视频 2 并粗扫定位）**：
  - 用 `yt-dlp` 下载 `BV1nwWLecESR`（优先 1080p mp4）至 `_local/transition_ref/bv2_bossfight.mp4`；按 1 秒步长出缩略总览图，结合视频 1 已有分段（`tasks/2026-12-02-亢金龙动作提取/动作复刻指引.md`），锁定 **13 个目标过渡的真实参考时段**（每段 1.5–3.0 秒）。
- **步骤 1.2（仅对 13 个目标过渡窗口按 0.1 秒精切）**：
  - 使用 `imageio_ffmpeg.get_ffmpeg_exe()` 对两个视频中锁定的 13 个过渡窗口按 **0.1 秒（10 fps，每段 15–30 帧）** 精准抽帧，并为每段拼出 1 张带精确时间戳（如 `t=76.1s`）的高清连帧条（`01_takeoff_0.1s.jpg` … `13_spin_coil_0.1s.jpg`），避免全片盲切产生数千废图。
- **步骤 1.3（240s 三维库 0.1s 过渡定向扫描 + 输出规格单）**：
  - 扩展 `slice_scan/scan.py`：专门扫描 `kjwl.glb` 7 段、`Chinese_dragon_57s.glb` 与 `Mesh2Motion`（含 `roar`）里的 **非平稳过渡段**（高度单调爬升段、高位折返俯冲急停段、蓄力盘卷缩颈段、仰天抬头咆哮段、甩尾后卸力低伏段、加速入游/减速拉起段），输出 `transition_specs.json` 与可读清单 `过渡动作规格与选段.md`。
  - 规格单中每段过渡均注明：`clip_id`、参考视频 0.1s 时间窗、选定通道（`retarget_3d` 或 `blender_spline_ik`）、三维源起止秒或 5–7 个关键帧曲线控制点、目标时长（**跨层 1.2–2.0s，同层 0.8–1.2s**，避免被混合吃掉），并附一句精炼中英文动作描述备用。

### 分计划 2：落地 13 段真实过渡动画（94 骨 `.glb`）+ 首尾姿态桥接 + Blender 可细分 `.blend`
- **修改/新增文件**：
  - `projects/dragon_sandbox/tools/bake_blueprint.py`（升级重映射与姿态桥接）
  - `projects/dragon_sandbox/tools/build_blender_transitions.py`（调用本机 Blender 5.3.0 + `setup_blender_spline_ik.py`，批量生成兜底过渡与全套可细分 `.blend` 工程，并提供一键回导 `.glb` 功能）
  - `projects/dragon_sandbox/assets/anims/Trans_*.glb`（13 段过渡 `.glb`）
  - `projects/dragon_sandbox/blender_work/`（输出可打开直接细分的 `.blend` 样条 IK 工程）
- **本轮必须落地的 13 段过渡动画清单（跨层 3/3 升级 + 同层核心边 10 条新增/升级，共 11/18 同层边带过渡）**：
  1. **跨层 3 大转场（全部改由三维切片重映射驱动，彻底废除正倒放）**：
     - `Trans_Takeoff.glb`（地面 → 空中：蓄力盘身拉升腾空，1.3s，三维爬升切片重映射，显著高度爬升）
     - `Trans_DiveLand.glb`（空中 → 地面：折返压头俯冲急停落位，1.2s，独立俯冲切片重映射，带落位冲击事件）
     - `Trans_Phase2Roar.glb`（下 P 狂暴转场：盘身仰天聚雷长啸，2.0s，三维咆哮/仰首切片重映射，强化躯干盘卷与下 P 仪式感）
  2. **P1 空中层（5 条高频边）**：
     - `Trans_AirToApproach.glb`（`Idle_Air → Move_Approach`：俯身摆尾加速入游，0.85s）
     - `Trans_ApproachToAir.glb`（`Move_Approach → Idle_Air`：减速抬头盘回悬停，0.85s）
     - `Trans_Coil.glb`（`Idle_Air → Atk_Bite`：升级加长至 **1.0s**，对照视频 1「怒冲」61.5–62.5s 的「2」字盘颈蓄力）
     - `Trans_AirFlipPrep.glb`（`Move_Approach → Atk_TailWhip_Air`：空中翻卷蓄尾，0.95s，三维翻卷切片重映射）
     - `Trans_BiteRecover.glb`（`Atk_Bite → Idle_Air`：扑咬后抬头甩尾盘回高空，0.9s）
  3. **地面压迫与破防层（4 条高频边）**：
     - `Trans_SweepPrep.glb`（`Idle_Ground → Atk_TailSweep`：贴地收尾扭身蓄扫，0.85s）
     - `Trans_SweepToPant.glb`（`Atk_TailSweep → Recovery_Pant`：甩尾惯性卸力俯身，0.95s，对照「寒龙斩」收尾滞留）
     - `Trans_StaggerBreak.glb`（`Recovery_Pant → Stagger_Down`：受创踉跄失衡前倾，0.8s，Blender 样条 IK 预摆+烘焙）
     - `Trans_RecoverStand.glb`（`Stagger_Down → Idle_Ground`：撑地甩头重整盘踞，1.0s，Blender 样条 IK 预摆+烘焙）
  4. **P2 狂暴下 P 层（3 条核心出招边）**：
     - `Trans_EnrageLungePrep.glb`（`Idle_Enrage → Atk_ComboRush`：低伏蓄雷突进起势，0.85s）
     - `Trans_CastRise.glb`（`Idle_Enrage → Atk_LightningCast`：盘升昂首引雷起势，1.0s）
     - `Trans_SpinCoil.glb`（`Idle_Enrage → Atk_DragonSpin`：腾空收卷起旋，0.95s，对照「龙电旋」184.0–186.5s 上翻卷）
- **关键技术升级——【Pose-Matched Bridge（首尾姿态桥接）】**：
  - 修改 `bake_blueprint.py`：
    1. 放宽攻防重映射片段首尾强拉回 `neutral` 的过宽归零窗（由 `0..0.16` / `0.83..1.0` 收紧或保留真实起手/收招姿态）；
    2. 生成每条 `Trans_*` 时，读取其主源状态典型出口帧姿态 `P_from` 与目标状态首帧姿态 `P_to`，在过渡动画前 6 帧平滑从 `P_from` 切入、末 6 帧平滑对齐 `P_to`，彻底消除「过渡完先弹回中立站姿再出招」的割裂感！
    3. 所有新烘焙 `.glb` 仍须通过 `skin_clearance.py` 的蒙皮下包络检测（0 帧穿地）与 `ClipLoader` 94 骨骼一致性校验。

### 分计划 3：AC 蓝图过渡可视化 + 免调参纯动作预览体验
- **修改文件**：`projects/dragon_sandbox/configs/ac_blueprint.json`、`projects/dragon_sandbox/scripts/blueprint_canvas.gd`、`projects/dragon_sandbox/scripts/panel.gd`、`projects/dragon_sandbox/scripts/dragon_sandbox.gd`。
- **改动要点**：
  1. 将全部 13 段新过渡动画接入 `ac_blueprint.json`（覆盖全部 6 条跨层边 + 11 条同层高频边，且适当缩短有过渡边上的 `xfade_time` 至 `0.08–0.12s`，防止双边混合吃掉过渡动作本体）。
  2. **蓝图画布直观区分过渡**：
     - 绑了 `transition_clip` 的边绘制为 **高亮实线 + 过渡徽标**；仍为空的纯混合边绘制为 **暗色虚线**。
     - 正在播放过渡动画时，对应连线按真实播放进度绘制流动高亮，视口顶部醒目条展示 `正在过渡：源状态 → [过渡动作名] → 目标状态（帧进度）`。
  3. **免调参纯动作预览优化**（响应「不想调参数，只想看动作」）：
     - 右侧【动作调校】栏改为 **默认折叠（顶部放「调校面板」开关按钮一键展开）**，默认打开界面就是干净的大 3D 视口 + 左侧分层 AC 蓝图 + 顶部层级切换 + 底部时间轴，减少调参干扰；
     - 顶部增加 **【连播演示】** 按钮：一键自动按真实战斗节拍串播一条完整跨层连招链（`空中盘旋 → [盘颈蓄力] → 怒冲扑咬 → [抬头盘回] → [俯冲落地] → 贴地盘踞 → [收尾蓄扫] → 贴地横扫 → [卸力俯身] → 喘息破绽 → [踉跄失衡] → 破防倒地 → [撑地重整] → [下P咆哮] → 雷势盘身 → [腾空收卷] → 龙电旋`），随时点击蓝图任意节点即可打断接管。

### 分计划 4：端到端回归 + 连续帧视觉过渡实证验收
- 在 `tasks/2026-12-02-Godot龙形Boss状态机试映台/_local/` 扩展集成测试与视觉采样脚本：
  1. 校验全部新增及既有 94 骨 `.glb` 通过 `ClipLoader` 校验且 0 帧穿地；
  2. 校验 `blender_work/` 下生成的 `.blend` 样条 IK 工程可被 Blender 5.3.0 正常打开且一键重导出 `.glb` 通过校验；
  3. **过渡连贯性视觉实证**：抽取 4 条代表性切换链（① `空中盘旋 → [盘颈蓄力] → 怒冲扑咬`、② `P1 空中 → [俯冲落地] → 贴地盘踞`、③ `贴地横扫 → [卸力俯身] → 喘息破绽 → [踉跄失衡] → 破防倒地`、④ `地面 → [下P咆哮] → P2 狂暴 → [腾空收卷] → 龙电旋`），在 Godot 1280×800 真窗口里按等间隔采出连续帧拼图，保存为 `tasks/2026-12-02-Godot龙形Boss状态机试映台/过渡动画连帧对照.jpg`，肉眼确认过渡清晰连贯、无回中立跳变、无穿地、无遮挡。
  4. 更新 `tasks/2026-12-02-Godot龙形Boss状态机试映台/process.md` 记录全量验收证据，状态停留在 `**[状态]** 待验收`。

## 4. 已知坑与禁区

- **切忌全片 0.1s 盲切**：700 秒全片 0.1s 切会生成 7,000 张图，必须先 1s 粗定位，仅对 13 个目标过渡窗口做 0.1s 精切。
- **双边混合吃掉短过渡**：过渡动画时长务必 ≥ 0.8s，入/出边 `xfade_time` 控制在 `0.08–0.12s`，避免主体动作被混没。
- **Pose-Matched Bridge 防跳帧**：首尾姿态对齐只在关节欧拉角 unwrapped 空间或四元数 SLERP 上做平滑过渡，严禁跨 ±180° 翻转抽搐。
- **版权与目录洁净**：`bv2_bossfight.mp4`、0.1s 帧图、连帧条、`kjwl.glb` 均只留 `tasks/.../_local/`，绝不放入 `projects/dragon_sandbox/assets/`。
- **保留全部既有回归能力**：85 项集成基线（含原生 Windows OLE 拖放、逐帧定位、混合期连续点击只保留末次目标、保存重启复原）须全部保持通过（仅适配新增过渡与默认折叠面板的 UI 契约）。

## 5. 验收命令与通过口径

- 运行命令：
  ```powershell
  # 1. 下载视频 2 + 0.1s 定向精切 + 三维库过渡扫描
  python tasks/2026-12-02-Godot龙形Boss状态机试映台/_local/transition_ref/prepare_transitions.py

  # 2. 烘焙全套 94 骨状态与 13 段过渡 GLB + 生成 Blender 样条 IK 精修工程
  python projects/dragon_sandbox/tools/author_clips.py
  blender --background --python projects/dragon_sandbox/tools/build_blender_transitions.py

  # 3. Godot 4.7.2 自动化集成测试（独立工程副本，含新过渡、连播、穿地与拖放校验）
  godot --headless --path projects/dragon_sandbox --script "f:\我的\万剑匣\tasks\2026-12-02-Godot龙形Boss状态机试映台\_local\test_ac_v3.gd"

  # 4. 启动 1280x800 真窗口实机核对并产出连续帧对照图
  godot --path projects/dragon_sandbox --resolution 1280x800
  ```
- **通过口径**：
  1. 双视频 13 个目标过渡窗口的 0.1s 精切连帧条与 `transition_specs.json` 完整产出。
  2. 13 段过渡 `.glb`（3 跨层三维重映射 + 10 同层新增/升级，全部时长 ≥ 0.8s）与 `blender_work/*.blend` 全部落地，0 帧穿地，全部通过 94 骨一致性校验，且通过首尾姿态对齐校验（首末帧关节跳变显著收敛，无抽搐翻转）。
  3. `ac_blueprint.json` 全部 6 条跨层边 + ≥ 11/18 条同层边绑定显式过渡动画；蓝图实线/虚线区分清晰，右侧调参默认折叠可展开，一键【连播演示】可顺滑跑完全流程。
  4. Godot 4.7.2 全量集成测试与原生拖放回归 100% 通过，产出 [过渡动画连帧对照.jpg](过渡动画连帧对照.jpg) 视觉证实过渡流畅自然，无任何 Godot 报错。

## 6. 停下问人的条件（回退/阻塞门槛）

- 遇到以下情况时**停止继续猜测**，直接汇报当前证据并等待用户 / Antigravity 拍板：
  - `BV1nwWLecESR` 因防盗链/登录限制无法通过 `yt-dlp` 下载（需用户提供浏览器 cookies 或改用仅视频 1 + 三维库）；
  - 三维库中某核心转场（如俯冲/咆哮）经 `curve` 模式重映射后仍出现明显翻肚皮或关节扭曲，且一次修正无效；
  - 同一集成/渲染验收项连续失败 2 次。
