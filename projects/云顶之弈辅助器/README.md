# 云顶之弈辅助器（S19 棱彩音乐盛典）

> 基于 DataTFT S19 静态数据构建的本地羁绊查询与拼多多阵容计算器。

## 目录结构

- [data/s19_data.json](data/s19_data.json)：S19 全量静态数据（94 名弈子、35 个种族/主题、14 个职业、装备与强化符文）。
- [trait_calculator.py](trait_calculator.py)：本地羁绊统计与【非单人羁绊】组合穷举计算器。

## 快速使用

```bash
# 默认：9人口、锁核心（贾克斯+泽丽）+ 2名爵士乐 + 至少1名4/5费坦克，凑>=9个非单人羁绊（解锁史密奇）
python trait_calculator.py

# 要求至少 2 名 4/5 费坦克
python trait_calculator.py --min-45-tanks 2

# 自定义必选弈子与目标羁绊数
python trait_calculator.py --core 贾克斯,泽丽,卢锡安,加里奥 --pop 9 --target-traits 9 --min-45-tanks 1

# 仅查看一组指定阵容的激活羁绊明细
python trait_calculator.py --eval 贾克斯,泽丽,卢锡安,加里奥,蕾欧娜,蒙多医生,斯维因,梅尔,伊泽瑞尔
```
