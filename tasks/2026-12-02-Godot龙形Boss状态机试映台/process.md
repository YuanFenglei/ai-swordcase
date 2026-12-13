# Godot 龙形 Boss 状态机试映台

归属：龙型boss / 试映台与动作管线
本轮范围：编写 Godot 4.x 龙形 Boss 状态机试映台架构方案与核心代码设计（支持节点聚焦跳转、运行时拖放 `.glb` 热替换、逐帧微调与混合参数控制）。

1. **[状态]** 设计中
2. **[决策-1]** 用户确认不需要玩家控制与玩家视角，聚焦【交互式状态机试映台】，选用 Godot 4.x 复刻类亢金龙状态机流转并实验非标龙形 `.glb` 动作衔接。
3. 完成试映台工程结构、场景节点树、`AnimationTree` 状态机流转、运行时 `.glb` 拖放热加载及逐帧微调面板设计方案，写入 [plan.md](plan.md)。
4. **[状态]** 待验收
5. **[下一步]** 用户审阅 [plan.md](plan.md) 后，确认是否在本地创建 Godot 工程并由 AI 生成对应 `.tscn` / `.gd` 文件落地。

## 已改范围
- [process.md](process.md)
- [plan.md](plan.md)

6. **[状态]** 进行中
7. **[决策-2]** 用户要求校验方案并执行，沿用本 task，在 `projects/dragon_sandbox/` 新建独立试映台。
8. 校验 Godot 4.7.2、本地动作链路 exports 与 glTF 清单。基础 GLB 有 94 个关节与内嵌底色图，动画数为 0。现有七个带动作 GLB 同为 94 关节。六个状态先映射现有片段并标注试用，定稿咬击、甩尾、喘息、倒地动作仍可单独替换。

9. 龙动作的外部参考已在独立 task 整理。制作前扑咬击、横扫或收招时，可从 [亢金龙动作复刻指引](../2026-12-02-亢金龙动作提取/动作复刻指引.md) 进入十三招的半秒截图与对应视频。

