/* VMs inventory page (A-Z default; groupable by Type or Network) */
(() => {
  "use strict";
  const App = window.HomelabApp;
  const {
    TYPE_ORDER, TYPE_LABELS,
    esc, formatRam, typeTag, statusText, state, render,
  } = App;

  function renderVmCard(vm) {
    const primaryNic = vm.interfaces[0] || {};
    const extraBridges = (vm.bridges || []).filter((b) => b !== vm.primary_bridge);
    const networkLabel = primaryNic.vlan
      ? `${primaryNic.bridge} · VLAN ${primaryNic.vlan}`
      : `${primaryNic.bridge || "—"}${extraBridges.length ? ` (+${extraBridges.length})` : ""}`;

    return `
      <a href="#/stacks/${esc(vm.name)}" class="vm-card ${vm.enabled ? "" : "planned"}">
        <div class="vm-card-top">
          <div class="vm-card-name-row">
            <span class="vm-name">${esc(vm.name)}</span>
            <span class="vm-id">#${esc(vm.vm_id)}</span>
          </div>
          ${typeTag(vm.vm_type)}
        </div>
        <p class="vm-desc">${esc(vm.description || "Infrastructure VM.")}</p>
        <div class="vm-card-meta">
          <div class="vm-meta-item">
            <span class="vm-meta-label">Network</span>
            <span class="vm-meta-val">${esc(networkLabel)}</span>
          </div>
          <div class="vm-meta-item">
            <span class="vm-meta-label">IP</span>
            <span class="vm-meta-val">${esc(vm.primary_ip || "—")}</span>
          </div>
          <div class="vm-meta-item">
            <span class="vm-meta-label">Specs</span>
            <span class="vm-meta-val">${vm.specs.cores}c · ${formatRam(vm.specs.ram_size)} · ${vm.specs.disk_size}G</span>
          </div>
        </div>
        <div class="vm-card-foot">
          ${statusText(vm.enabled)}
          <span>Open stack →</span>
        </div>
      </a>
    `;
  }

  App.pages.vms = () => {
    const d = state.data;
    const f = state.vmFilters;
    const q = f.q.trim().toLowerCase();

    const filtered = d.vms
      .filter((vm) => {
        if (f.status === "ready" && !vm.enabled) return false;
        if (f.status === "planned" && vm.enabled) return false;
        if (q) {
          const hay = [
            vm.name, vm.vm_type, vm.primary_ip, vm.description,
            ...(vm.bridges || []),
            ...vm.interfaces.map((i) => `${i.ipv4} ${i.zone} ${i.bridge}`),
            ...vm.services.map((s) => `${s.name} ${s.service}`),
          ].join(" ").toLowerCase();
          if (!hay.includes(q)) return false;
        }
        return true;
      })
      .sort((a, b) => a.name.localeCompare(b.name));

    const readyCount = d.vms.filter((v) => v.enabled).length;
    const plannedCount = d.vms.length - readyCount;

    let contentHtml = "";
    if (!filtered.length) {
      contentHtml = `<div class="panel"><div class="empty-state">No VMs match the current filters.</div></div>`;
    } else if (f.groupBy === "alpha") {
      contentHtml = `<div class="vm-grid">${filtered.map(renderVmCard).join("")}</div>`;
    } else if (f.groupBy === "type") {
      contentHtml = TYPE_ORDER.map((t) => {
        const list = filtered.filter((v) => v.vm_type === t);
        if (!list.length) return "";
        return `<section class="group-section">
          <div class="group-header">
            <h2 class="group-title">${esc(TYPE_LABELS[t])}</h2>
            <span class="group-count">${list.length}</span>
          </div>
          <div class="vm-grid">${list.map(renderVmCard).join("")}</div>
        </section>`;
      }).join("");
    } else if (f.groupBy === "bridge") {
      const bridges = [...new Set(filtered.map((v) => v.primary_bridge).filter(Boolean))].sort();
      contentHtml = bridges.map((br) => {
        const list = filtered.filter((v) => v.primary_bridge === br);
        const brInfo = d.proxmox.bridges.find((b) => b.name === br);
        const sub = brInfo && brInfo.subnet ? ` · ${brInfo.subnet}` : "";
        return `<section class="group-section">
          <div class="group-header">
            <h2 class="group-title">${esc(br)}${esc(sub)}</h2>
            <span class="group-count">${list.length}</span>
          </div>
          <div class="vm-grid">${list.map(renderVmCard).join("")}</div>
        </section>`;
      }).join("");
    }

    const segBtn = (key, label) =>
      `<button type="button" class="seg-btn ${f.groupBy === key ? "active" : ""}" data-group-by="${key}">${label}</button>`;

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">VMs</h1>
          <p class="page-subtitle">Select a VM to inspect its stack, networks, ports, and README.</p>
        </div>
        <span class="page-count">${readyCount} ready · ${plannedCount} planned</span>
      </div>

      <div class="toolbar">
        <input id="vm-search" class="search-input" type="search" placeholder="Search VMs, IPs, apps…" value="${esc(f.q)}" />
        <select id="vm-status" class="filter-select">
          <option value="all" ${f.status === "all" ? "selected" : ""}>All statuses</option>
          <option value="ready" ${f.status === "ready" ? "selected" : ""}>Ready only</option>
          <option value="planned" ${f.status === "planned" ? "selected" : ""}>Planned only</option>
        </select>
        <div class="seg-control" role="group" aria-label="Group VMs">
          ${segBtn("alpha", "A–Z")}
          ${segBtn("type", "Type")}
          ${segBtn("bridge", "Network")}
        </div>
      </div>

      ${contentHtml}
    `;
  };

  App.binders.vms = () => {
    const vmSearch = document.getElementById("vm-search");
    if (vmSearch) {
      vmSearch.addEventListener("input", () => {
        state.vmFilters.q = vmSearch.value;
        const pos = vmSearch.selectionStart;
        render();
        const next = document.getElementById("vm-search");
        if (next) { next.focus(); next.setSelectionRange(pos, pos); }
      });
    }
    const vmStatus = document.getElementById("vm-status");
    if (vmStatus) vmStatus.addEventListener("change", () => { state.vmFilters.status = vmStatus.value; render(); });
    document.querySelectorAll("[data-group-by]").forEach((btn) => {
      btn.addEventListener("click", () => { state.vmFilters.groupBy = btn.dataset.groupBy; render(); });
    });
  };
})();
