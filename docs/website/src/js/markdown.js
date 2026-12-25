/* ==========================================================================
   Homelab Zero-Dependency Markdown Renderer
   Exposes window.HomelabMarkdown.render(markdown, opts) -> { html, toc }
   Supports: headings + TOC, GFM tables, nested lists, indented fenced code
   blocks, Mermaid diagram blocks, blockquotes, GitHub alerts, HR, images,
   inline code/bold/italic/strike, bare URL autolinking, and smart SPA links.
   ========================================================================== */
(() => {
  "use strict";

  const COPY_ICON = `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>`;

  function escapeHtml(s) {
    return String(s ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function stripInlineMd(text) {
    return String(text || "")
      .replace(/!\[([^\]]*)\]\([^)]+\)/g, "$1")
      .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
      .replace(/`([^`]+)`/g, "$1")
      .replace(/(\*\*|__|\*|_|~~)/g, "")
      .trim();
  }

  function slugify(text, seen) {
    const base = stripInlineMd(text)
      .toLowerCase()
      .replace(/[^a-z0-9\s-]/g, "")
      .trim()
      .replace(/\s+/g, "-")
      .replace(/-+/g, "-") || "section";
    if (!seen.has(base)) {
      seen.set(base, 1);
      return base;
    }
    const n = seen.get(base) + 1;
    seen.set(base, n);
    return `${base}-${n}`;
  }

  function dedentLines(lines, baseIndent) {
    return lines.map((line) => {
      let i = 0;
      while (i < line.length && i < baseIndent && line[i] === " ") i++;
      return line.slice(i);
    });
  }

  function normalizeRelPath(baseParts, href) {
    const stack = [...baseParts];
    for (const seg of href.split("/")) {
      if (!seg || seg === ".") continue;
      if (seg === "..") stack.pop();
      else stack.push(seg);
    }
    return stack.join("/");
  }

  function resolveImageSrc(rawSrc, opts) {
    const src = rawSrc.trim();
    if (/^(https?:|data:|blob:)/i.test(src)) return src;
    const assetBase = opts.assetBase || "assets/";
    const clean = src.replace(/^\.\//, "");
    const mAssets = clean.match(/(?:^|\/)assets\/(.+)$/);
    if (mAssets) return `${assetBase}${mAssets[1]}`;
    const baseDir = opts.sourceDir ? opts.sourceDir.split("/").filter(Boolean) : [];
    const rel = normalizeRelPath(baseDir, clean);
    if (rel.startsWith("assets/")) return `${assetBase}${rel.slice("assets/".length)}`;
    const repoUrl = (opts.repoUrl || "https://github.com/Khaaz/homelab").replace(/\/$/, "");
    return `${repoUrl}/raw/main/${rel}`;
  }

  function resolveLink(rawHref, opts) {
    const href = rawHref.trim();
    const repoUrl = (opts.repoUrl || "https://github.com/Khaaz/homelab").replace(/\/$/, "");

    if (!href) return { href: "#", external: false, anchor: null };
    if (href.startsWith("#")) {
      return { href: "#", external: false, anchor: href.slice(1) };
    }
    if (/^mailto:/i.test(href)) {
      return { href, external: true, anchor: null };
    }
    // Rewrite stale file:///.../homelab/<relpath> links to GitHub blob URLs
    const mFile = href.match(/^file:\/\/\/.*?\/homelab\/(.+)$/i);
    if (mFile) {
      const rel = mFile[1].replace(/\\/g, "/");
      const mVm = rel.match(/^apps\/([a-z0-9-]+)\/README\.md$/i);
      if (mVm) return { href: `#/stacks/${mVm[1]}/readme`, external: false, anchor: null };
      const mDoc = rel.match(/^docs\/([^/]+)\.md$/i);
      if (mDoc) return { href: `#/docs/${mDoc[1]}`, external: false, anchor: null };
      return { href: `${repoUrl}/blob/main/${rel}`, external: true, anchor: null };
    }
    if (/^https?:\/\//i.test(href)) {
      return { href, external: true, anchor: null };
    }

    // Separate hash fragment on relative link
    const [pathOnly] = href.split("#");
    const baseDir = opts.sourceDir ? opts.sourceDir.split("/").filter(Boolean) : [];
    const rel = normalizeRelPath(baseDir, pathOnly);

    if (rel === "README.md" || rel === "") {
      return { href: "#/home", external: false, anchor: null };
    }
    const mVm = rel.match(/^apps\/([a-z0-9-]+)\/README\.md$/i);
    if (mVm) return { href: `#/stacks/${mVm[1]}/readme`, external: false, anchor: null };
    const mDoc = rel.match(/^docs\/([^/]+)\.md$/i);
    if (mDoc) return { href: `#/docs/${mDoc[1]}`, external: false, anchor: null };

    return { href: `${repoUrl}/blob/main/${rel}`, external: true, anchor: null };
  }

  function renderInline(raw, opts) {
    const tokens = [];
    const stash = (html) => {
      const id = `\u0000T${tokens.length}\u0000`;
      tokens.push(html);
      return id;
    };

    let s = String(raw ?? "");

    // 1. Protect inline code spans
    s = s.replace(/`([^`]+)`/g, (_, code) => stash(`<code>${escapeHtml(code)}</code>`));

    // 2. Images ![alt](src)
    s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g, (_, alt, src) => {
      const resolved = resolveImageSrc(src, opts);
      const escAlt = escapeHtml(alt);
      const escSrc = escapeHtml(resolved);
      return stash(
        `<figure class="md-figure"><img src="${escSrc}" alt="${escAlt}" loading="lazy" data-lightbox-src="${escSrc}" data-lightbox-alt="${escAlt}" />${alt ? `<figcaption>${escAlt}</figcaption>` : ""}</figure>`
      );
    });

    // 3. Links [text](href)
    s = s.replace(/\[([^\]]+)\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g, (_, label, href) => {
      const info = resolveLink(href, opts);
      const inner = renderInline(label, opts);
      if (info.anchor !== null) {
        return stash(`<a href="#${escapeHtml(info.anchor)}" data-md-anchor="${escapeHtml(info.anchor)}">${inner}</a>`);
      }
      if (info.external) {
        return stash(`<a href="${escapeHtml(info.href)}" target="_blank" rel="noopener noreferrer">${inner}</a>`);
      }
      return stash(`<a href="${escapeHtml(info.href)}">${inner}</a>`);
    });

    // 4. Autolink bare URLs (before escaping so URLs stay intact)
    s = s.replace(/(^|[\s(>])(https?:\/\/[^\s<>"')\]]+)/g, (m, pre, url) => {
      let clean = url;
      let trailing = "";
      while (/[.,;:!?]$/.test(clean)) {
        trailing = clean.slice(-1) + trailing;
        clean = clean.slice(0, -1);
      }
      return `${pre}${stash(`<a href="${escapeHtml(clean)}" target="_blank" rel="noopener noreferrer">${escapeHtml(clean)}</a>`)}${trailing}`;
    });

    // 5. Escape remaining raw text
    s = escapeHtml(s);

    // 6. Emphasis & strikethrough
    s = s.replace(/\*\*(.+?)\*\*/g, "<strong>$1</strong>");
    s = s.replace(/__(.+?)__/g, "<strong>$1</strong>");
    s = s.replace(/~~(.+?)~~/g, "<del>$1</del>");
    s = s.replace(/(^|[^*\w])\*([^*\n]+)\*(?!\w)/g, "$1<em>$2</em>");
    s = s.replace(/(^|[^_\w])_([^_\n]+)_(?!\w)/g, "$1<em>$2</em>");

    // 7. Restore stashed HTML tokens (handle nested tokens)
    let prev;
    for (let i = 0; i < 4 && s !== prev; i++) {
      prev = s;
      s = s.replace(/\u0000T(\d+)\u0000/g, (_, idx) => tokens[Number(idx)] ?? "");
    }
    return s;
  }

  function renderCodeBlock(codeLines, lang) {
    const cleanLang = (lang || "").trim().toLowerCase();
    const rawCode = codeLines.join("\n");
    const encoded = encodeURIComponent(rawCode);
    const copyBtn = `<button type="button" class="md-copy-btn" data-copy-code="${escapeHtml(encoded)}" title="Copy code">${COPY_ICON}<span>Copy</span></button>`;

    if (cleanLang === "mermaid") {
      return `
        <div class="md-mermaid-block">
          <div class="md-code-header">
            <span class="md-mermaid-badge">Mermaid Diagram</span>
            ${copyBtn}
          </div>
          <pre><code>${escapeHtml(rawCode)}</code></pre>
        </div>
      `;
    }

    return `
      <div class="md-code-block">
        <div class="md-code-header">
          <span class="md-code-lang">${escapeHtml(cleanLang || "text")}</span>
          ${copyBtn}
        </div>
        <pre><code>${escapeHtml(rawCode)}</code></pre>
      </div>
    `;
  }

  function splitTableRow(line) {
    let s = line.trim();
    if (s.startsWith("|")) s = s.slice(1);
    if (s.endsWith("|") && !s.endsWith("\\|")) s = s.slice(0, -1);

    const cells = [];
    let cur = "";
    let inCode = false;
    for (let i = 0; i < s.length; i++) {
      const ch = s[i];
      if (ch === "\\" && i + 1 < s.length && s[i + 1] === "|") {
        cur += "|";
        i++;
      } else if (ch === "`") {
        inCode = !inCode;
        cur += ch;
      } else if (ch === "|" && !inCode) {
        cells.push(cur.trim());
        cur = "";
      } else {
        cur += ch;
      }
    }
    cells.push(cur.trim());
    return cells;
  }

  function isTableSeparator(line) {
    const s = line.trim();
    if (!s.includes("|") && !s.includes("-")) return false;
    const cells = splitTableRow(s);
    if (!cells.length) return false;
    return cells.every((c) => /^:?-{3,}:?$/.test(c));
  }

  function parseAlignments(line) {
    return splitTableRow(line).map((c) => {
      if (c.startsWith(":") && c.endsWith(":")) return "center";
      if (c.endsWith(":")) return "right";
      return "left";
    });
  }

  function leadingSpaces(line) {
    const expanded = line.replace(/\t/g, "  ");
    let n = 0;
    while (n < expanded.length && expanded[n] === " ") n++;
    return n;
  }

  function parseBlocks(text, opts, toc, seenSlugs) {
    const lines = String(text || "").replace(/\r\n/g, "\n").split("\n");
    const out = [];
    let i = 0;

    while (i < lines.length) {
      const raw = lines[i];
      const line = raw.replace(/\t/g, "  ");
      const trimmed = line.trim();

      // Blank line
      if (!trimmed) {
        i++;
        continue;
      }

      // Fenced code block (top-level)
      const mFence = line.match(/^(\s*)(`{3,}|~{3,})([^`]*)$/);
      if (mFence) {
        const fenceIndent = mFence[1].length;
        const fenceChar = mFence[2][0];
        const fenceLen = mFence[2].length;
        const lang = mFence[3].trim();
        const closeRe = new RegExp(`^\\s*${fenceChar}{${fenceLen},}\\s*$`);
        const codeLines = [];
        i++;
        while (i < lines.length && !closeRe.test(lines[i])) {
          codeLines.push(lines[i]);
          i++;
        }
        if (i < lines.length) i++; // consume closing fence
        out.push(renderCodeBlock(dedentLines(codeLines, fenceIndent), lang));
        continue;
      }

      // Horizontal rule
      if (/^(?:-\s*){3,}$|^(?:\*\s*){3,}$|^(?:_\s*){3,}$/.test(trimmed)) {
        out.push("<hr />");
        i++;
        continue;
      }

      // Heading
      const mHeading = trimmed.match(/^(#{1,6})\s+(.+?)\s*#*$/);
      if (mHeading) {
        const level = mHeading[1].length;
        const rawText = mHeading[2];
        const id = slugify(rawText, seenSlugs);
        if (level === 2 || level === 3) {
          toc.push({ level, id, text: stripInlineMd(rawText) });
        }
        out.push(
          `<h${level} id="${escapeHtml(id)}" class="md-h${level}">${renderInline(rawText, opts)}</h${level}>`
        );
        i++;
        continue;
      }

      // Blockquote / GitHub Alert
      if (/^>\s?/.test(trimmed)) {
        const bqLines = [];
        while (i < lines.length && /^\s*>\s?/.test(lines[i])) {
          bqLines.push(lines[i].replace(/^\s*>\s?/, ""));
          i++;
        }
        const first = (bqLines[0] || "").trim();
        const mAlert = first.match(/^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]$/i);
        if (mAlert) {
          const kind = mAlert[1].toLowerCase();
          const body = parseBlocks(bqLines.slice(1).join("\n"), opts, toc, seenSlugs);
          out.push(
            `<div class="md-alert md-alert-${kind}"><div class="md-alert-title">${escapeHtml(mAlert[1].toUpperCase())}</div><div class="md-alert-body">${body}</div></div>`
          );
        } else {
          const body = parseBlocks(bqLines.join("\n"), opts, toc, seenSlugs);
          out.push(`<blockquote>${body}</blockquote>`);
        }
        continue;
      }

      // GFM Table
      if (
        trimmed.includes("|") &&
        i + 1 < lines.length &&
        isTableSeparator(lines[i + 1])
      ) {
        const headers = splitTableRow(line);
        const aligns = parseAlignments(lines[i + 1]);
        i += 2;
        const rows = [];
        while (i < lines.length && lines[i].trim() && lines[i].includes("|")) {
          rows.push(splitTableRow(lines[i]));
          i++;
        }
        const thead = `<thead><tr>${headers
          .map((h, idx) => `<th style="text-align:${aligns[idx] || "left"}">${renderInline(h, opts)}</th>`)
          .join("")}</tr></thead>`;
        const tbody = `<tbody>${rows
          .map(
            (r) =>
              `<tr>${headers
                .map((_, idx) => `<td style="text-align:${aligns[idx] || "left"}">${renderInline(r[idx] ?? "", opts)}</td>`)
                .join("")}</tr>`
          )
          .join("")}</tbody>`;
        out.push(`<div class="table-wrap"><table class="md-table">${thead}${tbody}</table></div>`);
        continue;
      }

      // List (unordered or ordered, supporting nested sublists & indented fenced code blocks)
      const mList = line.match(/^(\s*)([-*+]|\d+\.)\s+(.*)$/);
      if (mList) {
        const baseIndent = mList[1].length;
        const ordered = /\d+\./.test(mList[2]);
        const listTag = ordered ? "ol" : "ul";
        const items = [];

        while (i < lines.length) {
          const curRaw = lines[i];
          const curLine = curRaw.replace(/\t/g, "  ");
          const curTrim = curLine.trim();
          if (!curTrim) {
            // Look ahead: stay in list only if next non-blank line is indented or same-level item
            let j = i + 1;
            while (j < lines.length && !lines[j].trim()) j++;
            if (j >= lines.length) { i++; break; }
            const nextLine = lines[j].replace(/\t/g, "  ");
            const nextInd = leadingSpaces(nextLine);
            const nextIsSameItem = nextInd === baseIndent && (ordered ? /^\s*\d+\.\s+/.test(nextLine) : /^\s*[-*+]\s+/.test(nextLine));
            if (nextInd > baseIndent || nextIsSameItem) {
              if (items.length) items[items.length - 1].extra.push("");
              i++;
              continue;
            }
            break;
          }

          const curInd = leadingSpaces(curLine);
          const mSame = curLine.match(
            ordered ? /^(\s*)(\d+\.)\s+(.*)$/ : /^(\s*)([-*+])\s+(.*)$/
          );
          if (mSame && curInd === baseIndent) {
            items.push({ first: mSame[3], extra: [] });
            i++;
            continue;
          }
          if (curInd > baseIndent && items.length) {
            items[items.length - 1].extra.push(curLine);
            i++;
            continue;
          }
          break;
        }

        const itemsHtml = items
          .map((item) => {
            const headHtml = renderInline(item.first, opts);
            if (!item.extra.length) return `<li>${headHtml}</li>`;
            // Compute minimum non-empty indentation of continuation lines
            const nonEmpty = item.extra.filter((l) => l.trim());
            const minInd = nonEmpty.length
              ? Math.min(...nonEmpty.map((l) => leadingSpaces(l)))
              : 0;
            const dedented = dedentLines(item.extra, minInd).join("\n");
            const bodyHtml = parseBlocks(dedented, opts, toc, seenSlugs);
            return `<li>${headHtml}${bodyHtml}</li>`;
          })
          .join("");
        out.push(`<${listTag}>${itemsHtml}</${listTag}>`);
        continue;
      }

      // Paragraph (accumulate until blank line or block starter)
      const paraLines = [];
      while (i < lines.length) {
        const pLine = lines[i].replace(/\t/g, "  ");
        const pTrim = pLine.trim();
        if (!pTrim) break;
        if (
          /^(#{1,6})\s+/.test(pTrim) ||
          /^(`{3,}|~{3,})/.test(pTrim) ||
          /^>\s?/.test(pTrim) ||
          /^(?:-\s*){3,}$|^(?:\*\s*){3,}$|^(?:_\s*){3,}$/.test(pTrim) ||
          /^([-*+]|\d+\.)\s+/.test(pTrim) ||
          (pTrim.includes("|") && i + 1 < lines.length && isTableSeparator(lines[i + 1]))
        ) {
          break;
        }
        paraLines.push(pTrim);
        i++;
      }
      if (paraLines.length) {
        const rendered = paraLines.map((pl) => renderInline(pl, opts)).join("<br />");
        // Avoid wrapping standalone <figure> in <p>
        if (paraLines.length === 1 && rendered.startsWith('<figure class="md-figure">')) {
          out.push(rendered);
        } else {
          out.push(`<p>${rendered}</p>`);
        }
      }
    }

    return out.join("\n");
  }

  function render(markdown, opts = {}) {
    const toc = [];
    const seenSlugs = new Map();
    const html = parseBlocks(markdown, opts, toc, seenSlugs);
    return { html, toc };
  }

  window.HomelabMarkdown = { render };
})();
