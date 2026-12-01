# 《随缘》五关微战棋像素 Demo

1. **归属**：[《随缘》](../../projects/随缘/canon.md)
2. **本轮范围**：提取原像素战棋可复用资产并实现《随缘》5 关微战棋像素 Demo（战法牧骑弓 + 敌重甲/刺客 + 平原/河流/沼泽/草原/城墙）。

## 过程记录

1. **[状态]** 进行中
2. **[决策-01]** 战斗操作形态采用战前 `4×4` 阵地布阵 + 备选技能切换 + 明牌索敌预测，开战后纯自动推演（支持暂停/单步/1×2×4×倍速/一键重置回战前）。
3. **[决策-02]** 确定性状态机负责行动顺位、四步索敌、A*寻路、ZOC拦截与技能决策；命中与必杀保留随机性（专用种子），基础克制链提供 `+30%` 命中，草原格提供 `+30%` 回避（刺客额外 `+15%`），沼泽格施加 `Spd -4`。
4. **[决策-03]** 棋盘采用横向 10 列 × 4 行布局（左 4×4 我方朝右，中 2 列地形带，右 4×4 敌方朝左），单格 `72×72` 像素。
5. **[决策-04]** 美术资产提取原项目 `units.png`（3 职业）与 `enemies.png`（4 职业），跳过存在原画版权风险的四英雄图集；新生成我方突击骑兵、我方战地牧师与敌方暗影刺客 3 套 4 帧动作表，并统一规范化为 `256×64`（`4×64×64` 帧）。
6. **[验收]** `python projects/随缘/demo/tools/build_sprites.py` 已规范化全部 10 个职业精灵表为 `256×64`（`4×64×64` 帧、二值透明 `0/255`、脚底基线 `y=60`、≤32 色），并经 `sprite_contact_sheet.png` 目视复核。
7. **[验收]** `python -m pytest projects/随缘/demo/tests/test_demo.py -v` 全部 12 项通过（5.41s），覆盖 5 关合法性与可通关性、确定性状态机、五大地形（平原/河流/沼泽/草原/城墙）、ZOC 拦截、PP 交互权、克制链命中必杀与无头 UI 截图冒烟。
8. **[下一步]** 制作人双击 `projects/随缘/demo/启动游戏.cmd` 试玩体验第 1–5 关并确认验收。
9. **[状态]** 待验收
10. **[状态]** 进行中
11. **[决策-05]** 按试玩反馈推进 3 项交互与系统改进：1) 战前站位改为左键点击选中、按住抓取移动拖拽、松开确认落位或与友军互换，且互换后保持原选中单位不切换；2) 默认待机保持静止站姿 `frame=0`，推演时严格先播移动后播 Action 动作；3) 新增战斗内经验获取、升级事件与自由属性加点弹窗（含推荐分配与胜场跨关继承）。
12. **[验收]** `python -m pytest projects/随缘/demo/tests/test_demo.py -v` 全部 15 项通过（含原 12 项契约回归与新增拖拽换位/静置与动作时序/战中升级加点 3 项测试），并经 `_local/prep_drag_preview.png` 与 `_local/levelup_modal_preview.png` 目视复核排版无遮挡。
13. **[下一步]** 制作人双击 `projects/随缘/demo/启动游戏.cmd` 试玩复核战前拖拽布阵、行动动画时序与战斗升级加点界面后确认验收。
14. **[状态]** 待验收
15. **[状态]** 进行中
16. **[决策-06]** 升级机制改为火焰纹章式「按职业成长率随机自动成长」：取消全部手动加点入口与自由属性点，升级时弹窗展示各项成长率判定结果（`+1` 跳点高亮）；取消过关额外经验/属性点奖励。
17. **[验收]** `python -m pytest projects/随缘/demo/tests/test_demo.py -v` 全部 15 项通过（5.98s），覆盖原 12 项契约回归与火纹成长率自动跳点、无手动加点入口及过关零额外属性奖励断言，并经 `_local/levelup_fe_auto_preview.png` 目视复核排版清晰。
18. **[下一步]** 制作人双击 `projects/随缘/demo/启动游戏.cmd` 试玩复核火纹式自动随机升级弹窗与成长曲线后确认验收。
19. **[状态]** 待验收
20. **[状态]** 进行中
21. **[决策-07]** 优化战斗攻击与受击表现同步：将音效、飘字、血条扣血动画（含残影缓动且右侧详情面板同步表现层血量）、受击方程序化受击动画（受击击退抖动 + 轮廓内闪白）与命中顿帧/轻度微震统一对齐到攻击砍中瞬间，保持 `engine.py` 规则层与既有测试契约不变。
22. **[验收]** `uv run --offline --with pygame --with pytest pytest projects/随缘/demo/tests/test_demo.py -v` 全部 17 项通过（9.14s，含原 15 项零改动契约回归 + 新增 2 项命中同步/轮廓闪白/血条残影/顿帧/MISS 回归）；已复核 `_local/hit_feedback_preview.png`，闪白严格贴合像素轮廓无白块、棋盘与右侧面板血条残影同步清晰。
23. **[下一步]** 制作人双击 `projects/随缘/demo/启动游戏.cmd` 试玩复核攻击命中同步、受击动画与顿帧手感；同时待拍板 AI 索敌避险方案后决定是否继续迭代。
24. **[状态]** 待验收
25. **[状态]** 进行中
26. **[根因]** 系统默认 Python 3.13.7 未安装 `pygame`（仅 `uv` 本地缓存存在 `pygame==2.6.1`），而 `启动游戏.cmd` 与 `启动游戏.pyw` 直接调用系统 `python main.py`，导致双击启动报 `ModuleNotFoundError: No module named 'pygame'`。
27. **[验收]** 为 `启动游戏.cmd` 与 `启动游戏.pyw` 增加环境自动兜底（`.venv` → 全局 `python` → `uv run --offline --with pygame==2.6.1` → `uv run --with pygame==2.6.1`）；在系统 Python 无 `pygame` 环境下实测 `启动游戏.cmd --headless --stage 1 --frames 2` 与 `python 启动游戏.pyw --headless --stage 1 --frames 2` 均退出码 `0` 正常启动，且 `uv run --offline --with pygame --with pytest pytest projects/随缘/demo/tests/test_demo.py -v` 全部 17 项通过。
28. **[下一步]** 制作人直接双击 `projects/随缘/demo/启动游戏.cmd`（或 `启动游戏.pyw`）试玩复核启动与第 1–5 关体验后确认验收。
29. **[状态]** 待验收

