/* Proxmox architecture topology, inspector, bridges, DNAT, and firewall matrix */
(() => {
  "use strict";
  const App = window.HomelabApp;
  const { TYPE_COLORS, TYPE_ORDER, esc, typeTag, statusText, state, render } = App;

  function buildTopologySvg() {
    const d = state.data;
    const vms = d.vms;
    const byZone = (z) => vms.filter((v) => v.primary_zone === z);

    const W = 1040;
    const nodeW = 148;
    const nodeH = 52;
    const nodes = new Map();
    const zones = [];

    const placeZone = (id, label, sub, x, y, w, h, zoneVms, cols = 1) => {
      zones.push({ id, label, sub, x, y, w, h });
      const padX = 14, padTop = 38, gapX = 12, gapY = 10;
      zoneVms.forEach((vm, idx) => {
        const col = idx % cols;
        const row = Math.floor(idx / cols);
        const nx = x + padX + col * (nodeW + gapX);
        const ny = y + padTop + row * (nodeH + gapY);
        nodes.set(vm.name, { x: nx, y: ny, cx: nx + nodeW / 2, cy: ny + nodeH / 2, vm, color: TYPE_COLORS[vm.vm_type] || "#94a3b8" });
      });
    };

    const hostX = W / 2 - 140;
    zones.push({ id: "lan", label: "vmbr0 · LAN / Internet", sub: `192.168.1.0/24 · ${d.domains.host_lan_ip}`, x: hostX, y: 16, w: 280, h: 72 });
    nodes.set("proxmox-host", { x: hostX + 66, y: 34, cx: hostX + 140, cy: 56, vm: { name: "proxmox-host", primary_ip: d.domains.host_lan_ip, enabled: true, vm_type: "infra", virtual: true, specs: {}, interfaces: [], routes: [] }, color: "#64748b" });

    const gwVms = byZone("gw");
    placeZone("gw", "vmbr1 · GW", "10.10.1.0/24", 350, 128, Math.max(200, gwVms.length * (nodeW + 12) + 16), 102, gwVms, Math.max(1, gwVms.length));
    placeZone("vpn", "vmbr4 · VPN", "10.10.4.0/24", 756, 128, 176, 102, byZone("vpn"), 1);

    const mgmtVms = byZone("mgmt");
    placeZone("mgmt", "vmbr2 · MGMT", "10.10.2.0/24", 24, 272, 336, Math.max(176, 48 + Math.ceil(mgmtVms.length / 2) * 62), mgmtVms, 2);
    placeZone("dmz", "vmbr3 · VLAN 30 DMZ", "10.10.30.0/24", 412, 290, 190, 112, byZone("dmz"), 1);
    placeZone("jail", "vmbr3 · VLAN 33 JAIL", "10.10.33.0/24", 756, 290, 186, 112, byZone("jail"), 1);

    const extVms = byZone("extern");
    const intVms = byZone("intern");
    const srvH = Math.max(Math.ceil(extVms.length / 2), Math.ceil(intVms.length / 2)) * 62 + 54;
    placeZone("extern", "vmbr3 · VLAN 31 EXTERN", "10.10.31.0/24", 24, 482, 336, srvH, extVms, 2);
    placeZone("intern", "vmbr3 · VLAN 32 INTERN", "10.10.32.0/24", 412, 482, 336, srvH, intVms, 2);

    const edges = [];
    const seen = new Set();
    const addEdge = (from, to, layer, dashed = false) => {
      if (!nodes.has(from) || !nodes.has(to) || from === to) return;
      const key = `${layer}:${from}->${to}`;
      if (seen.has(key)) return;
      seen.add(key);
      edges.push({ from, to, layer, dashed });
    };

    addEdge("proxmox-host", "firewall-gw", "dnat");
    for (const r of d.firewall_traffic) {
      if (r.firewall === "firewall-gw" && r.type === "DNAT") {
        for (const dst of r.dests) addEdge("firewall-gw", dst, "dnat");
      }
      if (r.firewall === "firewall-mgmt" && r.action === "accept") {
        for (const src of r.sources) for (const dst of r.dests) {
          if (nodes.has(src) && nodes.has(dst)) addEdge(src, dst, "mgmt", true);
        }
      }
      if (r.firewall === "firewall-srv" && r.action === "accept") {
        for (const src of r.sources) for (const dst of r.dests) {
          if (nodes.has(src) && nodes.has(dst)) addEdge(src, dst, "eastwest");
        }
      }
    }
    addEdge("firewall-gw", "firewall-mgmt", "mgmt", true);
    addEdge("firewall-gw", "vpn", "dnat");
    addEdge("firewall-gw", "harness", "dnat", true);
    if (nodes.has("jump")) addEdge("jump", "firewall-mgmt", "mgmt", true);
    if (nodes.has("management")) addEdge("management", "firewall-mgmt", "mgmt", true);
    for (const sr of d.swag_routes) {
      if (sr.target_vm && sr.target_vm !== "reverse-proxy") addEdge("reverse-proxy", sr.target_vm, "rp");
    }
    for (const vm of vms) {
      for (const rt of vm.routes) {
        if (nodes.has(rt.via_vm)) addEdge(vm.name, rt.via_vm, "routes", true);
      }
    }

    const totalH = 482 + srvH + 28;
    const selected = state.archSelected;
    const connected = new Set();
    if (selected) {
      connected.add(selected);
      for (const e of edges) {
        if (!state.archLayers[e.layer]) continue;
        if (e.from === selected) connected.add(e.to);
        if (e.to === selected) connected.add(e.from);
      }
    }

    const zonesSvg = zones
      .map(
        (z) => `<g>
          <rect x="${z.x}" y="${z.y}" width="${z.w}" height="${z.h}" rx="10"
                fill="none" stroke="var(--border-strong)" stroke-width="1" stroke-dasharray="${z.id === "lan" ? "4 3" : "0"}" />
          <text x="${z.x + 12}" y="${z.y + 17}" class="topo-zone-label">${esc(z.label)}</text>
          <text x="${z.x + 12}" y="${z.y + 30}" class="topo-zone-sub">${esc(z.sub)}</text>
        </g>`
      )
      .join("");

    const edgesSvg = edges
      .filter((e) => state.archLayers[e.layer])
      .map((e) => {
        const a = nodes.get(e.from), b = nodes.get(e.to);
        const cx = (a.cx + b.cx) / 2 - (b.cy - a.cy) * 0.08;
        const cy = (a.cy + b.cy) / 2 + (b.cx - a.cx) * 0.04;
        const isHi = selected && (e.from === selected || e.to === selected);
        const isDim = selected && !isHi;
        const col = e.layer === "rp" ? "#94a3b8" : e.layer === "dnat" ? "#f59e0b" : e.layer === "mgmt" ? "#a78bfa" : e.layer === "eastwest" ? "#34d399" : "#64748b";
        return `<path class="topo-edge ${isHi ? "highlighted" : ""} ${isDim ? "dimmed" : ""}"
          d="M ${a.cx} ${a.cy} Q ${cx} ${cy} ${b.cx} ${b.cy}"
          stroke="${col}" stroke-width="${isHi ? 2.2 : 1.25}" stroke-opacity="${isHi ? 0.95 : 0.45}"
          stroke-dasharray="${e.dashed ? "4 4" : "0"}">
          <title>${esc(e.from)} → ${esc(e.to)} (${esc(e.layer)})</title>
        </path>`;
      })
      .join("");

    const nodesSvg = [...nodes.values()]
      .map(({ x, y, vm, color }) => {
        const isSel = selected === vm.name;
        const isDim = selected && !connected.has(vm.name);
        const meta = vm.virtual ? "Host" : `#${vm.vm_id} · ${vm.enabled ? "ready" : "planned"}`;
        return `<g class="topo-node ${isSel ? "selected" : ""} ${isDim ? "dimmed" : ""}" data-arch-node="${esc(vm.name)}">
          <rect class="node-box" x="${x}" y="${y}" width="${nodeW}" height="${nodeH}" rx="7"
                stroke="${color}" stroke-dasharray="${vm.enabled ? "0" : "4 3"}" />
          <text x="${x + 10}" y="${y + 18}" class="topo-node-title">${esc(vm.name)}</text>
          <text x="${x + 10}" y="${y + 32}" class="topo-node-ip">${esc(vm.primary_ip || "")}</text>
          <text x="${x + 10}" y="${y + 44}" class="topo-node-meta">${esc(meta)}</text>
        </g>`;
      })
      .join("");

    return `<svg id="topo-svg" viewBox="0 0 ${W} ${totalH}" width="${W}" height="${totalH}" style="transform:scale(${state.archZoom})">
      ${zonesSvg}
      <g>${edgesSvg}</g>
      <g>${nodesSvg}</g>
    </svg>`;
  }

  function renderArchInspector() {
    const d = state.data;
    const name = state.archSelected;
    if (!name) {
      return `<div class="inspector-panel">
        <div class="panel-title">Inspector</div>
        <p style="font-size:12.5px;color:var(--text-muted);margin:8px 0 0">Click any VM node to inspect its interfaces, static routes, and firewall rules.</p>
        <div class="inspector-section">
          <div class="inspector-heading">VM Types</div>
          <div class="kv-list">
            ${TYPE_ORDER.map((t) => `<div class="kv-item">${typeTag(t)}<span style="color:var(--text-dim)">${d.vms.filter((v) => v.vm_type === t).length}</span></div>`).join("")}
          </div>
        </div>
      </div>`;
    }
    if (name === "proxmox-host") {
      return `<div class="inspector-panel">
        <div style="display:flex;justify-content:space-between;align-items:center">
          <span class="panel-title">proxmox-host</span>
          <button type="button" class="btn-ghost-sm" id="arch-clear-sel">Clear</button>
        </div>
        <div class="inspector-section">
          <div class="inspector-heading">Host DNAT (<code>vmbr0</code>)</div>
          <div class="kv-list">
            ${d.proxmox.dnat_rules.map((r) => `<div class="kv-item"><span class="mono">${esc(r.proto)}/${esc(r.dport)}</span><span class="mono">${esc(r.destination)}</span></div>`).join("")}
          </div>
        </div>
      </div>`;
    }
    const vm = d.vms.find((v) => v.name === name);
    if (!vm) return "";
    const matchingFw = d.firewall_traffic.filter((r) => r.sources.includes(vm.name) || r.dests.includes(vm.name));
    return `<div class="inspector-panel">
      <div style="display:flex;justify-content:space-between;align-items:center">
        <span class="panel-title">${esc(vm.name)} <span class="vm-id">#${esc(vm.vm_id)}</span></span>
        <button type="button" class="btn-ghost-sm" id="arch-clear-sel">Clear</button>
      </div>
      <div style="display:flex;gap:8px;align-items:center;margin-top:8px">
        ${typeTag(vm.vm_type)}
        ${statusText(vm.enabled)}
        <a href="#/stacks/${esc(vm.name)}" style="font-size:12px;margin-left:auto">Open stack →</a>
      </div>
      <div class="inspector-section">
        <div class="inspector-heading">Interfaces (${vm.interfaces.length})</div>
        <div class="kv-list">
          ${vm.interfaces.map((i) => `<div class="kv-item"><span>${esc(i.bridge)}${i.vlan ? `.${i.vlan}` : ""}</span><span class="mono">${esc(i.ipv4)}</span></div>`).join("")}
        </div>
      </div>
      ${vm.routes.length ? `<div class="inspector-section"><div class="inspector-heading">Static Routes</div><div class="kv-list">${vm.routes.map((r) => `<div class="kv-item"><span class="mono">${esc(r.network)}</span><span class="mono">via ${esc(r.via_vm)}</span></div>`).join("")}</div></div>` : ""}
      <div class="inspector-section">
        <div class="inspector-heading">Router Rules (${matchingFw.length})</div>
        <div class="kv-list">
          ${matchingFw.slice(0, 12).map((r) => `<div style="font-size:11.5px;border-bottom:1px solid var(--border);padding-bottom:4px">
            <span style="color:var(--text-dim)">${esc(r.firewall)} · ${esc(r.type)}</span>
            <div class="mono">${esc(r.sources.join(","))} → ${esc(r.dests.join(","))} (${esc(r.proto)}/${esc(r.ports.join(","))})</div>
          </div>`).join("") || `<span style="color:var(--text-dim)">None.</span>`}
        </div>
      </div>
    </div>`;
  }

  App.pages.proxmox = () => {
    const d = state.data;
    const f = state.fwFilter;
    const q = f.q.trim().toLowerCase();

    const fwRows = d.firewall_traffic.filter((r) => {
      if (f.fw !== "all" && r.firewall !== f.fw) return false;
      if (f.type !== "all" && r.type !== f.type) return false;
      if (q) {
        const hay = `${r.firewall} ${r.type} ${r.action} ${r.sources.join(" ")} ${r.dests.join(" ")} ${r.ports.join(" ")} ${r.comment}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });

    const layerBtn = (key, label) =>
      `<button type="button" class="layer-toggle ${state.archLayers[key] ? "active" : ""}" data-arch-layer="${key}">${label}</button>`;

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">Proxmox</h1>
          <p class="page-subtitle">Host bridges, VLANs, VM routing, and firewall rules.</p>
        </div>
      </div>

      <div class="arch-layout">
        <div class="arch-canvas-panel">
          <div class="arch-toolbar">
            <div class="arch-layers">
              ${layerBtn("dnat", "DNAT")}
              ${layerBtn("rp", "Reverse Proxy")}
              ${layerBtn("eastwest", "East-West")}
              ${layerBtn("mgmt", "Management")}
              ${layerBtn("routes", "Static Routes")}
            </div>
            <div class="arch-zoom">
              <button type="button" class="btn-ghost-sm" id="zoom-out">−</button>
              <button type="button" class="btn-ghost-sm" id="zoom-reset">${Math.round(state.archZoom * 100)}%</button>
              <button type="button" class="btn-ghost-sm" id="zoom-in">+</button>
            </div>
          </div>
          <div class="svg-viewport">${buildTopologySvg()}</div>
        </div>
        ${renderArchInspector()}
      </div>

      <div class="panel">
        <div class="panel-header"><h2 class="panel-title">Bridges &amp; VLANs</h2></div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Bridge</th><th>Subnet</th><th>Host IP</th><th>VLANs</th><th>Purpose</th></tr></thead>
            <tbody>
              ${d.proxmox.bridges.map((b) => `<tr>
                <td class="mono" style="font-weight:600">${esc(b.name)}</td>
                <td class="mono">${esc(b.subnet || "—")}</td>
                <td class="mono">${esc(b.address || "L2 only")}</td>
                <td class="mono" style="font-size:12px;color:var(--text-muted)">${b.vlan_aware ? b.vids.map((id) => `${id} (${d.proxmox.vlans[id] || ""})`).join(", ") : "—"}</td>
                <td style="color:var(--text-muted)">${esc(b.comment || "—")}${b.masquerade ? " · MASQUERADE" : ""}</td>
              </tr>`).join("")}
            </tbody>
          </table>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header"><h2 class="panel-title">Host DNAT (<code>vmbr0</code>)</h2></div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Scope</th><th>Source</th><th>Port</th><th>Proto</th><th>Destination</th></tr></thead>
            <tbody>
              ${d.proxmox.dnat_rules.map((r) => `<tr>
                <td>${r.scope === "external" ? "External / Any" : "LAN only"}</td>
                <td class="mono">${esc(r.source)}</td>
                <td class="mono" style="font-weight:600">${esc(r.dport)}</td>
                <td class="mono">${esc(r.proto)}</td>
                <td class="mono">${esc(r.destination)} <span style="color:var(--text-dim)">(${esc(r.target_vm)})</span></td>
              </tr>`).join("")}
            </tbody>
          </table>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header">
          <h2 class="panel-title">Firewall Traffic Matrix</h2>
          <div style="display:flex;flex-wrap:wrap;gap:8px;align-items:center">
            <input id="fw-search" class="search-input" style="min-width:170px;padding:5px 9px" type="search" placeholder="Search…" value="${esc(f.q)}" />
            <select id="fw-router" class="filter-select">
              <option value="all" ${f.fw === "all" ? "selected" : ""}>All routers</option>
              <option value="firewall-gw" ${f.fw === "firewall-gw" ? "selected" : ""}>firewall-gw</option>
              <option value="firewall-mgmt" ${f.fw === "firewall-mgmt" ? "selected" : ""}>firewall-mgmt</option>
              <option value="firewall-srv" ${f.fw === "firewall-srv" ? "selected" : ""}>firewall-srv</option>
            </select>
            <select id="fw-type" class="filter-select">
              <option value="all" ${f.type === "all" ? "selected" : ""}>DNAT + FORWARD</option>
              <option value="DNAT" ${f.type === "DNAT" ? "selected" : ""}>DNAT</option>
              <option value="FORWARD" ${f.type === "FORWARD" ? "selected" : ""}>FORWARD</option>
            </select>
          </div>
        </div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Router</th><th>Type</th><th>Action</th><th>Source</th><th>Destination</th><th>Proto / Port(s)</th><th>Notes</th></tr></thead>
            <tbody>
              ${fwRows.map((r) => `<tr>
                <td class="mono">${esc(r.firewall)}</td>
                <td class="mono" style="color:var(--text-dim)">${esc(r.type)}</td>
                <td class="mono">${esc(r.action.toUpperCase())}</td>
                <td class="mono">${esc(r.sources.join(", "))}</td>
                <td class="mono">${esc(r.dests.join(", "))}</td>
                <td class="mono">${esc(r.proto)}/${esc(r.ports.join(", "))}</td>
                <td style="color:var(--text-muted)">${esc(r.comment || "")}</td>
              </tr>`).join("")}
            </tbody>
          </table>
        </div>
      </div>
    `;
  };

  App.binders.proxmox = () => {
    document.querySelectorAll("[data-arch-node]").forEach((node) => {
      node.addEventListener("click", () => {
        const name = node.dataset.archNode;
        state.archSelected = state.archSelected === name ? null : name;
        render();
      });
    });
    const clearSel = document.getElementById("arch-clear-sel");
    if (clearSel) clearSel.addEventListener("click", () => { state.archSelected = null; render(); });
    document.querySelectorAll("[data-arch-layer]").forEach((btn) => {
      btn.addEventListener("click", () => { state.archLayers[btn.dataset.archLayer] = !state.archLayers[btn.dataset.archLayer]; render(); });
    });
    const zIn = document.getElementById("zoom-in");
    const zOut = document.getElementById("zoom-out");
    const zReset = document.getElementById("zoom-reset");
    if (zIn) zIn.addEventListener("click", () => { state.archZoom = Math.min(2, +(state.archZoom + 0.15).toFixed(2)); render(); });
    if (zOut) zOut.addEventListener("click", () => { state.archZoom = Math.max(0.55, +(state.archZoom - 0.15).toFixed(2)); render(); });
    if (zReset) zReset.addEventListener("click", () => { state.archZoom = 1; render(); });

    const fwSearch = document.getElementById("fw-search");
    if (fwSearch) {
      fwSearch.addEventListener("input", () => {
        state.fwFilter.q = fwSearch.value;
        const pos = fwSearch.selectionStart;
        render();
        const next = document.getElementById("fw-search");
        if (next) { next.focus(); next.setSelectionRange(pos, pos); }
      });
    }
    const fwRouter = document.getElementById("fw-router");
    if (fwRouter) fwRouter.addEventListener("change", () => { state.fwFilter.fw = fwRouter.value; render(); });
    const fwType = document.getElementById("fw-type");
    if (fwType) fwType.addEventListener("change", () => { state.fwFilter.type = fwType.value; render(); });
  };
})();
