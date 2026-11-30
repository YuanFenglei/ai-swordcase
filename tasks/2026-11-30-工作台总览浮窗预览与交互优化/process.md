# 任务：万剑匣工作台总览浮窗预览与交互优化

1. **归属**：[万剑匣工作台](../../功能/万剑匣工作台/README.md)
2. **本轮范围**：调整总览卡片、只读预览浮窗和右键返回交互。

## 过程记录

1. **[决策-01]** 点击总览卡片打开约占页面 70% 面积的只读浮窗。窗内链接逐层压栈，右键返回上一层或收起，卡片按钮直接打开文档标签页。
2. **[决策-02]** 总览卡片默认移除「刚刚变动」。原有 live 状态没有消退机制，部分卡片长期常亮。
3. 浮窗尺寸定为 `84vw × 84vh`，约占面积 70.6%，各层独立保存分区状态。
4. **[纠偏]** 初版在窗内点链接会重绘整页并重播缩放动画，像「弹窗里接弹窗」。改为固定容器，仅首次打开时播放动画。`syncPreviewModalInPlace` 原地更新链接、分区和右键返回的内容，顶栏层级角标同步精简。
5. **[验收]** 单文件构建生成 773.8 KiB 的 `dist/app.html` 与 `dist/server.cjs`。原任务的 `_local/verify_bundle.mjs` 单元与产物断言通过。
6. **[下一步]** 在 Antigravity 中复核浮窗堆栈、原地切换及右键返回的手感和视觉效果。
7. **[状态]** 待验收

## 已改范围

- [.agents/plugins/wanjian-workbench/web/widgets.js](../../.agents/plugins/wanjian-workbench/web/widgets.js)
- [.agents/plugins/wanjian-workbench/web/app.js](../../.agents/plugins/wanjian-workbench/web/app.js)
- [.agents/plugins/wanjian-workbench/web/styles.css](../../.agents/plugins/wanjian-workbench/web/styles.css)
- [.agents/plugins/wanjian-workbench/dist/app.html](../../.agents/plugins/wanjian-workbench/dist/app.html)
- [.agents/plugins/wanjian-workbench/dist/server.cjs](../../.agents/plugins/wanjian-workbench/dist/server.cjs)
- [任务记录](process.md)
