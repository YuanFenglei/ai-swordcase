/* 功能总纲进度看板数据（唯一权威）。
 * 新增/移除功能时，同步更新 功能/Index.md「功能清单」与本文件 features[]，
 * 并运行 python skills/feature-overview/scripts/校验并同步总纲.py --check 校验一致性。
 */
window.BOARD_DATA = {
  meta: {
    feature: "功能总纲",
    status: "初始化完成（暂无登记功能）",
    updated: "2026-01-01",
    source: "权威清单：功能/Index.md；counts 由各功能子看板同步"
  },
  overview: {
    positioning: "跨任务复杂功能的一级总览与进度跳转入口。",
    requirements: [
      "每功能一张卡片，column 反映整体进度（todo / doing / done）",
      "horizon 表示目标期限（short / medium / long / pending），仅由用户明确指定",
      "counts 与子看板 progress 三栏数组长度保持一致（--sync 同步）"
    ]
  },
  features: [],
  footer: "本页仅展示功能清单级进度；子功能与 bug 细项见各功能自己的 看板.html。"
};
