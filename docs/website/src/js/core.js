/* ==========================================================================
   Homelab Documentation — Core App Shell & Shared Helpers
   Exposes window.HomelabApp for ordered classic <script> modules (file:// safe).
   ========================================================================== */
(() => {
  "use strict";

  const TYPE_COLORS = {
    router: "#f59e0b",
    infra: "#60a5fa",
    management: "#a78bfa",
    services: "#34d399",
  };

  const TYPE_LABELS = {
    router: "Router",
    infra: "Infra",
    management: "Management",
    services: "Services",
  };

  const TYPE_ORDER = ["router", "infra", "management", "services"];
  const ASSET_BASE = location.protocol === "file:" ? "../assets/" : "assets/";

  const extIcon = `<svg viewBox="0 0 24 24" width="11" height="11" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" style="opacity:.55;flex-shrink:0"><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/></svg>`;

  const state = {
    data: null,
    mode: "snapshot",
    page: "home",
    selectedVm: null,
    stackTab: "services",
    selectedDocSlug: null,
    archSelected: null,
    archZoom: 1,
    archLayers: { dnat: true, rp: true, eastwest: true, mgmt: true, routes: false },
    vmFilters: { q: "", status: "all", groupBy: "alpha" },
    stackFilters: { q: "", domainScope: "all", showAgents: true, showPrestart: false },
    fwFilter: { q: "", fw: "all", type: "all" },
  };

  const esc = (v) =>
    String(v ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");

  function initials(name) {
    const clean = String(name || "?").replace(/[^a-zA-Z0-9 ]/g, " ").trim();
    const parts = clean.split(/\s+/).filter(Boolean);
    if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
    return clean.slice(0, 2).toUpperCase() || "?";
  }

  function iconHtml(url, name, size = 24) {
    const init = esc(initials(name));
    const fallback = `<span class="app-icon-fallback" style="width:${size}px;height:${size}px">${init}</span>`;
    if (!url) return fallback;
    return `<img class="app-icon" style="width:${size}px;height:${size}px" src="${esc(url)}" alt="${esc(name)}" loading="lazy" onerror="this.outerHTML=this.dataset.fb" data-fb="${esc(fallback)}" />`;
  }

  function formatRam(mb) {
    if (!mb) return "—";
    return mb >= 1024 ? `${(mb / 1024).toFixed(mb % 1024 === 0 ? 0 : 1)} GB` : `${mb} MB`;
  }

  function typeTag(vmType) {
    const t = vmType || "services";
    return `<span class="type-tag type-${esc(t)}">${esc(TYPE_LABELS[t] || t)}</span>`;
  }

  function statusText(enabled) {
    return enabled
      ? `<span class="status-text ready">Ready</span>`
      : `<span class="status-text planned">Planned</span>`;
  }

  function domainScopeLabel(scope) {
    if (scope === "both") return "Internal & External";
    if (scope === "external") return "External";
    if (scope === "internal") return "Internal";
    return "—";
  }

  let toastTimer = null;
  function showToast(msg) {
    const el = document.getElementById("toast");
    if (!el) return;
    el.textContent = msg;
    el.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove("show"), 1800);
  }

  function fallbackCopy(text, cb) {
    const ta = document.createElement("textarea");
    ta.value = text;
    ta.style.position = "fixed";
    ta.style.opacity = "0";
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand("copy"); } catch (_) {}
    document.body.removeChild(ta);
    cb();
  }

  function copyText(text, label) {
    const done = () => showToast(`Copied ${label || text}`);
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(done).catch(() => fallbackCopy(text, done));
    } else {
      fallbackCopy(text, done);
    }
  }

  function renderMarkdownLayout(mdText, sourcePath) {
    const sourceDir = sourcePath && sourcePath.includes("/")
      ? sourcePath.slice(0, sourcePath.lastIndexOf("/"))
      : "";
    const opts = {
      assetBase: ASSET_BASE,
      repoUrl: state.data.repo_url || "https://github.com/Khaaz/homelab",
      sourceDir,
    };
    const { html, toc } = window.HomelabMarkdown
      ? window.HomelabMarkdown.render(mdText || "", opts)
      : { html: `<pre>${esc(mdText || "")}</pre>`, toc: [] };

    const tocHtml = toc.length
      ? `<aside class="md-toc" aria-label="On this page">
           <div class="md-toc-title">On this page</div>
           <div class="md-toc-list">
             ${toc
               .map(
                 (item) => `<a href="#${esc(item.id)}" class="md-toc-link lvl-${item.level}" data-md-anchor="${esc(item.id)}">${esc(item.text)}</a>`
               )
               .join("")}
           </div>
         </aside>`
      : "";

    return `
      <div class="md-layout" style="${toc.length ? "" : "grid-template-columns:1fr"}">
        <article class="md-article">
          <div class="md-body">${html}</div>
        </article>
        ${tocHtml}
      </div>
    `;
  }

  async function loadData(forceLive = false) {
    const isHttp = location.protocol === "http:" || location.protocol === "https:";
    if (isHttp || forceLive) {
      try {
        const res = await fetch("/api/data.json", { cache: "no-store" });
        if (res.ok) {
          state.data = await res.json();
          state.mode = "live";
          return true;
        }
      } catch (_) {}
    }
    if (window.HOMELAB_DATA) {
      state.data = window.HOMELAB_DATA;
      state.mode = "snapshot";
      return true;
    }
    return false;
  }

  function updateSidebar() {
    const d = state.data;
    if (!d) return;
    document.getElementById("brand-domains").textContent = `${d.domains.internal}`;
    const repoLink = document.getElementById("repo-link");
    if (repoLink && d.repo_url) repoLink.href = d.repo_url;

    const isLive = state.mode === "live";
    ["data-mode-pill", "mobile-mode-dot"].forEach((id) => {
      const el = document.getElementById(id);
      if (!el) return;
      el.textContent = isLive ? "Live" : "Snapshot";
      el.classList.toggle("is-live", isLive);
    });

    const rescanBtn = document.getElementById("rescan-btn");
    rescanBtn.title = isLive
      ? "Rescan repository files"
      : "Run `./docs/website/scripts/serve.sh` for live rescans";

    document.getElementById("sidebar-docs-list").innerHTML = (d.docs_pages || [])
      .map((p) => {
        const active = state.page === "docs" && state.selectedDocSlug === p.slug;
        return `<a href="#/docs/${esc(p.slug)}" class="sub-link ${active ? "active" : ""}">
          <span class="sub-link-left"><span class="sub-link-text" title="${esc(p.title)}">${esc(p.title)}</span></span>
        </a>`;
      })
      .join("");

    const sortedVms = [...d.vms].sort((a, b) => a.name.localeCompare(b.name));
    document.getElementById("sidebar-vm-list").innerHTML = sortedVms
      .map((vm) => {
        const active = state.page === "stacks" && state.selectedVm === vm.name;
        const dotColor = TYPE_COLORS[vm.vm_type] || "#94a3b8";
        return `<a href="#/stacks/${esc(vm.name)}" class="sub-link ${vm.enabled ? "" : "planned"} ${active ? "active" : ""}">
          <span class="sub-link-left">
            <span class="type-dot" style="background:${dotColor}"></span>
            <span class="sub-link-text">${esc(vm.name)}</span>
          </span>
          <span class="sub-link-meta">${esc(vm.primary_ip || "")}</span>
        </a>`;
      })
      .join("");
  }

  function parseHash() {
    const raw = (location.hash || "#/home").replace(/^#\/?/, "");
    const parts = raw.split("/").filter(Boolean);
    let page = parts[0] || "home";
    if (page === "architecture") page = "proxmox";
    if (page === "services") page = "stacks";
    if (page === "prerequisites" || page === "storage") page = "system";

    if (["home", "vms", "proxmox", "stacks", "system", "docs"].includes(page)) {
      state.page = page;
      if (page === "stacks") {
        state.selectedVm = parts[1] && parts[1] !== "all" ? parts[1] : null;
        state.stackTab = parts[2] === "readme" && state.selectedVm ? "readme" : "services";
      } else if (page === "docs") {
        state.selectedDocSlug = parts[1] || null;
      }
    } else {
      state.page = "home";
    }
  }

  function bindCommonEvents() {
    document.querySelectorAll("[data-copy]").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.preventDefault();
        e.stopPropagation();
        copyText(btn.dataset.copy, btn.dataset.copy);
      });
    });
    document.querySelectorAll("[data-copy-code]").forEach((btn) => {
      btn.addEventListener("click", () => {
        try { copyText(decodeURIComponent(btn.dataset.copyCode), "code"); }
        catch (_) { copyText(btn.dataset.copyCode, "code"); }
      });
    });
    document.querySelectorAll("[data-md-anchor]").forEach((link) => {
      link.addEventListener("click", (e) => {
        e.preventDefault();
        const target = document.getElementById(link.dataset.mdAnchor);
        if (target) target.scrollIntoView({ behavior: "smooth", block: "start" });
      });
    });
    document.querySelectorAll("[data-lightbox-src]").forEach((img) => {
      img.addEventListener("click", () => {
        const lb = document.getElementById("lightbox");
        const lbImg = document.getElementById("lightbox-img");
        const lbCap = document.getElementById("lightbox-caption");
        if (lb && lbImg) {
          lbImg.src = img.dataset.lightboxSrc;
          lbImg.alt = img.dataset.lightboxAlt || "";
          if (lbCap) lbCap.textContent = img.dataset.lightboxAlt || "";
          lb.classList.add("open");
        }
      });
    });
  }

  const pages = {};
  const binders = {};

  function render() {
    if (!state.data) return;
    document.querySelectorAll(".nav-link").forEach((a) => {
      a.classList.toggle("active", a.dataset.page === state.page);
    });
    updateSidebar();

    const main = document.getElementById("main-content");
    const renderer = pages[state.page];
    main.innerHTML = renderer ? renderer() : `<div class="panel"><div class="empty-state">Page not found.</div></div>`;

    bindCommonEvents();
    if (binders[state.page]) binders[state.page]();
  }

  function applyTheme(theme) {
    document.documentElement.setAttribute("data-theme", theme);
    try { localStorage.setItem("homelab-docs-theme", theme); } catch (_) {}
    const label = document.getElementById("theme-label");
    if (label) label.textContent = theme === "dark" ? "Light" : "Dark";
    const logoImg = document.getElementById("brand-logo-img");
    if (logoImg) {
      logoImg.src = `${ASSET_BASE}${theme === "light" ? "homelab_icon_black.png" : "homelab_icon_white.png"}`;
    }
  }

  function setupChrome() {
    const logoImg = document.getElementById("brand-logo-img");
    if (logoImg) logoImg.src = `${ASSET_BASE}homelab_icon_white.png`;
    const fav = document.getElementById("favicon-link");
    if (fav) fav.href = `${ASSET_BASE}homelab_icon_white.png`;

    const lb = document.getElementById("lightbox");
    const lbClose = document.getElementById("lightbox-close");
    if (lb) lb.addEventListener("click", (e) => { if (e.target === lb) lb.classList.remove("open"); });
    if (lbClose && lb) lbClose.addEventListener("click", () => lb.classList.remove("open"));
    document.addEventListener("keydown", (e) => { if (e.key === "Escape" && lb) lb.classList.remove("open"); });

    applyTheme(localStorage.getItem("homelab-docs-theme") || "dark");
    document.getElementById("theme-toggle").addEventListener("click", () => {
      applyTheme(document.documentElement.getAttribute("data-theme") === "light" ? "dark" : "light");
    });

    document.getElementById("rescan-btn").addEventListener("click", async () => {
      if (state.mode !== "live") {
        showToast("Run `./docs/website/scripts/serve.sh` for live rescans");
        return;
      }
      await loadData(true);
      render();
      showToast("Rescanned repository");
    });

    const sidebar = document.getElementById("sidebar");
    const backdrop = document.getElementById("sidebar-backdrop");
    const toggleDrawer = (open) => {
      sidebar.classList.toggle("open", open);
      backdrop.classList.toggle("open", open);
    };
    document.getElementById("mobile-menu-btn").addEventListener("click", () => toggleDrawer(!sidebar.classList.contains("open")));
    backdrop.addEventListener("click", () => toggleDrawer(false));
    sidebar.addEventListener("click", (e) => {
      if (e.target.closest("a") && window.innerWidth <= 900) toggleDrawer(false);
    });

    window.addEventListener("hashchange", () => {
      parseHash();
      render();
      window.scrollTo(0, 0);
    });
  }

  async function init() {
    setupChrome();
    parseHash();
    const ok = await loadData();
    if (!ok) {
      document.getElementById("main-content").innerHTML = `<div class="panel"><div class="panel-body">Run <code>./docs/website/scripts/build.sh</code> or <code>./docs/website/scripts/serve.sh</code>.</div></div>`;
      return;
    }
    render();
  }

  window.HomelabApp = {
    TYPE_COLORS,
    TYPE_LABELS,
    TYPE_ORDER,
    ASSET_BASE,
    extIcon,
    state,
    esc,
    iconHtml,
    formatRam,
    typeTag,
    statusText,
    domainScopeLabel,
    copyText,
    showToast,
    renderMarkdownLayout,
    render,
    pages,
    binders,
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
