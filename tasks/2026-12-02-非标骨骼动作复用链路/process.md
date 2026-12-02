# 非标骨骼动作复用链路

归属：龙型boss / 非标骨骼动作管线
工作副本：`I:\怀旧服主干\Sword3-products\trunk\项目大脑\用户\luoyuan1\临时脚本\_云裂\动作链路验证\`
本轮范围：打通 `L_龙盘旋.Mesh` → 标准 `.glb` ↔ 免费开源 CC0 3D 动作库 → 非标骨骼重映射 → 原生 `.Ani` + 带动画 `.glb` + 本地 HTML 预览，并完成多案例视觉验收。

1. **[状态]** 进行中
2. **[决策-1]** 用户确认目标为打通「已绑骨 `.Mesh` 转换可复用格式 + 复用网上免费动作素材驱动骨骼」的快速出动作链路，并派子 Agent 审查视觉效果。
3. 从开源 CC0 仓库 `Mesh2Motion` 下载 `snake` 与 `dragon` 共 16 个 `.glb` 资产至 `sources/`，并用 `tools/decompress_meshopt.mjs` 解压 `EXT_meshopt_compression` 压缩轨道。
4. 编写 `tools/glb_io.py` 与 `tools/s3_mesh_codec.py`，将 `L_龙盘旋.Mesh` 导出为标准带骨骼与贴图的 `exports/L_龙盘旋.glb`（5386 顶点、6751 面、94 骨骼，`min`/`max` 完整）。
5. **[验收]** 编写通用非标骨骼重映射引擎 `tools/retarget_dragon.py`，跑通 `龙_蛇形蜿蜒游动`（`sidewinding.glb`）、`龙_灵动舞动`（`dance.glb`）、`龙_四肢咆哮`（`roar.glb`）3 个案例，全部通过 `.Ani` 二进制回读校验（关节误差 `< 0.5`，主链骨长误差 `< 0.1`）及 Playwright 无头 Chrome 加载无报错（`window.textureReady === true`）。
6. 经两轮独立视觉审查子 Agent 对照纠偏，修复正侧视压缩横向 S 波、相机过远及 `roar` 振幅限制过严问题；实测确认 `snake` 长链动作极契合东方龙游动舞动，`dragon` 动作适合做抬头咆哮/攻击叠加。
7. **[状态]** 待验收

## 已改范围
- [process.md](process.md)
- [decompress_meshopt.mjs](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/tools/decompress_meshopt.mjs)
- [glb_io.py](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/tools/glb_io.py)
- [s3_mesh_codec.py](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/tools/s3_mesh_codec.py)
- [retarget_dragon.py](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/tools/retarget_dragon.py)
- [render_sheets.py](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/tools/render_sheets.py)
- [L_龙盘旋.glb](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/exports/L_龙盘旋.glb)

8. **[状态]** 进行中
9. **[决策-2]** 用户反馈 2 秒短动作过于简单，要求复用链路对接其他素材网获取 5–10 秒以上长动作；转入 AllenAI Objaverse 公开 CC 3D 库获取 `Chinese_dragon_57s.glb`（57.5s）与 `Eastern_dragon_4s.glb`（4.0s）。
10. 下载 Objaverse `Chinese_dragon_57s.glb`（21.20 MB，273 骨骼，57.50s）与 `Eastern_dragon_4s.glb`（11.67 MB，103 骨骼，4.00s）至 `sources/objaverse/`；编写 `tools/analyze_objaverse.py` 完成 57.5s 动作分布扫描并输出 `_obja_57s_总览.jpg`。
11. 升级 `tools/retarget_dragon.py`：加入 SVD 去缩放正交化、自动坐标系对齐、`curve`/`delta` 双模式（`curve` 模式以世界 `+Y` 为基准防翻肚皮）、`--start`/`--duration`/`--loops`/`--root-scale` 长动作切片参数；升级 `tools/s3_mesh_codec.py` 取景留白（`span * 1.04`）。
12. **[验收]** 从 `Chinese_dragon_57s.glb` 截取 `t=28.0..38.0s` 生成 `龙_长镜头腾跃_10秒`（301 帧 / 10.0s），通过 `.Ani` 二进制回读断言（关节误差 `< 0.5`，主链骨长误差 `< 0.1`），生成 `.glb`、`.html`、`16帧.jpg` 与 `.mp4`，并经独立审查子 Agent 复核确认消除翻肚皮、动作连贯饱满通过验收。
13. **[状态]** 待验收

### 补充已改/新增文件
- [analyze_objaverse.py](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/tools/analyze_objaverse.py)
- [render_long_cases.py](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/tools/render_long_cases.py)
- [龙_长镜头腾跃_10秒.mp4](file:///I:/怀旧服主干/Sword3-products/trunk/项目大脑/用户/luoyuan1/临时脚本/_云裂/动作链路验证/exports/龙_长镜头腾跃_10秒.mp4)
