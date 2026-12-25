/* Stacks page — always shows Stacks header, VM pills (no All), filters, then VM block & details */
(() => {
  "use strict";
  const App = window.HomelabApp;
  const {
    TYPE_COLORS, extIcon,
    esc, iconHtml, typeTag, statusText, domainScopeLabel,
    renderMarkdownLayout, state, render,
  } = App;

  App.pages.stacks = () => {
    const d = state.data;
    const f = state.stackFilters;
    const q = f.q.trim().toLowerCase();
    const sortedVms = [...d.vms].sort((a, b) => a.name.localeCompare(b.name));

    if (!sortedVms.length) {
      return `<div class="page-header"><div><h1 class="page-title">Stacks</h1></div></div>
        <div class="panel"><div class="empty-state">No VMs found.</div></div>`;
    }

    // Default to the first VM alphabetically when none is selected
    const vmObj = (state.selectedVm && sortedVms.find((v) => v.name === state.selectedVm)) || sortedVms[0];
    state.selectedVm = vmObj.name;

    // 1. Always-visible Stacks page title & description
    const pageHeaderHtml = `
      <div class="page-header">
        <div>
          <h1 class="page-title">Stacks</h1>
          <p class="page-subtitle">Docker networks, ports, domains, auth gates, and stack READMEs.</p>
        </div>
      </div>
    `;

    // 2. VM selector pills (no "All")
    const pillsHtml = `
      <div class="vm-pill-bar">
        ${sortedVms
          .map(
            (v) => `<button type="button" class="vm-pill ${vmObj.name === v.name ? "active" : ""} ${v.enabled ? "" : "planned"}" data-select-vm="${esc(v.name)}">
              <span class="type-dot" style="background:${TYPE_COLORS[v.vm_type] || "#94a3b8"}"></span>
              ${esc(v.name)}
            </button>`
          )
          .join("")}
      </div>
    `;

    // 3. Search & container filters (above VM info block on Docker Services tab)
    const filtersHtml = (state.stackTab === "services" && vmObj.docker)
      ? `
        <div class="toolbar">
          <input id="stack-search" class="search-input" type="search" placeholder="Search service, IP, port, domain…" value="${esc(f.q)}" />
          <select id="stack-domain-scope" class="filter-select">
            <option value="all" ${f.domainScope === "all" ? "selected" : ""}>All domains</option>
            <option value="internal" ${f.domainScope === "internal" ? "selected" : ""}>Internal only</option>
            <option value="external" ${f.domainScope === "external" ? "selected" : ""}>External only</option>
            <option value="both" ${f.domainScope === "both" ? "selected" : ""}>Both (internal &amp; external)</option>
            <option value="none" ${f.domainScope === "none" ? "selected" : ""}>No domain</option>
          </select>
          <label class="toggle-check">
            <input id="stack-agents" type="checkbox" ${f.showAgents ? "checked" : ""} />
            Agents &amp; backups
          </label>
          <label class="toggle-check">
            <input id="stack-prestart" type="checkbox" ${f.showPrestart ? "checked" : ""} />
            Pre-start &amp; build
          </label>
        </div>
      `
      : "";

    // 4. Selected VM description & metadata block with Services | README tabs
    const repoUrl = (d.repo_url || "https://github.com/Khaaz/homelab").replace(/\/$/, "");
    const netSummary = (vmObj.bridges || []).join(", ") +
      (vmObj.interfaces.some((i) => i.vlan)
        ? ` (VLAN ${[...new Set(vmObj.interfaces.map((i) => i.vlan).filter(Boolean))].join(", ")})`
        : "");
    const dockerNetSummary = vmObj.docker_networks.length
      ? vmObj.docker_networks.map((n) => `${n.subnet || "—"}`).join(", ")
      : "Non-Docker VM";

    const vmHeaderHtml = `
      <div class="stack-header">
        <div class="stack-title-row">
          <div class="stack-title-left">
            <h2 class="page-title" style="font-size:21px">${esc(vmObj.name)}</h2>
            <span class="vm-id">#${esc(vmObj.vm_id)}</span>
            ${typeTag(vmObj.vm_type)}
            ${statusText(vmObj.enabled)}
          </div>
          ${
            vmObj.readme
              ? `<a href="${esc(repoUrl)}/blob/main/${esc(vmObj.readme.path)}" target="_blank" rel="noopener noreferrer" class="btn-ghost-sm" style="color:var(--text-muted);border-color:var(--border-strong);display:inline-flex;align-items:center;gap:5px;padding:5px 10px">GitHub ${extIcon}</a>`
              : ""
          }
        </div>
        ${vmObj.description ? `<p class="page-subtitle" style="margin-top:8px">${esc(vmObj.description)}</p>` : ""}

        <div class="stack-meta-grid">
          <div class="vm-meta-item">
            <span class="vm-meta-label">Network</span>
            <span class="vm-meta-val">${esc(netSummary || "—")}</span>
          </div>
          <div class="vm-meta-item">
            <span class="vm-meta-label">VM IP(s)</span>
            <div style="display:flex;flex-wrap:wrap;gap:4px;margin-top:2px">
              ${vmObj.interfaces.map((i) => `<button type="button" class="copy-chip" data-copy="${esc(i.ipv4.split("/")[0])}">${esc(i.ipv4)}</button>`).join("")}
            </div>
          </div>
          <div class="vm-meta-item">
            <span class="vm-meta-label">Docker Network</span>
            <span class="vm-meta-val">${esc(dockerNetSummary)}</span>
          </div>
          <div class="vm-meta-item">
            <span class="vm-meta-label">Host Firewall</span>
            <span class="vm-meta-val" title="SSH: ${esc(vmObj.nftables.ssh_allowed.join(", ") || "drop")}">SSH: ${esc(vmObj.nftables.ssh_allowed.length ? vmObj.nftables.ssh_allowed[0].split(" ")[0] : "drop")}</span>
          </div>
        </div>

        <div class="stack-tabs">
          <div class="tab-group">
            <a href="#/stacks/${esc(vmObj.name)}" class="tab-btn ${state.stackTab === "services" ? "active" : ""}">Services</a>
            ${
              vmObj.readme
                ? `<a href="#/stacks/${esc(vmObj.name)}/readme" class="tab-btn ${state.stackTab === "readme" ? "active" : ""}">README</a>`
                : ""
            }
          </div>
        </div>
      </div>
    `;

    // README tab content
    if (state.stackTab === "readme") {
      const body = vmObj.readme
        ? renderMarkdownLayout(vmObj.readme.content, vmObj.readme.path)
        : `<div class="panel"><div class="empty-state">No README.md found for this VM.</div></div>`;
      return `${pageHeaderHtml}${pillsHtml}${vmHeaderHtml}${body}`;
    }

    // 5. Containers / Components / Host Firewall sections
    const rows = [];
    for (const s of vmObj.services) {
      const isAgentOrBackup = s.role === "agent" || s.role === "backup";
      const isPrestartOrBuild = s.role === "init" || s.role === "build";
      if (isAgentOrBackup && !f.showAgents) continue;
      if (isPrestartOrBuild && !f.showPrestart) continue;
      if (f.domainScope !== "all" && s.domain_scope !== f.domainScope) continue;
      if (q) {
        const hay = [
          vmObj.name, s.name, s.service, s.image, s.docker_ip, s.auth_gate,
          ...s.networks,
          ...s.ports.map((p) => `${p.host_port} ${p.container_port} ${p.env_var || ""}`),
          ...(s.domains?.internal || []),
          ...(s.domains?.external || []),
        ].join(" ").toLowerCase();
        if (!hay.includes(q)) continue;
      }
      rows.push(s);
    }

    const infraBlock =
      !vmObj.docker && vmObj.infra_components.length
        ? `<div class="panel">
             <div class="panel-header"><h2 class="panel-title">Components</h2></div>
             <div class="table-wrap">
               <table>
                 <thead><tr><th>Component</th><th>Category</th><th>Description</th></tr></thead>
                 <tbody>
                   ${vmObj.infra_components
                     .map(
                       (c) => `<tr>
                         <td>
                           <div class="svc-cell">
                             ${iconHtml(c.icon_url, c.name, 22)}
                             ${c.repo_url ? `<a class="app-name-link" href="${esc(c.repo_url)}" target="_blank" rel="noopener noreferrer">${esc(c.name)} ${extIcon}</a>` : `<span class="app-name">${esc(c.name)}</span>`}
                           </div>
                         </td>
                         <td><span class="tag">${esc(c.category)}</span></td>
                         <td style="color:var(--text-muted)">${esc(c.description)}</td>
                       </tr>`
                     )
                     .join("")}
                 </tbody>
               </table>
             </div>
           </div>`
        : "";

    const dockerTable = vmObj.docker
      ? `
        <div class="panel">
          <div class="panel-header">
            <h2 class="panel-title">Containers</h2>
            <span class="group-count">${rows.length}</span>
          </div>
          <div class="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>Service</th>
                  <th>UI</th>
                  <th>Docker Network / IP</th>
                  <th>Ports</th>
                  <th>Domains</th>
                  <th>Auth</th>
                </tr>
              </thead>
              <tbody>
                ${
                  rows.length
                    ? rows
                        .map((svc) => {
                          const title = svc.repo_url
                            ? `<a class="app-name-link" href="${esc(svc.repo_url)}" target="_blank" rel="noopener noreferrer">${esc(svc.name)} ${extIcon}</a>`
                            : `<span class="app-name">${esc(svc.name)}</span>`;
                          const portsHtml = svc.ports.length
                            ? `<div class="cell-stack">${svc.ports
                                .map((p) => {
                                  const map = p.host_port ? `${p.host_port}→${p.container_port}/${p.protocol}` : `${p.container_port}/${p.protocol}`;
                                  const note = p.via_container ? `via ${p.via_container}` : p.forwarded_for ? `→ ${p.forwarded_for}` : "";
                                  return `<div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap">
                                    <button type="button" class="copy-chip" data-copy="${esc(p.host_port || p.container_port)}">${esc(map)}</button>
                                    ${note ? `<span style="font-size:11px;color:var(--text-dim)">${esc(note)}</span>` : ""}
                                  </div>`;
                                })
                                .join("")}</div>`
                            : `<span style="color:var(--text-dim)">—</span>`;

                          const allHosts = [...(svc.domains?.internal || []), ...(svc.domains?.external || [])];
                          const domainsHtml =
                            svc.domain_scope === "none"
                              ? `<span style="color:var(--text-dim)">—</span>`
                              : `<div class="cell-stack">
                                  <span style="font-size:11.5px;font-weight:600;color:var(--text)">${esc(domainScopeLabel(svc.domain_scope))}</span>
                                  ${allHosts.slice(0, 3).map((h) => `<span class="domain-host">${esc(h)}</span>`).join("")}
                                  ${allHosts.length > 3 ? `<span style="font-size:11px;color:var(--text-dim)">+${allHosts.length - 3} more</span>` : ""}
                                </div>`;

                          const netLabel = svc.network_mode === "host" ? "host" : svc.docker_ip || "—";
                          const netName = svc.networks && svc.networks.length ? svc.networks.join(", ") : "";

                          return `<tr>
                            <td>
                              <div class="svc-cell">
                                ${iconHtml(svc.icon_url, svc.name, 22)}
                                <div>
                                  <div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap">
                                    ${title}
                                    ${svc.role !== "app" ? `<span class="tag">${esc(svc.role)}</span>` : ""}
                                  </div>
                                  <div class="svc-sub">${esc(svc.image || (svc.build ? "local build" : "—"))}</div>
                                </div>
                              </div>
                            </td>
                            <td style="color:${svc.has_ui ? "var(--text)" : "var(--text-dim)"};font-size:12.5px">${svc.has_ui ? "Yes" : "—"}</td>
                            <td>
                              <div class="mono" style="font-size:12px">${esc(netLabel)}</div>
                              ${netName ? `<div style="font-size:11px;color:var(--text-dim)">${esc(netName)}</div>` : ""}
                            </td>
                            <td>${portsHtml}</td>
                            <td>${domainsHtml}</td>
                            <td style="font-size:12px;color:var(--text-muted)">${esc(svc.auth_gate)}</td>
                          </tr>`;
                        })
                        .join("")
                    : `<tr><td colspan="6" class="empty-state">No services match the current filters.</td></tr>`
                }
              </tbody>
            </table>
          </div>
        </div>
      `
      : "";

    const fwSummaryBlock =
      (vmObj.nftables.input_rules.length || vmObj.nftables.ssh_allowed.length)
        ? `<div class="panel">
             <div class="panel-header"><h2 class="panel-title">Host Firewall Rules (<code>nftable.conf</code>)</h2></div>
             <div class="table-wrap">
               <table>
                 <thead><tr><th>Action</th><th>Proto / Port(s)</th><th>Allowed / Matched Sources</th><th>Notes</th></tr></thead>
                 <tbody>
                   ${vmObj.nftables.ssh_allowed.length ? `<tr><td class="mono">ACCEPT</td><td class="mono">tcp/22</td><td class="mono">${esc(vmObj.nftables.ssh_allowed.join(", "))}</td><td style="color:var(--text-muted)">SSH</td></tr>` : ""}
                   ${vmObj.nftables.dozzle_allowed.length ? `<tr><td class="mono">ACCEPT</td><td class="mono">tcp/7007</td><td class="mono">${esc(vmObj.nftables.dozzle_allowed.join(", "))}</td><td style="color:var(--text-muted)">Dozzle agent</td></tr>` : ""}
                   ${vmObj.nftables.input_rules.map((r) => `<tr><td class="mono">${esc(r.action.toUpperCase())}</td><td class="mono">${esc(r.proto)}/${esc(r.ports.join(", "))}</td><td class="mono">${esc(r.source_labels.join(", "))}</td><td style="color:var(--text-muted)">${esc(r.comment || "")}</td></tr>`).join("")}
                 </tbody>
               </table>
             </div>
           </div>`
        : "";

    return `${pageHeaderHtml}${pillsHtml}${filtersHtml}${vmHeaderHtml}${infraBlock}${dockerTable}${fwSummaryBlock}`;
  };

  App.binders.stacks = () => {
    document.querySelectorAll("[data-select-vm]").forEach((pill) => {
      pill.addEventListener("click", () => {
        location.hash = `#/stacks/${pill.dataset.selectVm}`;
      });
    });
    const stackSearch = document.getElementById("stack-search");
    if (stackSearch) {
      stackSearch.addEventListener("input", () => {
        state.stackFilters.q = stackSearch.value;
        const pos = stackSearch.selectionStart;
        render();
        const next = document.getElementById("stack-search");
        if (next) { next.focus(); next.setSelectionRange(pos, pos); }
      });
    }
    const domainScope = document.getElementById("stack-domain-scope");
    if (domainScope) domainScope.addEventListener("change", () => { state.stackFilters.domainScope = domainScope.value; render(); });
    const agentsChk = document.getElementById("stack-agents");
    if (agentsChk) agentsChk.addEventListener("change", () => { state.stackFilters.showAgents = agentsChk.checked; render(); });
    const prestartChk = document.getElementById("stack-prestart");
    if (prestartChk) prestartChk.addEventListener("change", () => { state.stackFilters.showPrestart = prestartChk.checked; render(); });
  };
})();