## 已改范围

- [projects/随缘/demo/启动游戏.cmd](../../projects/随缘/demo/启动游戏.cmd)
- [projects/随缘/demo/启动游戏.pyw](../../projects/随缘/demo/启动游戏.pyw)
- [projects/随缘/demo/requirements.txt](../../projects/随缘/demo/requirements.txt)
- [projects/随缘/demo/data_classes.py](../../projects/随缘/demo/data_classes.py)
- [projects/随缘/demo/data_levels.py](../../projects/随缘/demo/data_levels.py)
- [projects/随缘/demo/engine.py](../../projects/随缘/demo/engine.py)
- [projects/随缘/demo/graphics.py](../../projects/随缘/demo/graphics.py)
- [projects/随缘/demo/main.py](../../projects/随缘/demo/main.py)
- [projects/随缘/demo/tools/build_sprites.py](../../projects/随缘/demo/tools/build_sprites.py)
- [projects/随缘/demo/assets/manifest.json](../../projects/随缘/demo/assets/manifest.json)
- [projects/随缘/demo/assets/sprite_contact_sheet.png](../../projects/随缘/demo/assets/sprite_contact_sheet.png)
- [projects/随缘/demo/tests/test_demo.py](../../projects/随缘/demo/tests/test_demo.py)
- [任务记录](process.md)
