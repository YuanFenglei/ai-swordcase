# 参考站：01.me 交互式项目页

写页前先对照这里。只偷**交互结构**，不偷配色、衬线字体、网格底、多路由 SPA。本仓交付件仍须自包含、禁 CDN。

索引：https://01.me/research/

## 按页面职责对照

| 本 skill 职责 | 参考页 | 偷什么 | 本仓对应 |
| --- | --- | --- | --- |
| 探索器 | [NameRank Explorer](https://01.me/research/namerank/#explorer) | 搜索 + 分群下拉 + 类别芯片；左列表右详情；点一条看原始 probe / 模型回复 / gold / 判定。文案是「不要只信图表」。 | 测试证据、UI 快照、atom 跑次 |
| 探索器 | [Interaction Scaling Explorer](https://01.me/research/interaction-scaling/) | 图/表切换；每条用例打开完整 draft → 仪器反馈 → 修订。数字声明来自真实日志。 | 真机验收矩阵、失败用例浏览 |
| 演示 | [PreAct Programs](https://01.me/research/PreAct/) | 选任务 → `run` / `‹ step ›` 逐步走状态机；右侧同步屏幕或校验条件。另有「成功 / 跑完但没做成 / 校验失败交还 Agent」三场景。 | atom 编排、Playbook replay、登录链路 |
| 演示 | [RLVP](https://01.me/research/rlvp/) | 卡片里「Take the next step / Reset」可点；下面是真实评估用例列表，点开看逐步动作和违规点。 | 规则检查、失败路径对比 |
| 原理走查 | [PreAct 首页图](https://01.me/research/PreAct/) | 可点的节点图（find / replay / agent / compile），图例说明每条边。先让人看懂结构，再给程序。 | MCP 金字塔、Probe 分层 |
| 原理走查 | [programmable-kv](https://01.me/research/programmable-kv/) | 用可切换的「四种改法」演示同一机制；声明每张图来自发表结果，不是手绘示意。 | 读表链路、镜头障碍、KV/缓存类排查 |
| 活文档 / 过程信号 | [Metronome](https://01.me/research/metronome/) | 顶部关键数字条；失败模式用 Play + 时间轴 scrub，而不是静态折线。章节：Workload / The cliff / The fix / Results。 | 崩溃复盘、延迟/内存/租约等过程指标 |

## 共同结构（各站都有）

1. **先给可操作的一块，再给长文。** NameRank 首页右侧 LIVE READOUT：点实体名，36 个点立刻变。PreAct 首页是节点图。不要先堆三段解释。
2. **图表下面必须能下钻到原始记录。** NameRank 点 Spike Lee 出现 36/36、点阵、再加载逐条回复。Interaction Scaling 写明「Every test case. Every model response.」
3. **分区导航，不是一篇 Markdown 滚到底。** `01 Instrument / 02 Findings / 03 Robustness / 04 Explorer` 或 `Problem / Programs / The check / Results`。
4. **图默认、表可选。** Interaction Scaling 每个结果都有 chart | table 切换。
5. **数据来自真实跑次。** 多站页脚写「regenerated from the run / extracted from result dumps」。禁止编造示意数字。

## 不要学的

- 他们的米色网格皮肤、深色网格皮肤、站点级字体。那是视觉规范，不是交付职责。
- 一次塞进几千条实体的完整 explorer。会话 artifact 用当前证据子集；全量数据放到 task 目录再筛。
- 外部图库、字体 CDN、多页面路由。HTML 交付件仍是单页自包含。
- 训练曲线仪表盘（RLVP/Metronome 里的 RL 指标）原样搬过来。只借「过程信号要能播、能拖、能对照」，字段用本仓的 deadline、lease、generation、L0/L1。
