# Godot 4.x 龙形 Boss 状态机试映台方案

> **定位**：服务于非标龙形资产（`L_龙盘旋.glb`）的轻量级状态机与动作衔接实验台。不制作玩家控制与战斗逻辑，专注实现**状态节点聚焦跳转、`.glb` 动画拖放热替换、混合时间与逐帧微调**。

---

## 一、 工程目录结构

```text
dragon_sandbox/
├── project.godot
├── assets/
│   ├── models/
│   │   └── L_龙盘旋.glb              # 基础带骨模型（94骨骼）
│   └── anims/                        # 存放 retarget_dragon.py 切出的 P0/P1 动作
│       ├── Idle_Base.glb
│       ├── Move_Approach.glb
│       ├── Atk_Bite.glb
│       ├── Atk_TailSweep.glb
│       ├── Recovery_Pant.glb
│       └── Stagger_Down.glb
├── configs/
│   └── state_configs.json            # 保存各状态的混合时间、倍速与帧区间标记
├── scenes/
│   └── dragon_sandbox.tscn           # 主试映台场景
└── scripts/
    ├── dragon_sandbox.gd             # 主控脚本（状态机、热替换、帧调优）
    └── orbit_camera.gd               # 自由观察相机（旋转/缩放/平移）
```

---

## 二、 主场景节点树（`dragon_sandbox.tscn`）

```text
DragonSandbox (Node3D)
├── WorldEnvironment                  # 基础天空与环境光
├── DirectionalLight3D                # 主光源（开启阴影便于观察贴地高度）
├── FloorGrid (MeshInstance3D)        # 带米格刻度的参考地面（辅助判断滞空与位移）
├── OrbitCamera (Camera3D)            # 挂载 orbit_camera.gd
├── DragonRoot (Node3D)               # 实例化 L_龙盘旋.glb，内部自带 Skeleton3D 与 AnimationPlayer
├── AnimationTree                     # AnimPlayer 指向 DragonRoot 下的 AnimationPlayer
└── UI (CanvasLayer)
    ├── LeftPanel (VBoxContainer)     # 状态节点聚焦区：P0/P1 状态按钮组 + 当前激活状态高亮
    ├── RightPanel (VBoxContainer)    # 参数调优区：xfade_time、play_rate、前摇/判定/后摇帧输入、保存JSON按钮
    └── BottomBar (HBoxContainer)     # 时间轴区：播放/暂停、上一帧/下一帧、帧进度滑块、当前帧/总帧数显示
```

---

## 三、 状态机节点与过渡规则（P0 最小闭环）

在 `AnimationTree` 中使用 `AnimationNodeStateMachine` 作为根节点，初始化时通过代码自动注册以下节点与连线：

| 状态节点 | 循环 | 默认跳转目标 | 建议初始 `xfade_time` | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `Idle_Base` | 是 | 任意状态 | `0.20s` | 基准待机锚点，所有单次攻击播完默认自动回流到此节点 |
| `Move_Approach` | 是 | `Idle_Base` / `Atk_Bite` | `0.20s` | 游走接近，测试“游走切出招”的惯性衔接 |
| `Atk_Bite` | 否 | `Recovery_Pant` / `Idle_Base` | `0.15s` | 前扑咬击，可切换“直接回待机”或“派生喘息” |
| `Atk_TailSweep` | 否 | `Idle_Base` | `0.15s` | 侧后方甩尾 |
| `Recovery_Pant` | 否 | `Idle_Base` / `Stagger_Down` | `0.25s` | 低头喘息破绽窗口 |
| `Stagger_Down` | 否 | `Idle_Base` | `0.20s` | 破防倒地硬直与恢复 |

* **节点聚焦切换方式**：点击左侧面板的任意状态按钮时，调用 `state_playback.travel(target_state)`，Godot 会按连线上的 `xfade_time` 自动完成动作融合过渡；若需测试强制打断效果，提供【强制硬切 `start()`】开关用于对比差异。

---

## 四、 核心功能实现骨架（GDScript 关键逻辑）

### 1. 运行时拖放 `.glb` 热替换动画轨道

无需在编辑器内反复重新导入资源，直接将外部 `retarget_dragon.py` 产出的 `.glb` 拖进 Godot 运行窗口，即可替换当前选中状态的动画：

```gdscript
func _ready() -> void:
    get_viewport().files_dropped.connect(_on_files_dropped)

func _on_files_dropped(files: PackedStringArray) -> void:
    if files.is_empty():
        return
    var path := files[0]
    if not path.to_lower().ends_with(".glb"):
        return

    var gltf := GLTFDocument.new()
    var state := GLTFState.new()
    var err := gltf.append_from_file(path, state)
    if err != OK:
        push_error("GLB 解析失败: %s" % path)
        return

    var imported_scene := gltf.generate_scene(state)
    var imported_anim_player := _find_anim_player(imported_scene)
    if imported_anim_player == null:
        imported_scene.queue_free()
        return

    var anim_list := imported_anim_player.get_animation_list()
    if anim_list.size() > 0:
        var new_anim := imported_anim_player.get_animation(anim_list[0]).duplicate()
        var lib := anim_player.get_animation_library("")
        # 将新动画覆盖到当前选中的状态名上
        if lib.has_animation(current_selected_state):
            lib.remove_animation(current_selected_state)
        lib.add_animation(current_selected_state, new_anim)
        _refresh_timeline_bounds()

    imported_scene.queue_free()
```

### 2. 逐帧步进与参数持久化

* **逐帧微调**：在 UI 点击【暂停】后，临时关闭 `AnimationTree.active = false`，通过 `anim_player.assigned_animation = current_selected_state` 与 `anim_player.seek(target_frame / fps, true)` 实现逐帧精确定格。恢复播放时重新开启 `AnimationTree.active = true`。
* **动态调整混合时间**：拖动右侧 `xfade_time` 滑块时，实时更新 `AnimationNodeStateMachine` 对应 `Transition` 对象的 `xfade_time` 属性。
* **配置落盘**：点击【保存配置】将每个状态的以下字段写入 `configs/state_configs.json`：

```json
{
  "Atk_Bite": {
    "glb_source": "assets/anims/Atk_Bite.glb",
    "xfade_time": 0.15,
    "play_rate": 1.0,
    "windup_end_frame": 14,
    "hitbox_start_frame": 15,
    "hitbox_end_frame": 22,
    "recovery_start_frame": 23
  }
}
```

---

## 五、 验收标准

1. `L_龙盘旋.glb` 在参考网格地面上正常渲染贴图与 94 根骨骼动画，自由相机可无遮挡旋转缩放。
2. 点击左侧状态按钮可通过 `AnimationTree` 平滑切换动画，修改 `xfade_time` 后再次切换能直观看到过渡差异。
3. 从 Windows 资源管理器直接拖入一个新的 `.glb` 动作文件到运行窗口，可立即热替换当前选中状态的动画并播放。
4. 暂停时可通过时间轴滑块或单帧步进按钮精确停在指定帧，并成功导出 `state_configs.json`。
