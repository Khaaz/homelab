# NAS VM

Single-HDD Alpine NFSv4 / Samba storage VM (`INTERN` VLAN `32`, `10.10.32.30`, `order_tier: 2`).

> **Phase 6 Note**: This Alpine single-HDD VM is planned to migrate to **TrueNAS SCALE** (multi-HDD ZFS pool) when additional storage hardware is added.

## Safe-HDD Persistence Role ("Safe HDD + Reseed Everything Else")

The passed-through 8 TB SATA HDD (`/data`) is the **only durable storage** across full bare-metal reinstalls (`apps/nas/infra/init.sh` uses `blkid` to skip formatting an existing `ext4` filesystem):

- `/data/media` — Private media library & torrent/cross-seed hardlinks (scoped strictly to `media-server` `10.10.31.11`, `media-management` `10.10.32.11`, and LAN `192.168.1.0/24`)
- `/data/cloud` — Private file-native cloud storage (`nextcloud/data`, `immich`; scoped strictly to `cloud` `10.10.32.12`)
- `/data/apps/{extern,intern}` — Zone-isolated persistent app files (`EXTERN` `10.10.31.0/24` vs `INTERN` `10.10.32.0/24`; each app stack manages its own `<app>` subfolder inside `/mnt/apps-data`)
- `/data/share` — General LAN NAS share (NFSv4 `192.168.1.0/24` + Samba `[share]`)
- `/data/backups/{extern,intern}` — Zone-isolated exports for **opt-in Tier C** database backups (`BACKUP_ENABLED=false` default; each app stack manages its own `<app>` subfolder inside `/mnt/backups`)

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
