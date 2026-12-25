/* System page — persistence tiers, NAS exports & mounts, backups, and hardware */
(() => {
  "use strict";
  const App = window.HomelabApp;
  const { esc, typeTag, statusText, state } = App;

  const TIER_INFO = {
    A: "Reseedable: 100% recreated from Git, global-config.toml, and _setup/ scripts on a fresh wipe.",
    B: "NAS Files: Plain user files stored directly on the durable 8 TB NAS HDD (/data).",
    C: "DB Backup: Live database on local VM NVMe with scheduled dumps to /mnt/backups and first-boot restore.",
  };

  App.pages.system = () => {
    const d = state.data;
    const sortedVms = [...d.vms].sort((a, b) => a.name.localeCompare(b.name));

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">System</h1>
          <p class="page-subtitle">Persistence tiers, NAS exports &amp; mounts, Tier C backups, and kernel/hardware prerequisites.</p>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header">
          <h2 class="panel-title">Per-VM Requirements</h2>
          <span style="font-size:12px;color:var(--text-dim)">Safe HDD + reseed everything else</span>
        </div>
        <div class="tier-legend">
          <div class="tier-legend-item">
            <span class="tier-legend-title">Tier A — Reseedable</span>
            <span class="tier-legend-desc">Disposable VM disk. Fully rebuilt from Git, <code>global-config.toml</code>, and <code>_setup/</code> scripts with no saved NAS data required.</span>
          </div>
          <div class="tier-legend-item">
            <span class="tier-legend-title">Tier B — NAS Files</span>
            <span class="tier-legend-desc">Plain user files (media library, cloud documents, photos) stored directly on the durable 8 TB NAS HDD (<code>/data</code>), preserved across reinstalls.</span>
          </div>
          <div class="tier-legend-item">
            <span class="tier-legend-title">Tier C — DB Backup</span>
            <span class="tier-legend-desc">Live databases run on local VM NVMe (avoiding NFS locking issues), with scheduled dumps to <code>/mnt/backups</code> and automatic first-boot restore.</span>
          </div>
        </div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>VM</th><th>Type</th><th>Status</th><th>Tiers</th><th>NAS Mounts</th><th>Backups</th><th>Kernel / Hardware</th></tr></thead>
            <tbody>
              ${sortedVms.map((vm) => `<tr>
                <td><a href="#/stacks/${esc(vm.name)}" class="mono" style="font-weight:600;color:var(--text)">${esc(vm.name)}</a></td>
                <td>${typeTag(vm.vm_type)}</td>
                <td>${statusText(vm.enabled)}</td>
                <td>${vm.persistence_tiers.map((t) => `<span class="tag tag-mono" style="margin-right:3px" title="${esc(TIER_INFO[t] || "")}">${esc(t)}</span>`).join("")}</td>
                <td class="mono" style="font-size:12px">${
                  vm.nas_mounts.length
                    ? vm.nas_mounts.map((m) => `${esc(m.nfs_export)} → ${esc(m.mount_path)}`).join("<br/>")
                    : vm.name === "nas"
                    ? "8 TB HDD (/data)"
                    : `<span style="color:var(--text-dim)">—</span>`
                }</td>
                <td style="font-size:12px">${
                  vm.backup_jobs.length
                    ? `${vm.backup_enabled ? "Enabled" : "Disabled"} (${vm.backup_jobs.length})`
                    : `<span style="color:var(--text-dim)">—</span>`
                }</td>
                <td class="mono" style="font-size:12px;color:var(--text-muted)">${esc(
                  [vm.kernel, ...vm.pci_devices, ...vm.devices.map((dv) => dv.split(":")[0])].join(" · ")
                )}</td>
              </tr>`).join("")}
            </tbody>
          </table>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header"><h2 class="panel-title">NAS Exports (<code>apps/nas/infra/init.sh</code>)</h2></div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Export</th><th>Protocol</th><th>Allowed Clients</th><th>Mounted By</th></tr></thead>
            <tbody>
              ${d.nas_exports.nfs.map((e) => `<tr>
                <td class="mono" style="font-weight:600">${esc(e.path)}</td>
                <td class="mono" style="color:var(--text-muted)">NFSv4</td>
                <td class="mono" style="font-size:12px;color:var(--text-muted)">${e.clients.map((c) => `${c.label} (${c.mode})`).join(", ")}</td>
                <td class="mono" style="font-size:12px">${e.mounted_by.length ? e.mounted_by.map((m) => `${esc(m.vm)} → ${esc(m.mount_path)}`).join("<br/>") : `<span style="color:var(--text-dim)">—</span>`}</td>
              </tr>`).join("")}
              ${d.nas_exports.samba.map((s) => `<tr>
                <td class="mono" style="font-weight:600">[${esc(s.name)}] → ${esc(s.path)}</td>
                <td class="mono" style="color:var(--text-muted)">SMB2+</td>
                <td class="mono" style="font-size:12px;color:var(--text-muted)">LAN (${s.guest ? "guest" : "auth"}, ${s.read_only ? "ro" : "rw"})</td>
                <td style="color:var(--text-dim)">LAN clients</td>
              </tr>`).join("")}
            </tbody>
          </table>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header"><h2 class="panel-title">Tier C Backup Jobs</h2></div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>VM</th><th>App</th><th>Engine</th><th>Schedule</th><th>Retention</th><th>Destination</th><th>Auto-Restore</th></tr></thead>
            <tbody>
              ${d.backup_jobs.map((b) => `<tr>
                <td><a href="#/stacks/${esc(b.vm)}" class="mono" style="font-weight:600;color:var(--text)">${esc(b.vm)}</a></td>
                <td>${esc(b.app)}</td>
                <td class="mono">${esc(b.type)}</td>
                <td>${esc(b.cadence)}${b.from_cron ? `<div class="svc-sub">${esc(b.schedule)}</div>` : ""}</td>
                <td class="mono">keep ${esc(b.retention)}</td>
                <td class="mono" style="font-size:12px">${esc(b.destination)}</td>
                <td style="font-size:12px;color:${b.has_restore_hook ? "var(--text)" : "var(--text-dim)"}">${b.has_restore_hook ? "Wired" : "Missing hook"}</td>
              </tr>`).join("")}
            </tbody>
          </table>
        </div>
      </div>
    `;
  };
})();
