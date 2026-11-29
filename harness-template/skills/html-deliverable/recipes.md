# HTML 交付件写法

从 SKILL.md 点读。下面是可直接改的最小模式，不要引入库。

## 1. 数据与渲染分离

页面里只维护一份数据，JS 生成 DOM。后续更新只改 `DATA`，再整页发给 `artifact`。

```html
<style>
  /* 一个 style 块。颜色、间距按内容定，不要再套第二份皮肤。 */
  .toolbar button[aria-pressed="true"] { font-weight: 700; }
  .card { cursor: pointer; }
</style>
<h1>对照项</h1>
<div class="toolbar" id="filters"></div>
<div id="grid"></div>
<div id="detail" hidden></div>
<script>
(function () {
  var DATA = [
    {id: "a", layer: "skill", title: "交互演示", status: "partial", why: "..."}
  ];
  var filter = "all";
  var el = {
    filters: document.getElementById("filters"),
    grid: document.getElementById("grid"),
    detail: document.getElementById("detail")
  };
  function rows() {
    return DATA.filter(function (x) { return filter === "all" || x.layer === filter; });
  }
  function render() {
    el.grid.innerHTML = rows().map(function (x) {
      return '<button type="button" class="card" data-id="' + x.id + '">' +
        x.title + "</button>";
    }).join("");
  }
  el.grid.addEventListener("click", function (e) {
    var id = e.target.getAttribute("data-id");
    if (!id) return;
    var x = DATA.filter(function (i) { return i.id === id; })[0];
    el.detail.hidden = false;
    el.detail.textContent = x.why;
  });
  render();
})();
</script>
```

数据必须人能读、人能改。不要 gzip、base64、minify 后塞进页面。

## 2. 探索器：筛选 + 下钻

- 筛选改变的是 `DATA` 的视图，不是再生成一套 HTML。
- 列表只显示标题/状态；细节放到下钻面板。
- 超过约 20 条必须能搜或能筛。不要用一张静态表硬撑。

适合：测试证据、UI 节点、选项对比、跑次记录。字段用本域名字（`atom`、`evidence`、`pid`），不要用论文站点的 `prompt`/`judge` 硬套。

## 3. 演示：逐步走查

用 `step` 数组 + 当前下标。按钮只改下标并重绘，不要为每一步复制一块 DOM。

```javascript
var STEPS = [
  {title: "观测", body: "先取最新 snapshot/state/event"},
  {title: "决策", body: "只保留一个候选节点"},
  {title: "执行", body: "派发单个 atom_*"},
  {title: "验证", body: "用独立证据判定，L0 回执不算成功"}
];
var i = 0;
function draw() {
  document.getElementById("step-title").textContent = STEPS[i].title;
  document.getElementById("step-body").textContent = STEPS[i].body;
  document.getElementById("prev").disabled = i === 0;
  document.getElementById("next").disabled = i === STEPS.length - 1;
}
```

适合：系统怎么跑、一次编排闭环、登录/进游戏链路。读者必须能前进一步、后退一步。

## 4. 无 CDN 图表

用 SVG。数据仍来自 `DATA`。下面是柱状图骨架：

```javascript
function bars(series, max) {
  var w = 480, h = 160, gap = 8;
  var bw = (w - gap * (series.length + 1)) / series.length;
  return '<svg viewBox="0 0 ' + w + ' ' + h + '" role="img">' +
    series.map(function (s, i) {
      var bh = max ? (s.v / max) * (h - 24) : 0;
      var x = gap + i * (bw + gap);
      var y = h - 16 - bh;
      return '<rect x="' + x + '" y="' + y + '" width="' + bw +
        '" height="' + bh + '"></rect>' +
        '<text x="' + (x + bw / 2) + '" y="' + (h - 4) +
        '" text-anchor="middle">' + s.label + "</text>";
    }).join("") + "</svg>";
}
```

折线用 `polyline`；多系列加图例。坐标轴要有单位和标题。明细仍用下钻，不要在图下再贴同等大小的表。

## 活文档骨架

第一次调用只发结构：

```html
<h1>任务名 · 活文档</h1>
<p class="meta">职责：探索器 · 随证据更新同一 URL</p>
<section id="now"><h2>当前结论</h2><p>尚未取证</p></section>
<section id="evidence"><h2>证据</h2><div id="grid"></div></section>
<script>var DATA = []; /* 后续只往这里追加 */</script>
```

之后每次更新：往 `DATA` 追加一条真实证据，重写「当前结论」，整页再发。不要新建第二个 artifact。

## 原理走查