10. **[决策-3]** 用户补充本机《黑神话：悟空》仅供参考，避免照抄。只读查看安装目录：主内容为 21 个 PAK。结合相邻 task 的帧册和[公开战斗说明](https://www.powerpyx.com/black-myth-wukong-boss-guide-all-bosses/)，取长躯接近、攻击前后重心变化和失衡落地窗口作观察维度。试映工程使用原有 L_龙盘旋 模型，未拷贝悟空的模型、贴图、动画、音视频或帧数据。
11. 搭建独立 Godot 工程。按原方案建立六状态 AnimationTree 与合法连线；为不带动画的模型创建播放器。以同一站姿重新编排待机、扑咬、甩尾、喘息和侧倒起身五段原型动作；游走保留已有蛇形重映射，水平根位移围绕同一站位控制在 0.45 米以内。参数与阶段标记均为本原型自定。咬击以头颈前扑表达，尚无独立下颌开合。
12. **[根因]** 自动回待机可能改变拖放写入目标。现以手动选择决定调参和替换目标，左侧高亮与时间轴跟随实际播放。以手动推进 AnimationTree 和 TimeSeek 保持逐帧定位、恢复进度及播放倍速；更新切入目标的所有连线混合时间。保存使用临时文件替换配置，下次启动可重载外部 GLB，源丢失会提示并回退对应内置片段。
13. **[验收]** 本机 Godot 4.7.2 编辑器导入和独立运行正常。Godot 4.7.2、4.6.3 在独立工程副本各通过 43 项集成检查，覆盖贴图、94 骨、六状态姿势、切换回流、倍速、逐帧、参数、保存重启、导入失败和自由相机。1280×800 实机按三帧采样检查六段蒙皮顶点投影，默认镜头下均处于左右栏之间。[六状态实机对照](六状态实机对照.jpg)
14. **[验收]** Godot 4.7.2 真窗口收到 Windows Shell CF_HDROP / OLE 文件投放。选中咬击并等它回待机，再投放外部 GLB，咬击被替换并重播，待机动画对象及磁盘配置哈希保持原样。测试驱动 Windows 原生拖放，未人工操作资源管理器。脚本与日志在 [_local/native_drop/](_local/native_drop/)。
15. **[状态]** 待验收

## 已改范围

1. [启动试映台](../../projects/dragon_sandbox/启动试映台.cmd) · [Godot 工程](../../projects/dragon_sandbox/project.godot) · [场景](../../projects/dragon_sandbox/scenes/dragon_sandbox.tscn)
2. [主控](../../projects/dragon_sandbox/scripts/dragon_sandbox.gd) · [状态机播放](../../projects/dragon_sandbox/scripts/playback.gd) · [GLB 加载](../../projects/dragon_sandbox/scripts/clip_loader.gd) · [调参界面](../../projects/dragon_sandbox/scripts/panel.gd) · [观察相机](../../projects/dragon_sandbox/scripts/orbit_camera.gd)
3. [基础模型](../../projects/dragon_sandbox/assets/models/) · [动作 GLB](../../projects/dragon_sandbox/assets/anims/) · [动作生成器](../../projects/dragon_sandbox/tools/author_clips.py) · [状态配置](../../projects/dragon_sandbox/configs/state_configs.json)
4. [六状态实机对照](六状态实机对照.jpg) · [跨项目验证经验](<../../knowledge/Godot 骨骼动画热替换与选中状态验证.md>) · [原方案](plan.md) · [过程记录](process.md)

16. **[状态]** 进行中
17. **[纠偏]** **[决策-4]** 用户指出首版试映台只是单层资产播放器，要求重构为真正的【可视化分层 AC（Animator Controller）蓝图试映台】：点击蓝图状态节点按合法连线经由过渡动画切换，不支持硬切的状态拆分到不同层级状态机（采用推荐的 P1 空中盘旋层 / 地面压迫与破防层 / P2 狂暴下 P 层），切层时优先播放过渡动画（先由本机素材/生成器产出过渡原型并支持拖放热替换）。
18. 结合会话「亢金龙动作提取与制作工具推荐」（`0aaddc31-6678-4111-a7d1-74f7049ed7f3`）的实测结论与用户追加目标（落地 ≥ 70% 动作资产、实现接近成品的 Demo），将完整自包含计划落盘至 [plan_ac_v2.md](plan_ac_v2.md)，待用户交由本地 Codex 执行。

19. **[决策-5]** 用户要求执行 [分层 AC 计划](plan_ac_v2.md)。沿用本 task。Godot 4.7.2 在当前工程副本、配置外部拖放样本后，旧版集成基线 43/43 通过。旧版源文件已留本地草稿。
20. **[状态]** 进行中
21. 扫描两份三维素材的 8 段动画，以 12 Hz 比较主链运动，生成 10 组候选秒段。尚未经逐段目检或烘焙，本轮新增动作 GLB 为 0。
22. 分层 AC 内核与蓝图面板已落盘并单独通过 Godot 4.7.2 静态解析。新面板与旧主控尚未接线，当前工作目录不是可验收 Demo。原六状态版本留在第 19 条所述快照及基线副本。
23. **[根因]** 在 0.3 秒混合期间每隔 0.03 秒连续点击，首次探针暴露过渡查询 API 调用错误。修正后复测，同一连续切换用例仍失败：逻辑状态先更新为 C、A，AnimationTree 实际播放仍为 B。单独定位 B 第 15 帧的采样正确。
24. **[状态]** 已阻塞
25. **[下一步]** 已触发计划第 6 节的连续两次失败停工条件。建议当前混合完成前保留最后一次手动目标，混合结束后从实际节点重新寻路，再同步画布、时间轴与事件。等制作人决定是否采用后复测并继续资产、场景接线和整体验收。

## 已改范围

1. [主链采样](../../projects/dragon_sandbox/tools/dragon_curve.py) · [扫描脚本](_local/slice_scan/scan.py) · [候选秒段](_local/slice_scan/slice_manifest.json) · [切片速览](_local/slice_scan/切片速览.md)
2. [AC 内核](../../projects/dragon_sandbox/scripts/ac_runtime.gd) · [蓝图画布](../../projects/dragon_sandbox/scripts/blueprint_canvas.gd) · [面板](../../projects/dragon_sandbox/scripts/panel.gd)

26. **[决策-6]** 用户确认混合期间只保留最后一次点击，授权修复并继续执行全部计划。
27. **[状态]** 进行中

28. **[验收]** 混合期节点和层级共用一个待执行目标。Godot 4.7.2 的真实轨道采样验证 0.3 秒混合期间连续点击，只执行最后一次，实际采样姿势、帧号和事件一致。P1 → 地面俯冲中再点 P2，实际转场与拖放槽都指向地面 → P2；等待期间手动另选连线时保留新选择。
29. 已接入三层共 12 个状态、18 条同层边、6 条跨层边。地面待机直点倒地会提示先进入喘息破绽。层级转场各自可以独立覆盖共用素材，清空后走纯混合。调参、逐帧、倍速、状态和过渡拖放、保存重启与外部路径缺失回退均已接线。口部与尾尖的预警及判定环、落雷、地面冲击波、P2 冷色与镜头微震可通过演出反馈总开关切换。
30. **[验收]** 三维轨迹筛出 10 组候选秒段，5 段新动作以世界向上轴和分段弧长重映射、30 fps 重采样，6 段新动作程序化编排。其中盘颈蓄势为额外的同层过渡。加上沿用动作，蓝图实际使用 16 段，覆盖原规划 15/15 槽。候选招式对应关系按运动特征判断，美术和节奏待制作人复核。原加载器实载 17 个动作文件，包括蓝图外的旧 Idle_Base。目标模型与旧版副本 SHA-256 一致，参考龙的模型与贴图未纳入工程。Blender 5.3.0 实际导入该 94 骨模型后，样条 IK 脚本为脊柱和长尾各生成一条约束、6 个 Hook 控制器。
31. **[根因]** 关节最低高度不足以判定穿地。对新增 11 段使用完整蒙皮顶点的逐帧下包络修正髋部高度，最终对地板 y = −0.10 的检测均为 0 帧穿地。空中待机第 33 帧最低顶点提高至 +0.24；起飞第 8 帧与俯冲第 25 帧为 −0.005 和 +0.001。
32. **[验收]** 最终工程编辑器导入成功。Godot 4.7.2 集成测试在自动建立的独立工程副本 85/85 通过。Win32 原生 OLE 发送器向测试窗口真实投放外部 GLB，切层完成后仅替换选中的 P1 → P2 槽，当前待机及另一条共用咆哮素材的边保持正确。原计划的工程外测试脚本在 --path 下须用绝对路径，已修正文内验收命令。
33. **[验收]** 1280×800 真窗口逐帧采样 16 段动作，默认镜头的龙体屏幕范围 x = 361..1014，y = 148..517。P1、地面倒地、下 P 咆哮、P2 与落雷五幅原始截图已拼入 [AC 分层蓝图实机对照](AC分层蓝图实机对照.jpg)。详情日志中原 GLB 缺省顶点步长，Godot 按紧密排列读取；本机 NVIDIA 驱动配置写入受限，实际渲染和拖放均通过。
34. **[状态]** 待验收

## 已改范围

1. [启动试映台](../../projects/dragon_sandbox/启动试映台.cmd) · [分层蓝图配置](../../projects/dragon_sandbox/configs/ac_blueprint.json) · [计划与验收命令](plan_ac_v2.md)
2. [主控](../../projects/dragon_sandbox/scripts/dragon_sandbox.gd) · [AC 内核](../../projects/dragon_sandbox/scripts/ac_runtime.gd) · [面板](../../projects/dragon_sandbox/scripts/panel.gd) · [画布](../../projects/dragon_sandbox/scripts/blueprint_canvas.gd) · [演出](../../projects/dragon_sandbox/scripts/boss_vfx.gd) · [相机](../../projects/dragon_sandbox/scripts/orbit_camera.gd)
3. [动作资产](../../projects/dragon_sandbox/assets/anims/) · [生成入口](../../projects/dragon_sandbox/tools/author_clips.py) · [采样](../../projects/dragon_sandbox/tools/dragon_curve.py) · [重映射及编排](../../projects/dragon_sandbox/tools/bake_blueprint.py) · [蒙皮下包络](../../projects/dragon_sandbox/tools/skin_clearance.py) · [Blender 样条 IK](../../projects/dragon_sandbox/tools/setup_blender_spline_ik.py)
4. [切片清单](_local/slice_scan/slice_manifest.json) · [资产检查](_local/slice_scan/asset_checks.json) · [连续点击探针](_local/runtime_fade_probe.gd) · [集成测试](_local/test_ac_v2.gd) · [集成日志](_local/ac_integration.log) · [原生拖放](_local/native_drop/run_native_ac.py) · [构图日志](_local/ac_framing.log) · [五场景对照](AC分层蓝图实机对照.jpg) · [可复用验收方法](<../../knowledge/Godot 骨骼动画热替换与选中状态验证.md>)

35. **[状态]** 进行中
36. **[纠偏]** **[决策-7]** 验收 v2 实机确认 18 条同层连线中 17 条仍无过渡动画，且跨层 3 段转场为程序化正倒放简版。用户明确「不想调参数、只想做动作」，提供补充视频 `BV1nwWLecESR`（457s 完整 BOSS 战与过场 CG），要求结合双视频 0.1s 精切与三维/Blender 路线补齐过渡动画。经评估放弃 Tripo3D/视频 AI 绕路方案，改走「双视频 0.1s 定向精切 + 240s 三维库重映射为主 + Blender 样条 IK 预摆兜底 + 首尾姿态桥接 + 免调参预览」。
37. 编写分阶段交接计划 [plan_ac_v3_transitions.md](plan_ac_v3_transitions.md)，按 `codex-local-session` 规则交由本地 Codex 桌面端执行。

38. **[决策-8]** 沿用本 task。v3 逐项列出 3 段跨层、5 段 P1、4 段地面、3 段 P2，共 15 段。制作人确认全部制作，双视频仅精切 13 个独立窗口，相关动作共享参考。
39. **[验收]** 改工程前在独立副本重跑 Godot 4.7.2，原 85 项全部通过。补充视频已下载至本 task 的本地参考目录。当前执行分计划 1。

40. **[验收]** 两份 1080p/30fps 视频完成每秒粗扫，13 个精切窗口共 339 个原尺寸采样。每格与源视频时间戳核对。空中加速与狂暴突进共享节拍参考，空翻蓄尾与腾空起旋共享身尾时序。三维库扫描 20 段、255.583 秒，共 2567 个姿态，生成 13 个独立切片和两套各 6 姿势的 IK 控制点。[规格与选段](_local/transition_ref/过渡动作规格与选段.md) · [精切索引](_local/transition_ref/窗口关键帧索引.jpg)
41. 15 段过渡在自有模型上完成，时长 0.8–2.0 秒，前后各 6 帧分别对齐主来源状态末姿和目标首姿。起飞使用 kjwl 的 Atk_09，俯冲使用 Chinese Dragon 的 Take 001，咆哮使用 Mesh2Motion 的 Roar。调整空中待机离地高度、扑咬与横扫初姿、喘息与倒地姿势，使相邻动作能从蓄势、低伏或侧卧直接接招。基础模型 SHA-256 与旧副本一致。两份视频、分析帧及所有来源模型均留在 task 的本地资料目录。
42. **[根因]** 首尾能对齐，仍可能在最后六帧内急转。首次实机检查发现起飞末段转向、俯冲头部高举和咆哮幅度过小。保留源片段的升降与节拍，限制整体航向，并按源头颈相对骨盆的变化校正幅度。最终俯冲先降头再回弹，下 P 咆哮骨盆稳定时头高升至 9.5，起旋最大收拢 31.1%。撑地起身将翻正分摊到肩髋发力阶段。[同机位复核及接头对照](_local/stage2_quality/诊断记录.md)
43. **[验收]** 28 个 GLB 全部由 Godot 真实 ClipLoader 接受。对 1546 个动画采样帧计算完整蒙皮下包络，地板 y = −0.10，0 帧穿地。15 段的主来源和目标端点全部通过局部姿势核对。固定资产按 30 fps 烘焙，0.85 秒与 0.95 秒的目标分别就近取 26 与 29 帧间隔。[加载日志](_local/v3_load_all.log) · [逐帧数值](_local/v3_skin_bridge.json)
44. **[验收]** Blender 5.3.0 重开并回导全部 15 个工程，482 个采样帧保持 94 骨层级与静止姿势，0 帧穿地，最大局部角误差低于 0.00263°。逐工程移动头部 Hook 验证随动；Godot 另行载入 15 个无改回导及 1 个手动改姿样本。每个工程内置文本【一键导出 GLB.py】，在 Blender 文本编辑器运行后写入工程旁的 exports 目录。回导工具使用项目相对目录。[逐帧报告](_local/blender_roundtrip/check.json) · [控件实操](_local/blender_roundtrip/control_edit.json) · [回导载入](_local/blender_roundtrip/godot.log)
45. 15 个动作已绑定全部 6 条跨层边、12/18 条同层边，有显式过渡的边混合时长均为 0.10 秒。实线和菱形徽标表示过渡动画，虚线表示纯混合，流动高亮和顶栏显示当前过渡及帧进度。调校栏默认折叠；【连播演示】从空中盘旋串至龙电旋收招，可由点击节点立即接管。
46. **[验收]** Godot 4.7.2 原 85 项改前基线通过。v3 在独立副本通过 144 项集成检查，保留原回归契约，适配新增过渡耗时、空槽设置与折叠面板。连续点击、实际姿势采样、事件、逐帧和倍速探针通过。Windows OLE 真窗口投放只替换选中的层级转场槽。编辑器导入与 1280×800 正常入口启动成功。详细导入日志保留既有紧密排列顶点的步长警告。[v3 集成日志](_local/v3_integration.log) · [连续点击探针](_local/v3_fade.log) · [原生拖放](_local/v3_ole.log)
47. **[验收]** 四条代表链在真实 1280×800 默认窗口每隔 0.2 秒取图，连续采样共 74 幅。每幅以求值后的蒙皮测得屏幕边界，无越界、无遮挡；接头未见弹回中立姿势。[过渡动画连帧对照](过渡动画连帧对照.jpg) · [画面索引与边界](_local/v3_chain_frames/manifest.json)
48. **[状态]** 待验收

## 已改范围

1. [规格数据](_local/transition_ref/transition_specs.json) · [双视频精切入口](_local/transition_ref/prepare_transitions.py) · [三维扫描入口](_local/slice_scan/scan.py)
2. [动作生成](../../projects/dragon_sandbox/tools/author_clips.py) · [三维重映射](../../projects/dragon_sandbox/tools/bake_blueprint.py) · [首尾桥接](../../projects/dragon_sandbox/tools/transition_bridge.py) · [动作 GLB](../../projects/dragon_sandbox/assets/anims/)
3. [Blender 生成与回导](../../projects/dragon_sandbox/tools/build_blender_transitions.py) · [15 个可细分工程](../../projects/dragon_sandbox/blender_work/)
4. [AC 配置](../../projects/dragon_sandbox/configs/ac_blueprint.json) · [蓝图画布](../../projects/dragon_sandbox/scripts/blueprint_canvas.gd) · [调校与预演界面](../../projects/dragon_sandbox/scripts/panel.gd) · [主控](../../projects/dragon_sandbox/scripts/dragon_sandbox.gd) · [运行时](../../projects/dragon_sandbox/scripts/ac_runtime.gd)
5. [集成测试](_local/test_ac_v3.gd) · [真窗口采样](_local/capture_v3_chains.gd) · [连续帧拼图](过渡动画连帧对照.jpg) · [可复用的回导验证](<../../knowledge/Godot 骨骼动画热替换与选中状态验证.md>)

49. **[状态]** 进行中
50. **[决策-9]** 在试映台内增加亢金龙原版预览分支，直接播放下载模型自带的动作。原试映台改前基线 144 项通过。

51. 在试映台左上加入分支选择，原版使用从下载包直接复制的 kjwl.glb，SHA-256 已与源文件核对。按 24 fps 播放文件内 7 段动作，沿用源动作名。源包无音频。镜头跟随躯干、头颈与尾链，切回可继续原蓝图进度。
52. **[验收]** 在 Godot 4.7.2 验证 7 段选片、暂停、末帧、恢复播放半秒后的真实骨骼姿势变化，以及返回蓝图。默认 1280×800 窗口逐秒抽样蒙皮顶点，七段样本的纵向投影在 y=84–663。原集成回归 144 项通过。
53. **[状态]** 待验收

## 已改范围

1. [原版模型](../../projects/dragon_sandbox/assets/original/kjwl.glb) · [原版播放器](../../projects/dragon_sandbox/scripts/original_preview.gd) · [分支控制](../../projects/dragon_sandbox/scripts/dragon_sandbox.gd) · [界面](../../projects/dragon_sandbox/scripts/panel.gd) · [相机](../../projects/dragon_sandbox/scripts/orbit_camera.gd)
2. [原版验证](_local/test_original.gd) · [实机截图](_local/原版分支实机.png) · [取景抽样](_local/original_bounds.log) · [原回归结果](_local/original_regression.log) · [循环末帧验证记录](<../../knowledge/Godot 骨骼动画热替换与选中状态验证.md>)

**[决策-10]** 沿用本 task，按【游走接近】提示词先出连续关键帧，再制作独立低空疾行动作；保留已有动作与状态绑定。改前 v3 核心回归 144 项通过。
54. SeaSun 以青龙影棚图绘制四相姿势，之后在自有 94 骨骨架上独立制作 18 帧低空疾行循环。固定网格推进预览使用 8 单位/秒的外层位移，居中循环以地面相位表示同一速度。
55. **[验收]** 原盘旋为 4 秒，龙头世界高度 3.79–9.71。新版周期 0.60 秒，全轨道首末一致，头、腰、尾骨横向摆幅分别为 0、2.22、5.04，蒙皮离地 0.22–0.25。固定地面推进 73 个取样与循环 18 帧均完整入画，Godot 原生槽位加载通过。原两段动作与蓝图 SHA-256 比对一致。
56. **[状态]** 待验收

## 已改范围

1. [四相关键帧](../../outputs/青龙/低空疾行/青龙低空疾行_四相关键帧.png) · [循环预览](../../outputs/青龙/低空疾行/低空疾行_动作循环.gif) · [固定地面推进录像](../../outputs/青龙/低空疾行/低空疾行_固定机位推进.mp4)
2. [新版动作](../../projects/dragon_sandbox/assets/anims/Move_Approach_LowCruise.glb) · [生成脚本](../../projects/dragon_sandbox/tools/bake_low_cruise.py) · [预览入口](../../projects/dragon_sandbox/预览低空疾行.cmd) · [预览场景](../../projects/dragon_sandbox/scenes/low_cruise.tscn) · [预览脚本](../../projects/dragon_sandbox/scripts/low_cruise.gd)

57. **[状态]** 进行中
58. **[决策-11]** 按手册补齐 12 状态、15 专用过渡，复用低空疾行；三个代理按层分工，另设【提示词版 AC】分页和独立配置。改动前原 AC 144 项通过，亢金龙七动作分页回归通过。

**[决策-12]** 本会话在独立入口制作 Atk_09 完整轨迹对照，源和目标模型、共享脚本、蓝图及已有动作仅作读取。其他会话的提示词版 AC 继续独立进行。

59. **[验收]** 决策 12 的独立对照页待制作人复核。完整 Atk_09 的 441 个采样按 24 fps 烘焙，目标 34 个关节有旋转轨道，骨盆另有位移轨道，原模型的骨架节点与绑定姿势保持一致。Godot 原版、本地两窗可同帧定位，两个播放器的末帧、跨圈、固定相机和原 94 骨槽导入已验证。斜视、侧视、俯视各取 8 个姿势。原 AC 144 项与原版七动作回归通过。
60. **[根因]** 初版按中线定向后，尾尖速度峰值提前 60 帧；仅在链末逐节追到端点又导致颈部单帧旋转过大。改为固定骨长，将末端误差分摊到各段方向的切平面，最终头、髋、尾尖的速度峰值分别与源第 266、273、288 帧一致。受肩位和比例差异影响，抽测一只前爪的世界位置均方根误差 3.39 个目标场景单位，其腕相对肩的方向对齐。两侧按正面朝向校正后的空间位置映射；爪指、须发沿用本地绑定。
61. **[下一步]** 制作人从独立入口对照完整 Atk_09。共享任务的提示词版 AC 仍按决策 11 独立推进。

## 已改范围

1. [独立启动入口](../../projects/dragon_sandbox/对照Atk09动作.cmd) · [对照场景](../../projects/dragon_sandbox/atk09_compare/compare.tscn) · [双窗时间轴](../../projects/dragon_sandbox/atk09_compare/compare.gd) · [生成脚本](../../projects/dragon_sandbox/atk09_compare/bake.py) · [94 骨完整动作](../../projects/dragon_sandbox/atk09_compare/baked/Atk_09_Local.glb)
2. [逐帧量测](_local/atk09_metrics.log) · [入口与槽位验收](_local/atk09_compare_test.log) · [第 310 帧对照](_local/atk09_frames/0_310.png)
59. 【提示词版 AC】按空中、地面、狂暴三层接入 12 个状态，复用之前的低空疾行；手册 15 种专用过渡按不同起姿烘焙 18 段。新分页独立加载蓝图、模型世界、相机与调校项，以原生 AnimationTree 混合每条边。SeaSun 以青龙影棚原图编辑四组动作姿势参考。
60. **[验收]** 通过 146 项提示词分页检查，包括 18 条同层边、6 条跨层边的真实淡入淡出、独立配置写入、切回后帧位置和全状态连播。原 AC 144 项和亢金龙七动作回归通过。原动作 SHA-256 与原蓝图校验和一致。1280×800 真窗口录下 820 帧、约 55 秒的演示；以 0.2 秒间隔检查蒙皮取景。
61. **[风险]** 当前骨架头部未提供足以独立表现大幅张口的下颌蒙皮，扑咬、喘息和咆哮以头颈、胸腹和爪的动作传达。
62. **[状态]** 待验收

## 已改范围

1. [新版蓝图](../../projects/dragon_sandbox/configs/prompt_ac.json) · [分页控制](../../projects/dragon_sandbox/scripts/dragon_sandbox.gd) · [分页选择](../../projects/dragon_sandbox/scripts/panel.gd) · [电弧](../../projects/dragon_sandbox/scripts/boss_vfx.gd) · [试映场景](../../projects/dragon_sandbox/scenes/dragon_sandbox.tscn)
2. [新动作](../../projects/dragon_sandbox/assets/prompt_anims/) · [空中](../../projects/dragon_sandbox/tools/prompt_air.py) · [地面](../../projects/dragon_sandbox/tools/prompt_ground.py) · [狂暴](../../projects/dragon_sandbox/tools/prompt_enrage.py) · [跨层](../../projects/dragon_sandbox/tools/prompt_cross_layer.py)
3. [SeaSun 关键帧和实机视频](../../outputs/青龙/提示词版AC/) · [分页与连线检查](_local/test_prompt_ac.gd) · [实机录制](_local/capture_prompt_ac.gd)

63. **[状态]** 进行中
64. **[决策-13]** 在原独立对照页补齐其余六段原动作的本地龙版本，增加动作切换、1.5× 和 2×。

65. 在独立双龙对照页新增动作选择，按需载入并缓存六段新动作，切换时回到选中动作首帧，沿用暂停、机位和速度。新增 1.5× 与 2×。已有 Atk_09 的 SHA-256 在批量烘焙前后一致。
66. **[根因]** Atk_01 第 282→283 帧尾段局部转角达到 173°，同帧各尾段世界方向最大只改变约 8°。分离骨段指向与轴向扭转，在邻帧分摊突变的扭转后，该片段最大局部单帧转角降至 59.1°，头尾轨迹均方根误差按三位小数保持一致。
67. **[验收]** 七段共 4270 个姿势采样，原版与本地源帧数逐段对齐。七个选择项逐个通过首末帧、两档加速、同步循环与暂停状态检查，真窗口各抽查一帧。既有 144 项 AC、146 项提示词版 AC、原版预览和 Atk_09 对照测试通过。
68. **[状态]** 待验收

## 已改范围

1. [同页切换与播放速度](../../projects/dragon_sandbox/atk09_compare/compare.gd) · [批量烘焙](../../projects/dragon_sandbox/atk09_compare/bake.py) · [七段动作](../../projects/dragon_sandbox/atk09_compare/baked/)
2. [播放验收](_local/test_compare_seven.log) · [动作量测](_local/compare_seven_metrics.log) · [七段实机抽查](_local/七段动作实机对照.jpg)


69. **[状态]** 进行中
70. **[决策-14]** 制作人要求将全部资产与今晚关联任务并入新项目 `projects/龙型boss/`，补齐定稿、需求文档与提示词手册，将双龙 7 段同屏对照页并入试映台替换原【亢金龙原版】分页，并用 Gemini 视觉模型复核原生复刻版问题、单出优化方案文档。
71. 完成项目归整：因旧目录 `projects/dragon_sandbox/` 正被用户运行的 Godot 进程（PID 35580 / 57924）占用，未强杀进程，采用 `robocopy` 干净复制至 [sandbox](../../projects/龙型boss/sandbox/)；将 `outputs/青龙/` 移入 [outputs](../../projects/龙型boss/outputs/) 并删除空 `outputs/`；汇总 4 张实机对照图至 [对比成果](../../projects/龙型boss/outputs/对比成果/)；修正工具动态根路径解析；撰写 [canon.md](../../projects/龙型boss/canon.md)、[需求文档](../../projects/龙型boss/docs/需求文档.md)、[提示词手册](../../projects/龙型boss/docs/提示词手册.md) 与 [原生动作复刻视觉问题清单与优化方案](../../projects/龙型boss/docs/原生动作复刻视觉问题清单与优化方案.md)。
72. **[验收]** 将 [compare.tscn](../../projects/龙型boss/sandbox/atk09_compare/compare.tscn) 作为分页 1（【原版动作对照（7段）】）并入主试映台，保持 `original` 别名与独立入口兼容。实机截取 [试映台内嵌原版对照页实机.png](../../projects/龙型boss/outputs/对比成果/试映台内嵌原版对照页实机.png) 与 11 张 1.5× 问题帧拼图 [视觉评审问题抽帧.jpg](../../projects/龙型boss/outputs/对比成果/视觉评审问题抽帧.jpg) 并完成视觉审查。Godot 4.7.2 全套 4 组回归全部通过：新增内嵌对照分页测试 `88/88`、独立 7 段对照 `PASS`、提示词版 AC `146/146`、主 AC v3 `144/144`。
73. **[风险]** 旧目录 `projects/dragon_sandbox/` 因用户旧 Godot 窗口仍在运行暂留存，关闭旧窗口后可直接删除。
74. **[状态]** 待验收

## 已改范围

1. [新项目定稿](../../projects/龙型boss/canon.md) · [总入口](../../projects/龙型boss/启动试映台.cmd) · [项目文档](../../projects/龙型boss/docs/) · [成果图集](../../projects/龙型boss/outputs/)
2. [分页面板](../../projects/龙型boss/sandbox/scripts/panel.gd) · [主控](../../projects/龙型boss/sandbox/scripts/dragon_sandbox.gd) · [内嵌对照页](../../projects/龙型boss/sandbox/atk09_compare/compare.gd)
3. [路径修复 bake_blueprint](../../projects/龙型boss/sandbox/tools/bake_blueprint.py) · [路径修复 build_blender_transitions](../../projects/龙型boss/sandbox/tools/build_blender_transitions.py)
4. [内嵌分页集成测试](_local/test_merged_compare_tab.gd) · [实机截帧脚本](_local/capture_merged_and_audit.gd) · [归属更新-动作提取](../2026-12-02-亢金龙动作提取/process.md) · [归属更新-复用链路](../2026-12-02-非标骨骼动作复用链路/process.md)

75. 用户关闭旧窗口后已彻底删除旧目录 `projects/dragon_sandbox/`，[sandbox](../../projects/龙型boss/sandbox/) 与 [project.godot](../../projects/龙型boss/sandbox/project.godot) 完好。
76. **[状态]** 待验收

77. **[状态]** 进行中
78. **[决策-15]** 制作人要求在试映台单独新开第 4 分页【原生 7 段米字 AC】，将 7 个原生重映射长动作以中心共享待机锚点组成“米”字状态机，支持短时间融合、播完回待机随机下一招、播中被点击时快速回归待机再切入新状态，且同步完成根运动朝向与水平位置续接。
79. 新建米字画布 [star_graph.gd](../../projects/龙型boss/sandbox/scripts/star_graph.gd) 与独立舞台场景 [native_star_ac.tscn](../../projects/龙型boss/sandbox/scenes/native_star_ac.tscn) / [native_star_ac.gd](../../projects/龙型boss/sandbox/scripts/native_star_ac.gd)，运行时从 `Atk_00_001` 第 0 帧合成 2.0s 循环 `Idle_Anchor`，采用 `ActorRoot` XZ+Yaw 重锚与 94 骨最短路径四元数插值实现零跳变任意帧融合，并接入主试映台 4 分页切换；同步将 `test_merged_compare_tab.gd` 的分页计数断言由 3 更新为 4。
80. **[验收]** Godot 4.7.2 全套 5 组测试全部通过：新增 `test_native_star_ac.gd` 44/44（验证 4 分页隔离、自动随机防重循环、`Atk_06` 180° 续接与 `Atk_09` +7.09 高空零跳变回落、播中点击打断立即回归待机并切入目标）、`test_merged_compare_tab.gd` 88/88、`test_compare_seven.gd` PASS、`test_prompt_ac.gd` 146/146、`test_ac_v3.gd` 144/144。真窗口实机截图 [原生7段米字AC实机.png](../../projects/龙型boss/outputs/对比成果/原生7段米字AC实机.png) 目检通过。
81. **[状态]** 待验收

## 已改范围

1. [米字状态图画布](../../projects/龙型boss/sandbox/scripts/star_graph.gd) · [米字AC场景](../../projects/龙型boss/sandbox/scenes/native_star_ac.tscn) · [米字AC主控](../../projects/龙型boss/sandbox/scripts/native_star_ac.gd)
2. [四分页主控](../../projects/龙型boss/sandbox/scripts/dragon_sandbox.gd) · [下拉面板](../../projects/龙型boss/sandbox/scripts/panel.gd) · [对照页分支菜单](../../projects/龙型boss/sandbox/atk09_compare/compare.gd)
3. [项目定稿](../../projects/龙型boss/canon.md) · [文档导航](../../projects/龙型boss/docs/README.md) · [需求文档](../../projects/龙型boss/docs/需求文档.md) · [实机截图](../../projects/龙型boss/outputs/对比成果/原生7段米字AC实机.png)
4. [米字AC集成测试](_local/test_native_star_ac.gd) · [实机截帧脚本](_local/capture_native_star_ac.gd) · [对照分页测试](_local/test_merged_compare_tab.gd)

82. **[状态]** 进行中
83. **[决策-16]** 阶段 A 仅改七段原生动作的离线重映射与烘焙产物，保留运行时、原版模型、目标绑定及通道契约。
84. **[验收]** 修复前以 Godot 4.7.2 载入对照页，七段首末帧及评审帧切换通过。工作副本缺少早期 _local 日志；从既有 GLB 回读 4270 帧，复现 Bone29 的 97.6° 和 89.1° 及其余五段四肢总转角峰值。[基线](_local/phase_a_before.json) · [回读脚本](_local/phase_a_metrics.py)

85. **[验收]** 制作人补齐[原始量测日志](_local/compare_seven_metrics.log)与[原量测脚本](_local/compare_seven_metrics.py)。仅在内存适配旧项目路径，对旧版 GLB 复跑的七行结果与原日志逐行一致。
86. 前链、尾链从同一骨盆侧向平行输运，按投影可信度混入最多 38% 源端侧向。五帧滤波加 35° 软限幅。尾链在切平面上以 0.20 二阶差分权重平滑方向，同时追踪源端切线和统一体长比例的尾尖目标。末骨延续倒数第二节切向，仅引入 6% 的源端侧向偏航。
87. 四肢在源肩腕或髋踝轴的法平面内提取弯曲，在随脊柱运动的挂点坐标系作五帧双向平滑，0.96 起过渡至解剖极向。上下段共用 98.5% 软伸展端点，肩髋位置偏差参与落点校正，飞节随伸展在 110° 至 32° 间分配屈曲。局部旋转最多 29° 每帧。
88. **[验收]** 回读全部 4270 个采样，34 根旋转轨及骨盆位移轨逐段逐轨匹配，时刻与原版时长、24 fps 对齐。动画数值全部有限，94 骨绑定、原始几何与蒙皮数据校验一致；复烘两次七个 SHA-256 均一致。Godot 4.7.2 从主场景分页 1 与独立入口逐段切换、跳至首尾及 15 个评审帧通过。

### 阶段 A 量化对比

RMS 取原版坐标乘 0.0045594492 后的世界位置差，单位为试映台场景单位。旋转步长 f 表示从第 f 帧至 f+1，空间折角 f 表示该帧姿势，骨名省略 Bip001 前缀。

| 动作 | 采样数 | 秒 | 头 RMS 前→后 | 髋 RMS 前→后 | 尾尖 RMS 前→后 | 前爪 hand_l RMS 前→后 |
|---|---:|---:|---:|---:|---:|---:|
| Atk_00_001 | 393 | 16.333 | 1.056 → 1.056 | 0.000 → 0.000 | 1.001 → 0.781 | 3.131 → 2.977 |
| Atk_01 | 581 | 24.167 | 1.059 → 1.059 | 0.000 → 0.000 | 0.753 → 0.563 | 3.135 → 2.922 |
| Atk_02 | 401 | 16.667 | 1.030 → 1.030 | 0.000 → 0.000 | 0.916 → 0.494 | 2.953 → 2.637 |
| Atk_06 | 901 | 37.500 | 1.012 → 1.012 | 0.000 → 0.000 | 0.733 → 0.494 | 2.885 → 2.609 |
| Atk_07 | 787 | 32.750 | 0.885 → 0.885 | 0.000 → 0.000 | 0.973 → 0.568 | 3.035 → 2.899 |
| Atk_08 | 766 | 31.875 | 1.009 → 1.009 | 0.000 → 0.000 | 0.773 → 0.427 | 2.996 → 2.815 |
| Atk_09 | 441 | 18.333 | 1.122 → 1.122 | 0.000 → 0.000 | 0.845 → 0.495 | 3.388 → 3.283 |

| 动作 | 主链局部总转角前→后 | 主链局部轴向滚转前→后 | 主链世界轴向滚转前→后 | 四肢局部总转角前→后 |
|---|---|---|---|---|
| Atk_00_001 | 14.6 Head f22 → 15.6 Bone35 f195 | 9.9 Head f22 → 11.3 Head f23 | 12.6 Bone35 f207 → 10.0 Neck f213 | 76.1 R HorseLink f228 → 27.2 L UpperArm f201 |
| Atk_01 | 56.0 Bone32 f458 → 14.4 Bone32 f456 | 55.4 Bone32 f458 → 10.7 Bone32 f457 | 55.6 Bone32 f458 → 12.0 Bone32 f457 | 59.1 R Forearm f106 → 26.0 L Hand f447 |
| Atk_02 | 42.7 Spine2 f233 → 34.2 Spine2 f233 | 26.1 Spine2 f233 → 23.8 Spine2 f233 | 16.5 Bone28 f228 → 12.8 Spine4 f232 | 72.4 L UpperArm f144 → 28.3 L UpperArm f144 |
| Atk_06 | 97.6 Bone29 f154 → 29.5 Neck1 f87 | 61.2 Bone29 f154 → 10.1 Head f469 | 59.4 Bone29 f154 → 15.7 Neck1 f120 | 61.4 R UpperArm f320 → 26.0 R Hand f299 |
| Atk_07 | 89.1 Bone29 f285 → 21.0 Neck f130 | 48.4 Bone29 f285 → 9.6 Pelvis f272 | 60.5 Bone32 f283 → 18.5 Bone32 f282 | 54.6 L UpperArm f652 → 27.4 R Calf f272 |
| Atk_08 | 36.6 Spine5 f3 → 34.9 Spine5 f3 | 14.9 Spine5 f3 → 14.8 Head f519 | 24.1 Spine5 f350 → 16.7 Head f519 | 56.0 R UpperArm f533 → 28.6 R Hand f457 |
| Atk_09 | 26.1 Spine4 f224 → 21.4 Neck1 f270 | 25.8 Spine4 f224 → 7.9 Pelvis f242 | 21.6 Spine4 f285 → 10.7 Bone29 f305 | 42.2 R Hand f58 → 28.6 L UpperArm f361 |

| 动作 | 全帧最大相邻弯角差前→后 | 全帧最大单处弯角前→后 |
|---|---|---|
| Atk_00_001 | 69.8 Bone28 f368 → 19.3 Bone29 f3 | 90.0 Bone28 f51 → 56.3 Bone36 f83 |
| Atk_01 | 126.3 Bone30 f213 → 19.2 Bone29 f224 | 140.8 Bone31 f567 → 56.2 Bone31 f224 |
| Atk_02 | 69.6 Bone31 f367 → 19.7 Bone29 f371 | 108.1 Bone29 f375 → 51.1 Bone31 f367 |
| Atk_06 | 111.1 Bone28 f155 → 21.1 Bone29 f889 | 138.4 Bone28 f156 → 59.8 Bone31 f889 |
| Atk_07 | 107.4 Bone29 f33 → 18.6 Bone29 f21 | 121.0 Bone29 f30 → 56.6 Bone34 f732 |
| Atk_08 | 69.0 Bone31 f64 → 19.1 Bone29 f761 | 89.6 Bone31 f64 → 58.3 Bone35 f370 |
| Atk_09 | 98.0 Bone28 f23 → 20.5 Bone29 f12 | 124.9 Bone29 f26 → 58.5 Bone31 f12 |

尾链从骨盆到 Bone28，末骨以绑定入射切向作为末端测量轴。设 θᵢ 为相邻两条单位切线的夹角，弯角差取 |θᵢ₊₁ − θᵢ|。全帧最大值 21.12°。四个指定关键帧另列两种量。

| 动作与帧 | 最大弯角差前→后 | 最大单处弯角前→后 |
|---|---:|---:|
| Atk_01 f313 | 74.15° → 17.00° | 103.22° → 42.60° |
| Atk_06 f486 | 24.85° → 17.00° | 40.29° → 34.12° |
| Atk_08 f413 | 37.49° → 15.76° | 60.80° → 50.15° |
| Atk_09 f200 | 32.79° → 13.21° | 40.45° → 28.48° |

89. **[验收]** Bone29 在 Atk_06 f154→155 的总转角由 97.59° 降至 13.32°，Atk_07 f285→286 由 89.11° 降至 7.71°。四个腹背帧与源端对应骨段世界背向最大夹角分别为 40.61°、33.73°、23.75°、28.83°，均在同一半球。头部世界朝向全片最大偏差小于 0.00046°。双腕相对同侧肩平面的向外余量全片最少 0.102 个场景单位；此量只覆盖腕骨与肩的相对位置。
90. **[风险]** 若进一步要求每一处弯角本身均低于 22°，固定骨长将限制盘卷半径。九条尾段的任意两段切向夹角最多为段距乘 22°，故端到端长度至少为这九条定长线段共面、同向依次转 22° 时的弦长 9.423。Atk_08 f413 原版等比髋尾距离为 5.103；该姿势强制此绝对角上限至少引入 4.320 单位的尾尖误差。当前保留盘卷，实测弯角和弯角差见表。
91. **[状态]** 待验收

## 已改范围

1. [离线烘焙脚本](../../projects/龙型boss/sandbox/atk09_compare/bake.py) · [七段重烘 GLB](../../projects/龙型boss/sandbox/atk09_compare/baked/)
2. [基线数据](_local/phase_a_before.json) · [复测数据](_local/phase_a_after.json) · [验收断言](_local/phase_a_accept.py) · [验收结果](_local/phase_a_accept.log) · [主场景分页回归](_local/phase_a_embedded.log)
3. [腹背同帧对照](_local/phase_a_sheet_0.jpg) · [尾部与四肢同帧对照](_local/phase_a_sheet_1.jpg)

### 修复 Windows 启动入口

92. **[状态]** 进行中
93. **[根因]** 从项目外调用 sandbox 启动脚本，复现 `where godot` 失败并返回 1。Windows 保存了 I 盘便携版 Godot 4.7.2 的版本化文件名。用完整路径直接运行当前工程，改前七段动作分页回归通过。
94. 四个批处理入口共用引擎查找脚本。按显式路径、PATH 和 Windows 便携版编辑器记录依序查找，核实 Godot 4 版本后按启动器所在位置定位工程。两个独立预览继续传入各自场景。
95. **[验收]** 从临时目录启动用户报错的脚本，检测到真实窗口【龙形 Boss 状态机试映台 (DEBUG)】，正常退出码为 0。七段动作分页回归全部通过，根目录入口及两个独立预览均启动成功。另测了显式指定引擎、跳过失效路径和 3.x 候选、GUI 版引擎报错后向批处理回传非零退出码。
96. **[状态]** 待验收

## 已改范围

1. [共享启动脚本](../../projects/龙型boss/sandbox/tools/run_godot.ps1) · [项目根入口](../../projects/龙型boss/启动试映台.cmd) · [sandbox 入口](../../projects/龙型boss/sandbox/启动试映台.cmd) · [低空疾行入口](../../projects/龙型boss/sandbox/预览低空疾行.cmd) · [Atk09 对照入口](../../projects/龙型boss/sandbox/对照Atk09动作.cmd)
2. [项目启动说明](../../projects/龙型boss/canon.md) · [便携版 Godot 启动排查](<../../knowledge/Windows 便携版 Godot 启动排查.md>)
3. [改前基线](_local/launcher_before.log) · [入口回归](_local/launcher_after.log) · [独立场景](_local/launcher_scenes.log) · [窗口标题与退出码](_local/launcher_window_result.log)

97. **[验收]** 2026-12-13 提交前复跑七段烘焙动作的验收脚本，以及 Godot 4.7.2 主场景动作对照分页的回归，全部通过。
98. **[状态]** 已完成。用户授权将本次动作修正与启动入口改动提交至 main。
