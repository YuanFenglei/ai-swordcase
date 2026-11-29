// Safe, lightweight Markdown renderer with relative repo link hooks & [拍板/纠偏] highlighting

export function escapeHtml(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function resolveRelLink(baseRelPath, href) {
  if (!href || /^(https?:|mailto:|#)/i.test(href)) return null;
  const cleanHref = href.split('#')[0].trim();
  if (!cleanHref) return null;
  const baseDir = baseRelPath && baseRelPath.includes('/') ? baseRelPath.slice(0, baseRelPath.lastIndexOf('/')) : '';
  const parts = (baseDir ? `${baseDir}/${cleanHref}` : cleanHref).split('/');
  const stack = [];
  for (const seg of parts) {
    if (!seg || seg === '.') continue;
    if (seg === '..') stack.pop();
    else stack.push(seg);
  }
  return stack.join('/');
}

function renderInline(text, baseRelPath) {
  let out = escapeHtml(text);

  // Inline code first (protect content)
  const codeSlots = [];
  out = out.replace(/`([^`]+)`/g, (_, code) => {
    const idx = codeSlots.length;
    codeSlots.push(`<code>${code}</code>`);
    return `\u0000CODE${idx}\u0000`;
  });

  // Highlight [拍板/纠偏] badge
  out = out.replace(/(\*\*\[拍板\/纠偏\]\*\*|\[拍板\/纠偏\])/g, '<span class="decision-inline-badge">拍板 / 纠偏</span>');

  // Markdown links
  out = out.replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_, label, rawHref) => {
    const href = rawHref.trim();
    if (/^https?:\/\//i.test(href)) {
      return `<a class="md-ext-link" href="#" data-ext-url="${href}">${label}</a>`;
    }
    const targetRel = resolveRelLink(baseRelPath, href);
    if (targetRel) {
      return `<a class="md-rel-link" href="#" data-open-file="${escapeHtml(targetRel)}">${label}</a>`;
    }
    return `<span class="md-anchor">${label}</span>`;
  });

  // Bold & italic
  out = out.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
  out = out.replace(/\*([^*]+)\*/g, '<em>$1</em>');

  // Restore inline code
  out = out.replace(/\u0000CODE(\d+)\u0000/g, (_, idx) => codeSlots[Number(idx)] || '');
  return out;
}

export function renderMarkdown(rawText, baseRelPath = '') {
  const text = String(rawText || '').replace(/^\uFEFF/, '');
  // Strip YAML frontmatter for clean reading
  const cleaned = text.replace(/^---\r?\n[\s\S]*?\r?\n---\r?\n?/, '');
  const lines = cleaned.split(/\r?\n/);

  const html = [];
  let i = 0;
  let inList = null; // 'ul' | 'ol'

  const closeList = () => {
    if (inList) {
      html.push(`</${inList}>`);
      inList = null;
    }
  };

  while (i < lines.length) {
    const line = lines[i];
    const trimmed = line.trim();

    // Fenced code block
    if (trimmed.startsWith('```')) {
      closeList();
      const lang = trimmed.slice(3).trim();
      const buf = [];
      i += 1;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        buf.push(lines[i]);
        i += 1;
      }
      html.push(`<pre class="md-pre"><code data-lang="${escapeHtml(lang)}">${escapeHtml(buf.join('\n'))}</code></pre>`);
      i += 1;
      continue;
    }

    // Blank line
    if (!trimmed) {
      closeList();
      i += 1;
      continue;
    }

    // Horizontal rule
    if (/^[-*_]{3,}$/.test(trimmed)) {
      closeList();
      html.push('<hr class="md-hr"/>');
      i += 1;
      continue;
    }

    // Headings
    const hm = trimmed.match(/^(#{1,4})\s+(.+)$/);
    if (hm) {
      closeList();
      const level = hm[1].length;
      html.push(`<h${level} class="md-h${level}">${renderInline(hm[2], baseRelPath)}</h${level}>`);
      i += 1;
      continue;
    }

    // Blockquote
    if (trimmed.startsWith('>')) {
      closeList();
      const qLines = [];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        qLines.push(lines[i].trim().replace(/^>\s?/, ''));
        i += 1;
      }
      html.push(`<blockquote class="md-quote">${qLines.map((q) => renderInline(q, baseRelPath)).join('<br/>')}</blockquote>`);
      continue;
    }

    // Table
    if (trimmed.startsWith('|') && trimmed.endsWith('|') && i + 1 < lines.length && /^\|[\s:|\-]+\|$/.test(lines[i + 1].trim())) {
      closeList();
      const headers = trimmed.split('|').slice(1, -1).map((c) => c.trim());
      i += 2;
      const rows = [];
      while (i < lines.length && lines[i].trim().startsWith('|') && lines[i].trim().endsWith('|')) {
        rows.push(lines[i].trim().split('|').slice(1, -1).map((c) => c.trim()));
        i += 1;
      }
      html.push(
        `<div class="md-table-wrap"><table class="md-table"><thead><tr>${headers
          .map((h) => `<th>${renderInline(h, baseRelPath)}</th>`)
          .join('')}</tr></thead><tbody>${rows
          .map((r) => `<tr>${r.map((c) => `<td>${renderInline(c, baseRelPath)}</td>`).join('')}</tr>`)
          .join('')}</tbody></table></div>`,
      );
      continue;
    }

    // Unordered list
    const ulMatch = line.match(/^(\s*)[-*+]\s+(.+)$/);
    if (ulMatch) {
      if (inList !== 'ul') {
        closeList();
        inList = 'ul';
        html.push('<ul class="md-ul">');
      }
      const nested = ulMatch[1].length >= 2 ? ' class="md-li-nested"' : '';
      html.push(`<li${nested}>${renderInline(ulMatch[2], baseRelPath)}</li>`);
      i += 1;
      continue;
    }

    // Ordered list
    const olMatch = line.match(/^(\s*)\d+\.\s+(.+)$/);
    if (olMatch) {
      if (inList !== 'ol') {
        closeList();
        inList = 'ol';
        html.push('<ol class="md-ol">');
      }
      html.push(`<li>${renderInline(olMatch[2], baseRelPath)}</li>`);
      i += 1;
      continue;
    }

    // Paragraph
    closeList();
    html.push(`<p class="md-p">${renderInline(trimmed, baseRelPath)}</p>`);
    i += 1;
  }

  closeList();
  return html.join('\n');
}