模块列表来自数据。点击某模块时，高亮对应箭头/节点，并在旁路显示职责和边界。不要只放一张静态 SVG 配长文。

## 5. 功能看板（落盘）

固定模板 + 只编数据，共三个文件，分工如下：

| 文件 | 位置 | 谁改 |
| --- | --- | --- |
| [功能看板引擎.js](templates/功能看板引擎.js) | skill 模板目录 | 只有改渲染 / 样式时才动；全功能共用，改一次全部看板生效 |
| [功能看板模板.html](templates/功能看板模板.html) | 复制为 `功能/{功能名}/看板.html` | 固定外壳：依次引入数据与引擎；建好不动 |
| [功能看板数据样例.data.js](templates/功能看板数据样例.data.js) | 复制为 `功能/{功能名}/看板.data.js` | **AI 唯一编辑对象**：`window.BOARD_DATA = {...}`，右侧纯 JSON |

新建：复制模板与数据样例到功能目录，按模板内注释把引擎 src 改成相对路径 `../../skills/html-deliverable/templates/功能看板引擎.js`。数据用 .js 不用 .json：`file://` 下浏览器禁止 fetch 本地 JSON。模板本身可直接双击预览（src 指向同目录样例与引擎）。

`BOARD_DATA` 结构：

- `meta`：`feature`（功能名）、`status`（一句话当前状态，渲染为进度上方独立状态条）、`updated`（最近更新日期）、`source`（数据口径声明）。
- `overview`（可选，置顶块）：`positioning`（一句话功能定位：解决什么、面向谁、能力边界）、`requirements`（核心需求字符串数组，渲染为列表）。缺失时整块不渲染，旧数据仍可用。
- `progress`：`todo` / `doing` / `done` 三个数组。条目 `title` 必填，对应需求分析拆出的**子功能**或 **bug**，不是 task 名。`kind` 为 `"feature"`（子功能）或 `"bug"`，缺省视为 `"feature"`。`note`、`date`、`since` 可选；`task` 只作绑定指针。待办栏由引擎拆成「子功能」「Bug」两区，虽都是待做但分开展示。条目默认只显标题，点击展开详情；列内超高滚动。「已完成」按时间倒序排。禁止为同一子功能的设计、实施各写一条。
- `arch.nodes`：`{id, label, col, row, desc}`；`col`/`row` 是网格坐标（从 0 起，列左到右、行上到下），布局不用算法，直接看数据。`arch.edges`：`{from, to, label?}`，按节点 `id` 连。
- `flows`：`[{name, steps:[{title, desc}]}]`；多条流程用顶部芯片切换。
- `nav`（可选，页签分类）：`groupBy` 缺省为 `figure`——页签一级按 结构 → 行为 → 决策 分组（单功能看板用）。写 `groupBy: "feature"` 时按功能分组：`pages[]` 条目加 `feature` 字段归组（组序按首现），未写的归入 `defaultFeature`（不写则「公共」）；系统总架构这类聚合多功能的看板用，组内二级页签附段别小标签。两种模式不并存。
- `c4` / `behavior` / `decision`（均可选）：`source` 为对应 Markdown 文件名；`pages` 为 `{id, title, scope, conclusion, src, legend, evidence, seeAlso?, feature?}` 数组。`src` 是相对 `看板.html` 的 PlantUML SVG 路径，可以指向其它功能目录里已渲好的同一张图。写 `pages` 前必须先跑 `render_c4_plantuml.py --json`；该页已建模则 `src` 不得为空，且相对 `看板.html` 的文件必须存在。不要先查 `PLANTUML_JAR`：空环境变量不等于本机无 jar，脚本会搜 VS Code/Cursor 的 `jebbs.plantuml` 扩展。`seeAlso` 为 `{href, label}` 数组，渲染成可点击的相对路径（含 `#page=`）；禁止 http/https。`feature` 只在 `nav.groupBy="feature"` 时生效。`legend` 与 `evidence` 必须是字符串数组；引擎对旧数据里的单字符串做兼容，但仍应按数组写。有任一段非空 `pages` 时引擎变成静态网站：默认 `#page=flow`（进度+流程），其后每张图一页，顶部两级页签（分类模式见 `nav`）。空数组或省略时该段不出现；三段都空则保持旧单页（含网格 `arch`）。`id` 在三段之间不得重复。决策默认只放关系图，不把每条 ADR 拆页。
- `footer`：页脚一句话（数据口径、权威声明）。

硬规则沿用 SKILL.md：无网络请求（引擎为同仓本地相对路径）、页面只读；架构图/流程图点击只改页内视图（显示 `desc`），不得假定能回到 Agent。
