# NAS VM

Single-HDD Alpine NFSv4 / Samba storage VM (`INTERN` VLAN `32`, `10.10.32.30`, `order_tier: 2`).

> **Phase 6 Note**: This Alpine single-HDD VM is planned to migrate to **TrueNAS SCALE** (multi-HDD ZFS pool) when additional storage hardware is added.

## Safe-HDD Persistence Role ("Safe HDD + Reseed Everything Else")

The passed-through 8 TB SATA HDD (`/data`) is the **only durable storage** across full bare-metal reinstalls (`apps/nas/infra/init.sh` uses `blkid` to skip formatting an existing `ext4` filesystem):

- `/data/media` — Media library & torrent/cross-seed hardlinks (`media-management`, `media-server`)
- `/data/cloud` — File-native user storage (`nextcloud/data`, `immich`)
- `/data/apps` — Durable app files (e.g., `yamtrack`)
- `/data/share` — LAN Samba/NFS shares
- `/data/backups/<app>` *(Planned — Phase 1C)* — Scoped exports for **opt-in Tier C** database backups (`BACKUP_ENABLED=false` default; e.g., `jellyfin`, `seerr`, `yamtrack`, `cloud`, `home-automation`), mounted only to the owning VM.

## Configuration

- **OS**: Alpine Linux (`docker: false`)
- **Disk**: SATA controller passthrough (`pci_sata_mapping`) mounted at `/data`
- **Network**: `vmbr3` VLAN `32` (`INTERN`), `10.10.32.30/24`
- **Services**: NFSv4 exports (`/etc/exports`) + Samba (`smb.conf`) for LAN access

## Troubleshooting

```bash
# Check NFS Server Status
ssh admin@10.10.32.30
rc-service nfs status
exportfs -v

# Check Mount on Client
mount | grep nfs
df -h | grep nfs
```