/**
 * Split a Markdown document into structured display zones by top-level (##) headings
 * (falls back to ### if no ## exists). Keeps frontmatter stripped and returns concise section list.
 */
export function splitMarkdownSections(rawText) {
  const text = String(rawText || '').replace(/^\uFEFF/, '');
  const cleaned = text.replace(/^---\r?\n[\s\S]*?\r?\n---\r?\n?/, '');
  const lines = cleaned.split(/\r?\n/);

  const hasH2 = lines.some((l) => /^##\s+/.test(l.trim()));
  const splitRe = hasH2 ? /^##\s+(.+)$/ : /^###\s+(.+)$/;

  let docTitle = '';
  const sections = [];
  let current = { id: 'intro', title: '概览', lines: [] };
  let inFence = false;

  for (const line of lines) {
    const trimmed = line.trim();
    if (trimmed.startsWith('```')) {
      inFence = !inFence;
      current.lines.push(line);
      continue;
    }
    if (!inFence) {
      const h1 = trimmed.match(/^#\s+(.+)$/);
      if (h1 && !docTitle) {
        docTitle = h1[1].trim();
        continue;
      }
      const hm = trimmed.match(splitRe);
      if (hm) {
        if (current.lines.some((l) => l.trim())) {
          sections.push({
            id: current.id,
            title: current.title,
            body: current.lines.join('\n').trim(),
            lineCount: current.lines.filter((l) => l.trim()).length,
          });
        }
        current = {
          id: `sec-${sections.length + 1}`,
          title: hm[1].trim(),
          lines: [],
        };
        continue;
      }
    }
    current.lines.push(line);
  }

  if (current.lines.some((l) => l.trim())) {
    sections.push({
      id: current.id,
      title: current.title,
      body: current.lines.join('\n').trim(),
      lineCount: current.lines.filter((l) => l.trim()).length,
    });
  }

  return { docTitle, sections };
}

