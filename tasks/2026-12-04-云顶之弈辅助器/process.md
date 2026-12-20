归属: projects/云顶之弈辅助器
本轮范围: 新建 `projects/云顶之弈辅助器/`，放入 S19 静态数据与非单人羁绊组合计算器。

1. **[状态]** 进行中：创建项目目录 `projects/云顶之弈辅助器/`，迁入已拉取的 DataTFT S19 全量静态数据 `data/s19_data.json`。
2. 编写可配置参数的羁绊组合计算器 `trait_calculator.py`（支持指定必选核心弈子、最小 4/5 费坦克数、目标人口与目标非单人羁绊数、是否排除前置解锁弈子）。
3. **[验收]** 本地实测 `trait_calculator.py --eval` 与 `--min-45-tanks 2` 均通过，9 人口双 4/5 费坦克方案（`贾克斯,泽丽,卢锡安,加里奥,伊泽瑞尔,斯维因,梅尔,蕾欧娜,蒙多医生`）准确输出 9 个非单人羁绊。
4. **[状态]** 待验收

## 已改范围
- [projects/云顶之弈辅助器/README.md](../../projects/云顶之弈辅助器/README.md)
- [projects/云顶之弈辅助器/data/s19_data.json](../../projects/云顶之弈辅助器/data/s19_data.json)
- [projects/云顶之弈辅助器/trait_calculator.py](../../projects/云顶之弈辅助器/trait_calculator.py)
