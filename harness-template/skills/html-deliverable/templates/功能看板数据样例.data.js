/* 功能看板数据（样例）。复制为 功能/{功能名}/看板.data.js 后填写；右侧是纯 JSON。
 * 这是 .js 而不是 .json：浏览器 file:// 下禁止 fetch 本地 JSON。
 * 日常更新只改本文件（Edit 精确替换）；引擎与 看板.html 外壳不动。
 */
window.BOARD_DATA = {
  meta: {
    feature: "功能名",
    status: "一句话当前状态",
    updated: "2026-08-19",
    source: "进度口径：本文件为唯一权威；条目是子功能或 bug，不是 task 流水"
  },
  overview: {
    positioning: "一句话功能定位：解决什么、面向谁、能力边界",
    requirements: [
      "核心需求 1：可验收的要点",
      "核心需求 2：可验收的要点"
    ]
  },
  progress: {
    todo: [
      {title: "子功能名", kind: "feature", note: "从需求拆出，不是 task 名"},
      {title: "某缺陷", kind: "bug", note: "与子功能分列，同属待办"}
    ],
    doing: [
      {title: "进行中事项标题", since: "2026-08-19", note: "说明（可选）"}
    ],
    done: [
      {title: "已完成事项标题", date: "2026-08-19", task: "tasks/任务目录/", note: "结论摘要（可选）"}
    ]
  },
  arch: {
    nodes: [
      {id: "n1", label: "模块 A", col: 0, row: 0, desc: "职责、输入输出、不能跨的边界"},
      {id: "n2", label: "模块 B", col: 1, row: 0, desc: "职责、输入输出、不能跨的边界"},
      {id: "n3", label: "模块 C", col: 1, row: 1, desc: "职责、输入输出、不能跨的边界"}
    ],
    edges: [
      {from: "n1", to: "n2", label: "调用"},
      {from: "n1", to: "n3"}
    ]
  },
  flows: [
    {name: "核心流程", steps: [
      {title: "第一步", desc: "该步做什么、命中哪条约束"},
      {title: "第二步", desc: "该步做什么、命中哪条约束"}
    ]}
  ],
  // 页签分类：不写 nav = figure 模式（页签按 结构/行为/决策 分组，单功能看板用）。
  // 聚合多功能的看板（如 系统总架构）才用 feature 模式：
  //   nav: {groupBy: "feature", defaultFeature: "公共底图"},
  // 并给 c4/behavior/decision 的 pages 条目加 feature: "核心模块" 这类组名（组序按首现）。
  c4: {
    source: "",
    pages: []
  },
  behavior: {
    source: "",
    pages: []
  },
  decision: {
    source: "",
    pages: []
  },
  footer: "本页为功能进度唯一权威展示；数据来自本文件，禁止编造示意数据。"
};
