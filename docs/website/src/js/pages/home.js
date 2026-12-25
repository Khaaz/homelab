/* Home (root README.md) and Documentation (docs/*.md) pages */
(() => {
  "use strict";
  const App = window.HomelabApp;
  const { esc, extIcon, renderMarkdownLayout, state } = App;

  App.pages.home = () => {
    const d = state.data;
    const ghReadmeUrl = `${d.repo_url || "https://github.com/Khaaz/homelab"}/blob/main/README.md`;
    return `
      <div class="home-topbar">
        <nav class="home-links" aria-label="Sections">
          <a href="#/vms" class="home-nav-link">VMs</a>
          <a href="#/stacks" class="home-nav-link">Stacks</a>
          <a href="#/proxmox" class="home-nav-link">Proxmox</a>
          <a href="#/system" class="home-nav-link">System</a>
        </nav>
        <a href="${esc(ghReadmeUrl)}" target="_blank" rel="noopener noreferrer" class="home-nav-link" style="display:inline-flex;align-items:center;gap:5px">README on GitHub ${extIcon}</a>
      </div>
      ${
        d.readme
          ? renderMarkdownLayout(d.readme.content, d.readme.path)
          : `<div class="panel"><div class="panel-body empty-state">No README.md found.</div></div>`
      }
    `;
  };

  App.pages.docs = () => {
    const d = state.data;
    const repoUrl = (d.repo_url || "https://github.com/Khaaz/homelab").replace(/\/$/, "");
    const pages = d.docs_pages || [];

    if (state.selectedDocSlug) {
      const page = pages.find((p) => p.slug === state.selectedDocSlug);
      if (!page) {
        return `<div class="panel"><div class="empty-state">Guide <code>${esc(state.selectedDocSlug)}</code> not found.</div></div>`;
      }
      return `
        <div class="doc-toolbar">
          <div class="doc-breadcrumb">
            <a href="#/docs">Documentation</a>
            <span>/</span>
            <span class="mono">${esc(page.filename)}</span>
          </div>
          <a href="${esc(repoUrl)}/blob/main/${esc(page.path)}" target="_blank" rel="noopener noreferrer" class="btn-ghost-sm" style="color:var(--text-muted);border-color:var(--border-strong);display:inline-flex;align-items:center;gap:5px;padding:4px 10px">GitHub ${extIcon}</a>
        </div>
        ${renderMarkdownLayout(page.content, page.path)}
      `;
    }

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">Documentation</h1>
          <p class="page-subtitle">Reference guides from <code>docs/*.md</code>.</p>
        </div>
      </div>
      <div class="docs-grid">
        ${pages
          .map(
            (p) => `<a href="#/docs/${esc(p.slug)}" class="doc-card">
              <div class="doc-card-title">${esc(p.title)}</div>
              <div class="doc-card-summary">${esc(p.summary || "")}</div>
              <div style="font-size:11px;color:var(--text-dim)" class="mono">${esc(p.filename)}</div>
            </a>`
          )
          .join("")}
      </div>
    `;
  };
})();
