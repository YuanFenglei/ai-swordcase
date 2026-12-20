**[进行中]** 对比四种动作来源。核对脚本与来源，以项目青龙 GLB 同机位抽样、支撑位移和节拍验收。脚本放 _local，结果放 outputs。
**[待验收]** [四格录像](outputs/compare.mp4) · [抽帧](outputs/frames.jpg) · [测量脚本](_local/check.py)。121 帧全部解码，抽看 8 个时刻。按头至尾主链初始长度归一，30 Hz 同比例固定斜视，各格独立居中，短片停在末帧。黄头、橙尾、粉左腕、白其余支点。仅评骨架，未测蒙皮碰撞与实机融合。
- [项目](../../projects/龙型boss/sandbox/) assets/prompt_anims 和 assets/anims 下 Trans_SweepPrep 接 Atk_TailSweep。接点最大偏差均小于 0.000001 体长。攻击段 A 尾端高度几乎不变，四支点锁定。B 前腕离初始位置最大 11.27%、11.01%。[蓄扫选段第9项](../2026-12-02-Godot龙形Boss状态机试映台/_local/transition_ref/过渡动作规格与选段.md) 为视频 170.1–172.6 秒和三维 Atk_06 3.4–4.2 秒混合参考，攻击段由 author_clips.py 编排。B 蓄扫结束前尾端峰速 4.55 体长/秒，超过正扫 4.14，建议先修预备段。
- Atk_LeftClawSweep 左腕最大位移 7.39%，头 1.82%，其余三支点低于 0.01%。建议保留支撑，加强躯干带动。atk09_compare/baked/Atk_06_Local 3–7 秒头与尾垂直范围 26%、31%，适合大范围动作。四格不构成同招四路线实验。
