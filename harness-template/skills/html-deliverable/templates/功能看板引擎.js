/* 功能看板 固定渲染引擎（共用模板件）
 * 用法：页面先引入数据文件（window.BOARD_DATA = {...}），再引入本文件。
 * 日常维护只改各功能目录的 看板.data.js；本引擎与 看板.html 外壳不随进度修改。
 *
 * 静态网站分页（无服务器，file:// 可用）：
 *   默认页 = 进度 + 核心流程（#page=flow），其后每一张图一页（#page=<id>）
 *   顶部页签两级：一级选分类，二级列该类的图页；两种分类模式不并存
 *     figure（默认）：按图类型分组，结构(c4) → 行为(behavior) → 决策(decision)
 *     feature：数据 nav.groupBy="feature" 开启，按页面 feature 字段归功能组
 *               （系统总架构这类聚合多功能的看板用；二级页签里附段别小标签）
 *   图为 PlantUML 预渲染 SVG；空的段不出现在导航
 *   三段 pages 都空时行为与旧版相同（单页，含网格架构图）
 */
(function () {
  var DATA = window.BOARD_DATA;

  var css =
    'body{font:14px/1.6 "Microsoft YaHei","Segoe UI",sans-serif;margin:0 auto;max-width:1400px;padding:24px;color:#1f2933;background:#fafafa}' +
    'h1{font-size:22px;margin:0 0 4px}' +
    '.meta{color:#6b7280;font-size:12px;margin:0 0 14px}' +
    'h2{font-size:16px;margin:24px 0 10px;border-left:4px solid #2563eb;padding-left:8px}' +
    '.overview{background:#fff;border:1px solid #e5e7eb;border-radius:6px;padding:6px 16px 12px;margin:0 0 14px;font-size:13px}' +
    '.overview h2{margin:10px 0 6px}' +
    '.overview p{margin:0 0 8px;color:#374151}' +
    '.overview ul{margin:0;padding-left:20px}' +
    '.overview li{margin:2px 0;color:#374151}' +
    '.status{background:#eff6ff;border:1px solid #bfdbfe;border-left:4px solid #2563eb;border-radius:4px;padding:8px 12px;margin:0 0 14px;font-size:13px;color:#1e3a8a}' +
    '.status b{color:#1e40af}' +
    '.site-nav{margin:0 0 14px}' +
    '.nav-l1{display:flex;flex-wrap:wrap;gap:6px;margin:0 0 6px}' +
    '.nav-tab{border:1px solid #d1d5db;background:#fff;border-radius:999px;padding:4px 14px;cursor:pointer;font-size:13px;color:#1f2933}' +
    '.nav-tab .nav-n{margin-left:5px;font-size:11px;color:#9ca3af}' +
    '.nav-tab.on{background:#2563eb;color:#fff;border-color:#2563eb}' +
    '.nav-tab.on .nav-n{color:#dbeafe}' +
    '.nav-l2{display:flex;flex-wrap:wrap;align-items:center;gap:6px;background:#fff;border:1px solid #e5e7eb;border-radius:6px;padding:8px 10px}' +
    '.nav-l2:empty{display:none}' +
    '.nav-l2 a{border:1px solid #d1d5db;background:#fafafa;border-radius:999px;padding:3px 12px;text-decoration:none;color:#1f2933;font-size:13px}' +
    '.nav-l2 a:hover{border-color:#93c5fd;color:#1d4ed8}' +
    '.nav-l2 a[aria-current="page"]{background:#2563eb;color:#fff;border-color:#2563eb}' +
    '.nav-l2 .nav-sec{font-size:11px;color:#9ca3af;letter-spacing:.04em;margin:0 6px 0 2px}' +
    '.fig-kicker{display:inline-block;background:#eef2ff;color:#3730a3;border-radius:999px;padding:1px 8px;font-size:12px;margin-right:8px;vertical-align:middle}' +
    '.pager{display:flex;align-items:center;gap:12px;margin:16px 0;font-size:13px;color:#6b7280}' +
    '.pager button{border:1px solid #d1d5db;background:#fff;border-radius:4px;padding:4px 12px;cursor:pointer}' +
    '.pager button:disabled{opacity:.4;cursor:not-allowed}' +
    '.main{display:flex;gap:20px;align-items:flex-start}' +
    '.col-left{flex:1;min-width:0}' +
    '.col-right{flex:0 0 440px;min-width:0}' +
    '@media (max-width:980px){.main{flex-direction:column}.col-right{flex-basis:auto}}' +
    '.cols{display:flex;gap:10px;align-items:flex-start}' +
    '.col{flex:1;background:#fff;border:1px solid #e5e7eb;border-radius:6px;padding:8px 10px 10px;min-height:60px;max-height:520px;overflow-y:auto}' +
    '.col h3{font-size:13px;margin:0 0 6px;display:flex;justify-content:space-between;align-items:baseline;position:sticky;top:0;background:#fff;padding-bottom:4px}' +
    '.col h3 .n{color:#9ca3af;font-weight:400}' +
    '.col-todo h3{color:#b45309}.col-doing h3{color:#2563eb}.col-done h3{color:#047857}' +
    '.zone{margin:10px 0 4px}.zone:first-of-type{margin-top:4px}' +
    '.zone-h{font-size:11px;font-weight:600;letter-spacing:.04em;margin:0 0 4px}' +
    '.zone-feat .zone-h{color:#b45309}.zone-bug .zone-h{color:#b91c1c}' +
    '.kind{display:inline-block;font-size:10px;font-weight:400;margin-left:6px;padding:0 5px;border-radius:3px;vertical-align:middle}' +
    '.kind-bug{background:#fee2e2;color:#991b1b}.kind-feat{background:#ffedd5;color:#9a3412}' +
    '.item{border-top:1px dashed #e5e7eb;padding:6px 2px}' +
    '.item .t{font-weight:600;font-size:13px;cursor:pointer;user-select:none;display:flex;align-items:flex-start;gap:4px}' +
    '.item .t::before{content:"▸";color:#9ca3af;font-weight:400;flex:0 0 auto;transition:transform .15s}' +
    '.item.open .t::before{transform:rotate(90deg)}' +
    '.item .body{display:none;margin-top:5px;padding-left:18px}' +
    '.item.open .body{display:block}' +
    '.item .d{color:#6b7280;font-size:12px}' +
    '.item .k{color:#2563eb;font-size:12px;word-break:break-all}' +
    'svg{background:#fff;border:1px solid #e5e7eb;border-radius:6px;width:100%;height:auto;display:block}' +
    '.hit{cursor:pointer}.hit rect{fill:#eff6ff;stroke:#93c5fd}' +
    '.hit:hover rect,.hit.sel rect{fill:#dbeafe;stroke:#2563eb}' +
    '.hit text{font-size:12px;fill:#1f2933}' +
    '.detail{background:#fff;border:1px solid #e5e7eb;border-radius:6px;padding:10px 12px;margin-top:8px;font-size:13px;min-height:20px}' +
    '.detail b{color:#2563eb}' +
    '.chips{margin:0 0 8px}' +
    '.chips button{border:1px solid #d1d5db;background:#fff;border-radius:999px;padding:3px 12px;margin-right:6px;cursor:pointer;font-size:12px}' +
    '.chips button[aria-pressed="true"]{background:#2563eb;color:#fff;border-color:#2563eb}' +
    '.figwrap{position:relative;background:#0c1116;border:1px solid #e5e7eb;border-radius:8px;overflow:hidden;height:min(78vh,720px);cursor:grab;touch-action:none;user-select:none}' +
    '.figwrap:active{cursor:grabbing}' +
    '.figwrap img,.figwrap svg{position:absolute;left:0;top:0;transform-origin:0 0;max-width:none;height:auto;border:0;background:#fff;-webkit-user-drag:none;user-select:none;pointer-events:none}' +
    '.fig-tools{position:absolute;right:8px;top:8px;display:flex;gap:6px;z-index:2}' +
    '.fig-tools button{background:#fff;color:#1f2933;border:1px solid #d1d5db;border-radius:4px;padding:4px 8px;cursor:pointer;font-size:12px}' +
    '.c4-scope{color:#6b7280;font-size:13px}' +
    '.fig-links{margin:0 0 10px;font-size:13px}' +
    '.fig-links a{color:#2563eb}' +
    '.foot{color:#9ca3af;font-size:12px;margin-top:28px;border-top:1px solid #e5e7eb;padding-top:10px}';
  var style = document.createElement("style");
  style.textContent = css;
  document.head.appendChild(style);

  var root = document.createElement("div");
  root.innerHTML =
    '<h1 id="title"></h1><p class="meta" id="meta"></p>' +
    '<div class="overview" id="overview" hidden></div>' +
    '<div class="status" id="status" hidden></div>' +
    '<nav class="site-nav" id="site-nav" hidden></nav>' +
    '<div id="page-flow" class="page">' +
      '<div class="main">' +
        '<div class="col-left"><h2>进度</h2><div class="cols" id="progress"></div></div>' +
        '<div class="col-right"><h2>核心流程</h2><div class="chips" id="flow-chips"></div><div id="flow"></div><div class="detail" id="flow-detail">点击步骤查看说明。</div></div>' +
      '</div>' +
      '<div id="arch-block"><h2>架构图</h2><div id="arch"></div><div class="detail" id="arch-detail">点击模块查看职责与边界。</div></div>' +
    '</div>' +
    '<div id="page-c4" class="page" hidden>' +
      '<h2 id="c4-title"></h2>' +
      '<p class="c4-scope" id="c4-scope"></p>' +
      '<p id="c4-conclusion"></p>' +
      '<p class="fig-links" id="c4-links" hidden></p>' +
      '<div class="figwrap" id="c4-fig"></div>' +
      '<p class="meta" id="c4-hint">在图上滚动缩放，拖拽平移</p>' +
      '<div class="detail" id="c4-legend"></div>' +
      '<div class="detail" id="c4-evidence"></div>' +
    '</div>' +
    '<div class="pager" id="pager" hidden></div>' +
    '<p class="foot" id="foot"></p>';
  document.body.appendChild(root);

  var $ = function (id) { return document.getElementById(id); };
  if (!DATA) {
    $("title").textContent = "功能看板";
    $("meta").textContent = "未找到数据：请先在本文件之前引入 看板.data.js（window.BOARD_DATA）";
    return;
  }

  var esc = function (s) {
    return String(s == null ? "" : s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  };
  function hitG(ev, rootEl) {
    var t = ev.target;
    while (t && t !== rootEl) {
      if (t.classList && t.classList.contains("hit")) return t;
      t = t.parentNode;
    }
    return null;
  }

  document.title = "功能看板 · " + DATA.meta.feature;
  $("title").textContent = DATA.meta.feature + " · 功能看板";
  var metaParts = [];
  if (DATA.meta.updated) metaParts.push("更新：" + esc(DATA.meta.updated));
  if (DATA.meta.source) metaParts.push(esc(DATA.meta.source));
  $("meta").innerHTML = metaParts.join(" ｜ ");
  $("foot").textContent = DATA.footer || "";

  var ov = DATA.overview;
  if (ov && (ov.positioning || (ov.requirements && ov.requirements.length))) {
    var ovHtml = "";
    if (ov.positioning) ovHtml += '<h2>功能定位</h2><p>' + esc(ov.positioning) + '</p>';
    var reqs = ov.requirements || [];
    if (reqs.length) ovHtml += '<h2>核心需求</h2><ul>' + reqs.map(function (r) { return '<li>' + esc(r) + '</li>'; }).join('') + '</ul>';
    $("overview").innerHTML = ovHtml;
    $("overview").hidden = false;
  }

  if (DATA.meta.status) {
    $("status").innerHTML = '<b>状态：</b>' + esc(DATA.meta.status);
    $("status").hidden = false;
  }

  var COLS = [
    {key: "todo", name: "待办", cls: "col-todo"},
    {key: "doing", name: "进行中", cls: "col-doing"},
    {key: "done", name: "已完成", cls: "col-done"}
  ];
  function isBug(x) { return x && x.kind === "bug"; }
  function itemHtml(x, showKind) {
    var body = [];
    var sub = [];
    if (x.date) sub.push(esc(x.date));
    if (x.since) sub.push("自 " + esc(x.since));
    if (sub.length) body.push('<div class="d">' + sub.join(" ｜ ") + '</div>');
    if (x.task) body.push('<div class="k">' + esc(x.task) + '</div>');
    if (x.note) body.push('<div class="d">' + esc(x.note) + '</div>');
    var kind = isBug(x)
      ? '<span class="kind kind-bug">bug</span>'
      : (showKind && x.kind === "feature" ? '<span class="kind kind-feat">子功能</span>' : "");
    return '<div class="item"><div class="t">' + esc(x.title) + kind + '</div>' +
      '<div class="body">' + (body.join("") || '<div class="d">（无详情）</div>') + '</div></div>';
  }
  function zoneHtml(title, cls, list) {
    return '<div class="zone ' + cls + '"><div class="zone-h">' + title +
      ' <span class="n">' + list.length + '</span></div>' +
      (list.map(function (x) { return itemHtml(x, false); }).join("") ||
        '<div class="item"><div class="d">空</div></div>') + '</div>';
  }
  $("progress").innerHTML = COLS.map(function (c) {
    var list = (DATA.progress && DATA.progress[c.key]) || [];
    var inner;
    if (c.key === "todo") {
      var feats = [];
      var bugs = [];
      for (var i = 0; i < list.length; i++) {
        if (isBug(list[i])) bugs.push(list[i]);
        else feats.push(list[i]);
      }
      inner = zoneHtml("子功能", "zone-feat", feats) + zoneHtml("Bug", "zone-bug", bugs);
    } else {
      inner = list.map(function (x) { return itemHtml(x, true); }).join("") ||
        '<div class="item"><div class="d">空</div></div>';
    }
    return '<div class="col ' + c.cls + '"><h3>' + c.name + '<span class="n">' + list.length + '</span></h3>' + inner + '</div>';
  }).join("");
  $("progress").addEventListener("click", function (ev) {
    var t = ev.target;
    while (t && t !== this) {
      if (t.classList && t.classList.contains("item")) { t.classList.toggle("open"); return; }
      t = t.parentNode;
    }
  });

  var arch = DATA.arch || {nodes: [], edges: []};
  var NW = 200, NH = 46, GX = 70, GY = 46, PAD = 20;
  var nodes = arch.nodes || [];
  function node(id) {
    for (var i = 0; i < nodes.length; i++) if (nodes[i].id === id) return nodes[i];
    return null;
  }
  var ncol = 0, nrow = 0;
  nodes.forEach(function (n) { ncol = Math.max(ncol, n.col + 1); nrow = Math.max(nrow, n.row + 1); });
  var AW = PAD * 2 + ncol * NW + Math.max(0, ncol - 1) * GX;
  var AH = PAD * 2 + nrow * NH + Math.max(0, nrow - 1) * GY;
  function pos(n) { return { x: PAD + n.col * (NW + GX), y: PAD + n.row * (NH + GY) }; }
  function archSvg() {
    var s = '<svg viewBox="0 0 ' + AW + " " + AH + '" role="img"><defs>' +
      '<marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">' +
      '<path d="M0 0L10 5L0 10z" fill="#93a4b8"/></marker></defs>';
    (arch.edges || []).forEach(function (e) {
      var a = node(e.from), b = node(e.to);
      if (!a || !b) return;
      var pa = pos(a), pb = pos(b), x1, y1, x2, y2;
      if (a.col !== b.col) {
        if (b.col > a.col) { x1 = pa.x + NW; y1 = pa.y + NH / 2; x2 = pb.x; y2 = pb.y + NH / 2; }
        else { x1 = pa.x; y1 = pa.y + NH / 2; x2 = pb.x + NW; y2 = pb.y + NH / 2; }
      } else {
        x1 = pa.x + NW / 2; y1 = pa.y + (b.row > a.row ? NH : 0);
        x2 = pb.x + NW / 2; y2 = pb.y + (b.row > a.row ? 0 : NH);
      }
      var mx = (x1 + x2) / 2;
      s += '<path d="M' + x1 + " " + y1 + "C" + mx + " " + y1 + "," + mx + " " + y2 + "," + x2 + " " + y2 +
        '" fill="none" stroke="#93a4b8" stroke-width="1.5" marker-end="url(#arr)"/>';
      if (e.label) {
        s += '<text x="' + mx + '" y="' + ((y1 + y2) / 2 - 5) + '" text-anchor="middle" font-size="11" fill="#6b7280">' + esc(e.label) + "</text>";
      }
    });
    nodes.forEach(function (n) {
      var p = pos(n);
      s += '<g class="hit" data-id="' + esc(n.id) + '"><rect x="' + p.x + '" y="' + p.y +
        '" width="' + NW + '" height="' + NH + '" rx="6"/>' +
        '<text x="' + (p.x + NW / 2) + '" y="' + (p.y + NH / 2 + 4) + '" text-anchor="middle">' + esc(n.label) + "</text></g>";
    });
    return s + "</svg>";
  }
  if (nodes.length) {
    $("arch").innerHTML = archSvg();
    $("arch").addEventListener("click", function (ev) {
      var g = hitG(ev, this);
      if (!g) return;
      var n = node(g.getAttribute("data-id"));
      if (!n) return;
      var gs = $("arch").querySelectorAll("g.hit");
      for (var i = 0; i < gs.length; i++) gs[i].classList.toggle("sel", gs[i] === g);
      $("arch-detail").innerHTML = "<b>" + esc(n.label) + "</b>：" + esc(n.desc || "（无说明）");
    });
  }

  var FW = 380, FH = 40, FGY = 24, FP = 20;
  var flows = DATA.flows || [];
  var cur = 0;
  function flowSvg(f) {
    var steps = f.steps || [];
    var H = FP * 2 + steps.length * FH + Math.max(0, steps.length - 1) * FGY;
    var W = FP * 2 + FW;
    var s = '<svg viewBox="0 0 ' + W + " " + H + '" role="img"><defs>' +
      '<marker id="farr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">' +
      '<path d="M0 0L10 5L0 10z" fill="#93a4b8"/></marker></defs>';
    steps.forEach(function (st, i) {
      var y = FP + i * (FH + FGY);
      if (i > 0) {
        var y1 = FP + (i - 1) * (FH + FGY) + FH;
        s += '<line x1="' + (FP + FW / 2) + '" y1="' + y1 + '" x2="' + (FP + FW / 2) + '" y2="' + y +
          '" stroke="#93a4b8" stroke-width="1.5" marker-end="url(#farr)"/>';
      }
      s += '<g class="hit" data-i="' + i + '"><rect x="' + FP + '" y="' + y + '" width="' + FW + '" height="' + FH + '" rx="6"/>' +
        '<text x="' + (FP + FW / 2) + '" y="' + (y + FH / 2 + 4) + '" text-anchor="middle">' + esc((i + 1) + ". " + st.title) + "</text></g>";
    });
    return s + "</svg>";
  }
  function drawFlow() {
    $("flow-chips").innerHTML = flows.map(function (f, i) {
      return '<button type="button" data-i="' + i + '" aria-pressed="' + (i === cur) + '">' + esc(f.name) + "</button>";
    }).join("");
    $("flow").innerHTML = flowSvg(flows[cur] || {steps: []});
    $("flow-detail").textContent = "点击步骤查看说明。";
  }
  $("flow-chips").addEventListener("click", function (ev) {
    var i = ev.target.getAttribute("data-i");
    if (i === null) return;
    cur = +i;
    drawFlow();
  });
  $("flow").addEventListener("click", function (ev) {
    var g = hitG(ev, this);
    if (!g) return;
    var i = +g.getAttribute("data-i");
    var st = (flows[cur].steps || [])[i];
    if (!st) return;
    var gs = $("flow").querySelectorAll("g.hit");
    for (var k = 0; k < gs.length; k++) gs[k].classList.toggle("sel", gs[k] === g);
    $("flow-detail").innerHTML = "<b>" + esc((i + 1) + ". " + st.title) + "</b>：" + esc(st.desc || "（无说明）");
  });
  drawFlow();

  var FIG_SECTIONS = [
    {key: "c4", label: "结构"},
    {key: "behavior", label: "行为"},
    {key: "decision", label: "决策"}
  ];
  // 页签分类两种模式（不并存）：figure=按图类型分节；feature=按功能归组（页面 feature 字段，聚合多功能看板用）
  var navMode = (DATA.nav && DATA.nav.groupBy === "feature") ? "feature" : "figure";
  var defaultFeature = (DATA.nav && DATA.nav.defaultFeature) || "公共";
  var flowPage = {id: "flow", title: "进度与流程", kind: "flow", group: "进度", section: ""};
  var sitePages = [flowPage];
  var navGroups = [{label: "进度", pages: [flowPage]}];
  function figItems(sec) {
    var block = DATA[sec.key];
    return ((block && block.pages) || []).map(function (p) {
      return {id: p.id, title: p.title, kind: "fig", group: sec.label, section: sec.label, fig: p};
    });
  }
  if (navMode === "feature") {
    var byFeature = {};
    FIG_SECTIONS.forEach(function (sec) {
      figItems(sec).forEach(function (item) {
        item.group = item.fig.feature || defaultFeature;
        if (!byFeature[item.group]) {
          byFeature[item.group] = {label: item.group, pages: []};
          navGroups.push(byFeature[item.group]);
        }
        byFeature[item.group].pages.push(item);
      });
    });
    navGroups.forEach(function (g, i) {
      if (i === 0) return; // 进度组 flowPage 已在 sitePages 头部
      Array.prototype.push.apply(sitePages, g.pages);
    });
  } else {
    FIG_SECTIONS.forEach(function (sec) {
      var items = figItems(sec);
      if (!items.length) return;
      navGroups.push({label: sec.label, pages: items});
      Array.prototype.push.apply(sitePages, items);
    });
  }
  var hasSite = sitePages.length > 1;
  $("arch-block").hidden = hasSite || !nodes.length;

  function bindFig(wrap) {
    var el = wrap.querySelector("img") || wrap.querySelector("svg");
    if (!el) return;
    // 浏览器会把 <img> 当可拖文件，按住时抢走 pointer，松开后拖动状态卡住。
    el.draggable = false;
    el.setAttribute("draggable", "false");
    var st = {x: 0, y: 0, s: 1, drag: false, px: 0, py: 0, pid: null};
    function apply() {
      el.style.transform = "translate(" + st.x + "px," + st.y + "px) scale(" + st.s + ")";
    }
    function size() {
      if (el.tagName === "IMG") return {w: el.naturalWidth || el.clientWidth, h: el.naturalHeight || el.clientHeight};
      var vb = el.viewBox && el.viewBox.baseVal;
      return {
        w: (vb && vb.width) || parseFloat(el.getAttribute("width")) || el.getBoundingClientRect().width,
        h: (vb && vb.height) || parseFloat(el.getAttribute("height")) || el.getBoundingClientRect().height
      };
    }
    function fit() {
      var sz = size();
      if (!sz.w || !sz.h) return;
      var cw = wrap.clientWidth - 16;
      var ch = wrap.clientHeight - 16;
      st.s = Math.min(cw / sz.w, ch / sz.h, 1.4);
      st.x = (cw - sz.w * st.s) / 2 + 8;
      st.y = (ch - sz.h * st.s) / 2 + 8;
      apply();
    }
    function endDrag(e) {
      if (!st.drag) return;
      if (e && st.pid != null && e.pointerId !== st.pid) return;
      st.drag = false;
      var pid = st.pid;
      st.pid = null;
      if (pid != null && wrap.hasPointerCapture && wrap.hasPointerCapture(pid)) {
        wrap.releasePointerCapture(pid);
      }
    }
    wrap.querySelectorAll(".fig-tools button").forEach(function (btn) {
      btn.addEventListener("click", function () {
        var act = btn.getAttribute("data-act");
        if (act === "in") st.s *= 1.2;
        if (act === "out") st.s /= 1.2;
        if (act === "fit") fit();
        apply();
      });
    });
    wrap.addEventListener("wheel", function (e) {
      e.preventDefault();
      var rect = wrap.getBoundingClientRect();
      var mx = e.clientX - rect.left;
      var my = e.clientY - rect.top;
      var ns = e.deltaY < 0 ? st.s * 1.12 : st.s / 1.12;
      ns = Math.min(6, Math.max(0.2, ns));
      st.x = mx - (mx - st.x) * (ns / st.s);
      st.y = my - (my - st.y) * (ns / st.s);
      st.s = ns;
      apply();
    }, {passive: false});
    wrap.addEventListener("dragstart", function (e) { e.preventDefault(); });
    wrap.addEventListener("pointerdown", function (e) {
      if (e.button !== 0) return;
      if (e.target.closest && e.target.closest("button")) return;
      e.preventDefault();
      st.drag = true;
      st.pid = e.pointerId;
      st.px = e.clientX;
      st.py = e.clientY;
      if (wrap.setPointerCapture) wrap.setPointerCapture(e.pointerId);
    });
    wrap.addEventListener("pointermove", function (e) {
      if (!st.drag) return;
      if (st.pid != null && e.pointerId !== st.pid) return;
      if (e.buttons === 0) {
        endDrag(e);
        return;
      }
      st.x += e.clientX - st.px;
      st.y += e.clientY - st.py;
      st.px = e.clientX;
      st.py = e.clientY;
      apply();
    });
    wrap.addEventListener("pointerup", endDrag);
    wrap.addEventListener("pointercancel", endDrag);
    wrap.addEventListener("lostpointercapture", endDrag);
    if (el.tagName === "IMG") {
      if (el.complete) fit();
      else el.onload = fit;
    } else {
      requestAnimationFrame(fit);
    }
  }

  function listHtml(items) {
    if (!items) return "";
    if (typeof items === "string") items = items ? [items] : [];
    if (!items.length) return "";
    return "<ol>" + items.map(function (x) { return "<li>" + esc(x) + "</li>"; }).join("") + "</ol>";
  }

  function safeHref(h) {
    var s = String(h || "");
    if (!s || /^(https?:|javascript:|data:)/i.test(s)) return "";
    return s;
  }

  function linksHtml(links) {
    if (!links || !links.length) return "";
    return links.map(function (x) {
      var href = safeHref(x && x.href);
      if (!href) return "";
      return '<a href="' + esc(href) + '">' + esc(x.label || href) + "</a>";
    }).filter(Boolean).join(" · ");
  }

  function drawFig(page) {
    var p = page.fig || {};
    var kicker = page.group ? '<span class="fig-kicker">' + esc(page.group) + "</span>" : "";
    $("c4-title").innerHTML = kicker + esc(p.title || "");
    $("c4-scope").textContent = p.scope ? ("作用域：" + p.scope) : "";
    $("c4-conclusion").innerHTML = p.conclusion ? ("<b>结论：</b>" + esc(p.conclusion)) : "";
    var linkInner = linksHtml(p.seeAlso);
    $("c4-links").innerHTML = linkInner;
    $("c4-links").hidden = !linkInner;
    if (p.src) {
      $("c4-fig").innerHTML =
        '<div class="fig-tools">' +
          '<button type="button" data-act="in">放大</button>' +
          '<button type="button" data-act="out">缩小</button>' +
          '<button type="button" data-act="fit">适应</button>' +
        "</div>" +
        '<img src="' + esc(p.src) + '" alt="' + esc(p.title || "") + '">';
      bindFig($("c4-fig"));
      $("c4-hint").hidden = false;
    } else {
      $("c4-fig").innerHTML = '<p class="meta" style="padding:24px;color:#fff">尚未渲染 SVG。按 html-deliverable 的 PlantUML 命令卡生成后填写 src。</p>';
      $("c4-hint").hidden = true;
    }
    $("c4-legend").innerHTML = p.legend && p.legend.length ? ("<b>图例</b>" + listHtml(p.legend)) : "";
    $("c4-evidence").innerHTML = p.evidence && p.evidence.length ? ("<b>依据</b>" + listHtml(p.evidence)) : "";
  }

  function pageIndex(id) {
    for (var i = 0; i < sitePages.length; i++) if (sitePages[i].id === id) return i;
    return 0;
  }

  function parseHash() {
    var m = /page=([^&]+)/.exec(location.hash || "");
    return (m && m[1]) || "flow";
  }

  function groupOf(page) {
    for (var i = 0; i < navGroups.length; i++) {
      if (navGroups[i].pages.indexOf(page) >= 0) return i;
    }
    return 0;
  }
  function drawNav(page) {
    var gi = groupOf(page);
    var tabs = $("nav-l1") ? $("nav-l1").querySelectorAll("button.nav-tab") : [];
    for (var i = 0; i < tabs.length; i++) tabs[i].classList.toggle("on", i === gi);
    var g = navGroups[gi];
    var html = "";
    var lastSec = null;
    if (g.pages.length > 1) {
      g.pages.forEach(function (p) {
        if (navMode === "feature" && p.section && p.section !== lastSec) {
          html += '<span class="nav-sec">' + esc(p.section) + "</span>";
          lastSec = p.section;
        }
        html += '<a href="#page=' + encodeURIComponent(p.id) + '" data-id="' + esc(p.id) + '"' +
          (p === page ? ' aria-current="page"' : "") + ">" + esc(p.title) + "</a>";
      });
    }
    $("nav-l2").innerHTML = html;
  }

  function showPage(id, writeHash) {
    var idx = pageIndex(id);
    var page = sitePages[idx];
    var isFlow = page.kind === "flow";
    $("page-flow").hidden = !isFlow;
    $("page-c4").hidden = isFlow;
    if (!isFlow) drawFig(page);
    if (hasSite) drawNav(page);
    var prev = $("pager-prev");
    var next = $("pager-next");
    var lab = $("pager-label");
    if (prev) prev.disabled = idx === 0;
    if (next) next.disabled = idx === sitePages.length - 1;
    if (lab) lab.textContent = (page.group ? page.group + " · " : "") + "第 " + (idx + 1) + " / " + sitePages.length + " 页";
    if (writeHash !== false) {
      var nextHash = "#page=" + page.id;
      if (location.hash !== nextHash) history.replaceState(null, "", nextHash);
    }
  }

  if (hasSite) {
    $("site-nav").hidden = false;
    $("site-nav").innerHTML =
      '<div class="nav-l1" id="nav-l1">' +
        navGroups.map(function (g, i) {
          return '<button type="button" class="nav-tab" data-g="' + i + '">' + esc(g.label) +
            (g.pages.length > 1 ? '<span class="nav-n">' + g.pages.length + "</span>" : "") + "</button>";
        }).join("") +
      "</div>" +
      '<div class="nav-l2" id="nav-l2"></div>';
    $("site-nav").addEventListener("click", function (ev) {
      var tab = ev.target.closest("button.nav-tab");
      if (tab) {
        showPage(navGroups[+tab.getAttribute("data-g")].pages[0].id);
        return;
      }
      var a = ev.target.closest("a");
      if (!a) return;
      ev.preventDefault();
      showPage(a.getAttribute("data-id"));
    });
    $("pager").hidden = false;
    $("pager").innerHTML =
      '<button type="button" id="pager-prev">上一页</button>' +
      '<span id="pager-label"></span>' +
      '<button type="button" id="pager-next">下一页</button>';
    $("pager-prev").addEventListener("click", function () {
      var i = pageIndex(parseHash());
      if (i > 0) showPage(sitePages[i - 1].id);
    });
    $("pager-next").addEventListener("click", function () {
      var i = pageIndex(parseHash());
      if (i < sitePages.length - 1) showPage(sitePages[i + 1].id);
    });
    document.addEventListener("keydown", function (e) {
      if (e.defaultPrevented || e.altKey || e.ctrlKey || e.metaKey) return;
      var t = e.target;
      if (t && (t.tagName === "INPUT" || t.tagName === "TEXTAREA" || t.isContentEditable)) return;
      var i = pageIndex(parseHash());
      if (e.key === "ArrowLeft" && i > 0) showPage(sitePages[i - 1].id);
      if (e.key === "ArrowRight" && i < sitePages.length - 1) showPage(sitePages[i + 1].id);
    });
    window.addEventListener("hashchange", function () {
      showPage(parseHash(), false);
    });
    showPage(parseHash(), false);
  }
})();
