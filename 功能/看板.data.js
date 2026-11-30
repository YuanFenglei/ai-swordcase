/* 功能总纲进度看板数据（唯一权威）。
 * 新增/移除功能时，同步更新 功能/Index.md「功能清单」与本文件 features[]。
 */
window.BOARD_DATA = {
  meta: {
    feature: "万剑匣 · 功能总纲",
    status: "已登记 1 个持续演进功能（万剑匣工作台）",
    updated: "2026-11-30",
    source: "权威清单：功能/Index.md；counts 与各功能子看板保持一致"
  },
  overview: {
    positioning: "万剑匣仓库跨任务持续演进功能的一级总览与进度入口。",
    requirements: [
      "每功能一张卡片，column 反映整体进度（todo / doing / done）",
      "horizon 表示目标期限（short / medium / long / pending），仅由用户明确指定",
      "counts 与子看板 progress 三栏数组长度保持一致"
    ]
  },
  features: [
    {
      id: "wanjian-workbench",
      dir: "万剑匣工作台/",
      title: "万剑匣工作台",
      column: "doing",
      horizon: "pending",
      board: "万剑匣工作台/看板.data.js",
      hub: "万剑匣工作台/README.md",
      summary: "Antigravity 工作区级 MCP App 插件：实时监听本地目录，以卡片墙与专属控件可视化呈现功能、Task、经验、Skill、Harness 模板与独立游戏世界书。",
      note: "任务草稿快照（载体 B）、.patch 差异预览与 Git 提交关联联动已完成打包验证，待实机复核。",
      counts: { todo: 2, doing: 0, done: 8 }
    }
  ],
  footer: "本页展示万剑匣仓库功能清单级进度；子功能与 bug 细项见各功能子目录 看板.data.js。"
};
