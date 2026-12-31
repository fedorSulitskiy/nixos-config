# Ente on `nixos-local-server`

Operational documentation for the self-hosted Ente Photos deployment on `nixos-local-server` (`192.168.1.96`). It covers the working architecture, public access, certificate renewal, storage, account restrictions, migration history, and routine maintenance.

**Status:** 2026-12-31  
**Secrets:** This file intentionally contains no passwords, API tokens, private keys, recovery keys, or generated Ente credentials.

## 1. Safe shutdown, restart, and recovery

The server should boot into `nixos-local-server` automatically after power is restored. Docker, Ente, Caddy, OpenSSH, Fail2ban, and the Seagate mount should start automatically, and the existing Ente credentials are reused rather than regenerated.

### Preferred shutdown

Avoid cutting power while uploads or database writes are active:

1. In the web app, use **X → Stop uploads** and wait for activity to stop.
2. Stop Ente cleanly:

   ```bash
   sudo systemctl stop ente.service
   ```

3. Shut down the server:

   ```bash
   sudo systemctl poweroff
   ```

4. Wait until the machine and drive activity lights stop before disconnecting power.

### Restart

1. Reconnect power and ensure both USB drive enclosures are powered.
2. Press the server’s power button.
3. Let the default systemd-boot entry load; no boot selection should be needed.

The following should start automatically:

- `sshd`
- Docker
- `ente.service` and all four Ente containers
- Caddy
- Fail2ban
- `/srv/ente-storage` on the Seagate

### Verify after boot

```bash
hostname
findmnt /srv/ente-storage
systemctl --failed
systemctl is-active docker ente caddy sshd
docker-compose --project-name ente \
  --file /etc/ente/compose.yaml \
  --env-file /var/lib/ente/ente.env ps
```

Then check public health:

```bash
curl https://ente.fedor.systems:8443/ping
curl -I https://photos.fedor.systems:8443
curl https://s3.fedor.systems:8443/minio/health/live
docker exec ente-minio-1 mc ls h0
```

Inspect startup and database logs:

```bash
journalctl -b -u ente.service -u caddy.service --no-pager
docker logs ente-postgres-1
```

### If something does not start

- **Seagate missing or not mounted:** reconnect/check the drive and run `lsblk` and `findmnt /srv/ente-storage`. Ente deliberately refuses to start without its storage mount.
- **Public address changed:** update the `ente`, `s3`, and `photos` DNS `A` records because the WAN connection uses dynamic DHCP.
- **Boot failure:** select a previous known-good NixOS generation from systemd-boot. Generation 40 remains the older recovery option.
- **Uploads interrupted by power loss:** review **Completed / Skipped / Failed** and resume with the same folders and album mappings. Completed duplicates should be skipped.

The Verbatim source mount at `/mnt/verbatim-source` is **not** automatic and is not required for Ente to run. Remount it read-only only if the original source must be inspected or recopied:

```bash
mount -t vfat \
  -o ro,nosuid,nodev,noexec,utf8=1 \
  /dev/disk/by-uuid/16EE-3118 /mnt/verbatim-source
```

## 2. Architecture

Ente runs as a Docker Compose project named `ente`, managed by the NixOS `ente.service` systemd unit.

| Component | Image / implementation | Purpose |
|---|---|---|
| Museum | `ghcr.io/ente/server` | Ente API, accounts, metadata, and pre-signed S3 URLs |
| PostgreSQL | `postgres:15` | Account, collection, file, and encryption metadata |
| MinIO | `pgsty/silo` | S3-compatible encrypted photo/video object storage |
| Ente web | `ghcr.io/ente/web` | Photos web app on port 3000 and Albums on port 3002 |
| Caddy | Caddy `2.11.9` with `caddy-dns/cloudflare` `v0.2.4` | Public HTTPS, reverse proxy, and automatic certificate renewal |

The Compose stack deliberately has **no `socat` service**. Museum and all clients use the same public S3 endpoint instead of `localhost`.

### Configuration files

| File | Purpose |
|---|---|
| `flake.nix` | Adds `nixosConfigurations.nixos-local-server` |
| `hosts/local-server/configuration.nix` | Hostname, users, SSH, Caddy, firewall, and Seagate mount |
| `hosts/local-server/hardware-configuration.nix` | Audited root/boot filesystems and kernel hardware settings |
| `hosts/local-server/home.nix` | Pure GitHub-sourced Neovim Home Manager profile |
| `hosts/local-server/ente.nix` | Docker, Compose systemd unit, secret generation, and Ente template |
| `hosts/local-server/ente/compose.yaml` | Museum, web, PostgreSQL, and MinIO services |
| `hosts/local-server/ente/README.md` | This document |

## 3. Endpoints

### Public endpoints used by clients

| URL | Purpose |
|---|---|
| `https://ente.fedor.systems:8443` | Museum API. Enter this as the custom server in Ente phone/desktop apps |
| `https://photos.fedor.systems:8443` | Ente Photos web app for login, upload, viewing, and album management |
| `https://s3.fedor.systems:8443` | Encrypted object uploads/downloads through pre-signed S3 URLs |
| `https://ente.fedor.systems:8443/ping` | Museum health check; returns `pong` and the server ID |
| `https://s3.fedor.systems:8443/minio/health/live` | MinIO health check |

The port is required. Standard HTTPS without `:8443` is not the working public access method.

### Internal endpoints on the server

| Address | Purpose | Exposure |
|---|---|---|
| `http://127.0.0.1:8080` | Museum upstream to Caddy | Not forwarded by the router |
| `http://127.0.0.1:3000` | Photos web upstream to Caddy | Not forwarded by the router |
| `http://127.0.0.1:3002` | Albums web app | No public Albums hostname configured |
| `http://127.0.0.1:3200` | MinIO S3 upstream to Caddy | Not forwarded by the router |
| Container-only `5432` | Ente PostgreSQL | No host port and no public exposure |
| `3201` | MinIO console | Deliberately unpublished |
| `2112` | Museum metrics | Not exposed |
| TCP `22` | OpenSSH administration | LAN/key-based access only; no router forwarding |

MinIO browser CORS is restricted to:

```text
https://photos.fedor.systems:8443
```

## 4. Public network path

```text
Phone/browser
  -> public DNS (Cloudflare)
  -> 45.133.123.30:8443
  -> router WAN TCP 8443
  -> 192.168.1.96:443
  -> Caddy
  -> Museum :8080, Photos :3000, or MinIO :3200
```

### DNS records

The following Cloudflare `A` records point to `45.133.123.30`, with TTL `300` and **DNS only** (not Cloudflare CDN proxying):

| Name | Record |
|---|---|
| `ente.fedor.systems` | `A 45.133.123.30` |
| `s3.fedor.systems` | `A 45.133.123.30` |
| `photos.fedor.systems` | `A 45.133.123.30` |

No `AAAA` or `albums.fedor.systems` records are configured for this deployment.

The WAN connection uses dynamic DHCP. Its currently observed address is `45.133.123.30`, gateway `45.133.123.25`, on `access_dev1` / `1_INTERNET_R_VID_1001` (VLAN `1001`). If the public address changes, update all three DNS records.

### Router forwarding

The working mapping is:

| WAN connection | WAN port | Internal client | LAN port | Protocol | Status |
|---|---|---|---|---|---|
| `1_INTERNET_R_VID_1001` | `8443~8443` | `192.168.1.96` | `443~443` | TCP | Active |

Mappings for standard ports `80` and `443` were also created but those ports are blocked/filtered by the upstream network. They are not the working public path. A successful `8443` test proved that inbound NAT works and that only the standard ports were the problem.

Do **not** forward SSH, PostgreSQL, MinIO console, Museum, or application ports directly.

## 5. HTTPS and Cloudflare DNS-01

### Why a nonstandard port works while certificate renewal uses DNS

Public client traffic uses TCP `8443`. ACME HTTP-01 requires public port `80`, and TLS-ALPN-01 requires public port `443`; those are blocked. DNS-01 proves control of `fedor.systems` using temporary Cloudflare TXT records, so renewal requires no inbound challenge ports.

### Caddy configuration

The custom Caddy package is built with:

```nix
pkgs.caddy.withPlugins {
  plugins = ["github.com/caddy-dns/cloudflare@v0.2.4"];
  hash = "sha256-i43rOra4tvTQJzl9Zw+yQTLYwt37XxJWzsU9YG9Jev8=";
}
```

Global configuration includes:

```caddyfile
acme_dns cloudflare {file./run/credentials/caddy.service/cloudflare_api_token}
servers {
    protocols h1 h2
}
```

- `acme_dns` selects DNS-01 for ACME. HTTP-01 and TLS-ALPN-01 are not fallback challenges when this is configured.
- `protocols h1 h2` disables HTTP/3. This prevents browsers from trying the blocked standard HTTPS port before falling back to TCP `8443`.
- Caddy’s persistent data directory is `/var/lib/caddy`.

### Cloudflare token handling

The restricted Cloudflare token has only:

- **Zone Read**
- **DNS Write**

for the single zone `fedor.systems`. It is not a Global API Key.

The token is stored outside Git at:

```text
/var/lib/ente/cloudflare_api_token
```

with root-only mode `0600`. Systemd loads it through `LoadCredential`, and Caddy reads it at:

```text
/run/credentials/caddy.service/cloudflare_api_token
```

The token never enters the repository, generated Caddyfile, Nix store, or command-line arguments.

A bounded staging test for `acme-test.fedor.systems` obtained a certificate successfully using `dns-01`. The test service and artifacts were removed afterward. Production renewal uses the normal ACME production issuers and Caddy’s persistent data directory.

## 6. Disks and data layout

### Physical disks

| Disk | Device | Role and treatment |
|---|---|---|
| Kingston SA400S37480G, 480 GB | `/dev/sda` | Internal NixOS system SSD: OS, Ente PostgreSQL, generated config, Caddy state, and tools |
| Samsung HD204UI, 2 TB, inside Verbatim USB enclosure | `/dev/sdb` | Original photo/video source. VFAT, label `VERBATIM HD`, UUID `16EE-3118`. Used read-only with UTF-8 at `/mnt/verbatim-source`; now unmounted and stored |
| Seagate Expansion HDD, 10 TB | `/dev/sdc2` | Main Ente storage. EXT4 label `ENTE_DATA`, UUID `b122a26b-ed18-465e-b8f6-d2a1bd15fedd`, mounted at `/srv/ente-storage` |

The Verbatim source was not formatted or modified. The Seagate main partition was intentionally formatted after a path comparison found matching library paths, and the Verbatim copy remained available as the authoritative source.

### Seagate mount

`configuration.nix` declares:

```text
/dev/disk/by-uuid/b122a26b-ed18-465e-b8f6-d2a1bd15fedd
  -> /srv/ente-storage (ext4)
```

Options: `defaults,nosuid,nodev,noexec,noatime,nofail,errors=remount-ro`.

`ente.service` uses `RequiresMountsFor=/srv/ente-storage`, and its pre-start script checks `mountpoint -q` before creating anything. This prevents accidental object writes to the internal SSD if the Seagate is absent. `nofail` allows the OS/SSH to boot without the data drive, while Ente correctly refuses to start without it.

### Directory layout

| Path | Contents |
|---|---|
| `/srv/ente-storage/minio` | Ente encrypted object data: photos, thumbnails, and videos |
| `/srv/ente-storage/originals/Pictures` | Unencrypted original `Pictures` migration copy |
| `/srv/ente-storage/originals/Видео` | Unencrypted original `Видео` migration copy |
| `/srv/ente-storage/backups` | Reserved for future backup jobs; no automatic backup schedule is configured yet |
| `/var/lib/ente/postgres` | Ente PostgreSQL data on the internal SSD |
| `/var/lib/ente/museum.yaml` | Generated Museum configuration and secrets, mode `0600` |
| `/var/lib/ente/ente.env` | Generated Compose credentials, mode `0600` |
| `/var/lib/ente/data` | Additional read-only Museum data mount |

### Seagate incident and recovery

On 2026-12-31, the Seagate reported an unrecovered read/medium error, followed by a USB disconnect during active writes. The EXT4 journal aborted and MinIO began returning I/O errors. All Ente containers were stopped, and a stale SFTP session holding three `FotoFrame` files was terminated before the Seagate was normally unmounted. Device letters changed during reconnection; the UUID remained the correct identifier.

The following recovery artifacts were created on the internal SSD:

| Artifact | Purpose |
|---|---|
| `/var/lib/ente-rescue-20261231.tar.gz` | Root-only archive of Ente configuration, PostgreSQL data, Caddy state, `/etc/nixos`, and the CLI vault key. SHA256: `9a73364267e8d85c468cbdac41dea8adddc59a4d7e4f699f39fe606708f6719a` |
| `/var/lib/ente-rescue/minio` | Best-effort rescue of 10,711 readable MinIO objects, approximately 7.4 GiB |
| `/var/lib/ente-rescue/INCOMPLETE-BACKUP.txt` | Explicit warning that this MinIO rescue is incomplete |
| `/var/lib/ente-rescue/rsync-errors.log` | Seven object paths that could not be read |
| `/var/lib/ente-rescue/scan-errors.log` | Additional `du`/`find` read errors |
| `/var/lib/ente-rescue/rsync-main.log` | Rescue transfer statistics and exit status |

The best-effort rescue used `rsync --ignore-errors` and is **not a complete backup**. The seven unreadable objects corresponded to four files in the **FotoFrame** album:

| Ente file ID | Filename | Action taken |
|---|---|---|
| `10003563` | `FF1478.JPG` | Moved to Trash |
| `10003564` | `FF1480.JPG` | Moved to Trash |
| `10003565` | `FF1477.JPG` | Moved to Trash |
| `10003566` | `FF1479.JPG` | Moved to Trash |

Those four records were moved to Trash through Ente’s official `/files/trash` API and remain recoverable for 30 days. They were not permanently deleted. The Verbatim originals remain available for replacement uploads. Do not empty Trash until replacement uploads have been verified.

The Seagate was subsequently remounted read-write. EXT4 reported journal recovery complete, and `errors=remount-ro` was added to the declarative mount options so future errors force a read-only state. Ente is running again, but the medium error means the drive remains a hardware risk. This recovery does not prove that the drive is healthy or that every object is readable.

Do not place JPEG/video files directly into MinIO’s `/data` layout and expect Ente to see them. Ente requires client-side encryption and matching PostgreSQL metadata.

## 7. Original library migration

The Verbatim source was mounted read-only with UTF-8 support, preserving Russian/Cyrillic paths such as `Видео`, `Алла`, `Федя`, and `Федя Art`. After the copy and verification completed, it was unmounted and disconnected for storage. It is not needed for normal Ente operation and can be remounted read-only for replacement uploads.

The detached `ente-originals-copy.service` copied:

| Directory | Regular files | Verification |
|---|---:|---|
| `Pictures` | 105,460 | 0 path/size differences |
| `Видео` | 2,474 | 0 path/size differences |
| **Total** | **107,934** | **0 differences** |

The final copy used approximately 1.8 TiB. The Seagate had approximately 6.8 TiB free afterward. Full content checksum comparison was not performed; rsync transfer plus file counts and path/size dry-run comparisons completed successfully.

### Web import to Ente

The supported import used here is **Upload → Folder in the Ente web app**, not Ente CLI. Ente CLI does not provide a supported photo import command.

For workstation uploads, the Seagate originals are mounted read-only at:

```text
/tmp/opencode/ente-originals
```

A dedicated ED25519 key at `/tmp/opencode/ente-originals-readonly` is restricted server-side to:

```text
internal-sftp -R
```

SSHFS also uses `ro`, `noexec`, `nosuid`, `nodev`, `contain_symlinks`, reconnect, and keepalive settings. The existing administrator SSH key is unchanged.

For each batch:

1. Open `https://photos.fedor.systems:8443`.
2. Choose **Upload → Folder**.
3. Select one top-level source folder.
4. Choose **Single album** to keep that root folder as the album.
5. Keep the browser tab open until completion.
6. Review **Completed / Skipped / Failed** before starting the next batch.

Important behavior:

- Duplicate detection requires the same filename and content hash. Use identical folder/album mappings when resuming.
- Albums are flat. Separate-album mode uses leaf folder names and can merge same-named folders.
- Non-media files such as PDFs and `Thumbs.db` are skipped.
- Maximum individual file size is 10 GB.
- Web upload has no background sync after the tab closes; reselect the same folder to resume manually.

After all uploads finish, stop active uploads and unmount with:

```bash
fusermount3 -u /tmp/opencode/ente-originals
```

Only then remove the temporary restricted key from root’s `authorized_keys` and delete the local key material, with explicit approval.

## 8. Accounts and security

- Five self-hosted accounts were created: one administrator and four family accounts.
- Self-hosted accounts are separate from hosted Ente accounts, even when using the same email address.
- The first account is explicitly whitelisted as administrator with user ID `1580559962386438`.
- Registration is disabled in `museum.yaml` with `internal.disable-registration: true`.
- The administrator quota was raised through the official Ente CLI to **100 TB** (`109,951,162,777,600 bytes`) and 100 years. Other accounts currently retain their original 10 GiB quotas.
- No SMTP is configured. Signup verification codes appear in Museum logs. Do not share those logs publicly.
- Save each account’s recovery key separately and securely; recovery keys are not stored in this repository.

Registration disabling does **not** disable anonymous public album links. No public Albums hostname is configured, but review any public links before sharing them because the full link grants access.

OpenSSH remains enabled on port 22 with public-key authentication only:

```text
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
```

There is no router forwarding for SSH. `fedor` is a wheel user, and root-key access remains as a recovery path.

### Log handling

Caddy and Museum logs can contain sensitive session material, including authorization headers and verification codes. Do not paste unredacted access logs into chat, bug reports, or public channels. Restrict log access and redact tokens before sharing.

## 9. NixOS host details

- Hostname: `nixos-local-server`
- Hardware: MEDION CRAWLER E10, Intel i5-10300H, 8 CPUs, 23 GiB RAM
- Network: `enp7s0f1` with DHCP on `192.168.1.96`
- Current OS: NixOS `27.05.20261226.08188e7` (pre-release)
- Compatibility setting: `system.stateVersion = "24.11"` (intentionally preserved)
- Docker: `29.10.2`
- Docker Compose: `5.8.1`
- Neovim: `0.13.0`, configured through Home Manager using the pinned GitHub source
- OpenCode: `2.6.7`
- Boot: systemd-boot with the previous NixOS 24.11 generation retained for rollback

### Power management

The server is configured never to sleep on lid close and never to enter suspend or hibernation:

```nix
services.logind.settings.Login = {
  HandleLidSwitch = "ignore";
  HandleLidSwitchExternalPower = "ignore";
  HandleLidSwitchDocked = "ignore";
};
systemd.sleep.settings.Sleep = {
  AllowSuspend = false;
  AllowHibernation = false;
  AllowHybridSleep = false;
  AllowSuspendThenHibernate = false;
};
```

All three live logind lid properties were restarted and verified as `ignore`. `systemd.sleep.enable` was not used because it is not a stock NixOS option.

After the hostname migration, the normal rebuild command automatically selects this host:

```bash
sudo nixos-rebuild switch --flake /etc/nixos
```

Use the explicit attribute for the first migration or when the live hostname does not match:

```bash
sudo nixos-rebuild switch --flake '/etc/nixos#nixos-local-server'
```

## 10. Routine operations

### Service status

```bash
systemctl status ente.service caddy.service docker.service
systemctl --failed
```

### Compose containers

```bash
docker-compose \
  --project-name ente \
  --file /etc/ente/compose.yaml \
  --env-file /var/lib/ente/ente.env \
  ps
```

Expected project containers: `ente-museum-1`, `ente-web-1`, `ente-postgres-1`, and `ente-minio-1`.

### Health checks

```bash
curl https://ente.fedor.systems:8443/ping
curl -I https://photos.fedor.systems:8443
curl https://s3.fedor.systems:8443/minio/health/live
docker exec ente-minio-1 mc ls h0
```

Expected buckets: `b2-eu-cen`, `wasabi-eu-central-2-v3`, and `scw-eu-fr-v3`.

### Stop/start Ente

```bash
sudo systemctl stop ente.service
sudo systemctl start ente.service
```

Stopping interrupts active uploads. Prefer waiting for a batch to finish or use **X → Stop uploads** first.

**Never use `docker compose down --volumes` for this deployment.** It can permanently delete the Ente database and uploaded photos.

### Storage checks

```bash
findmnt /srv/ente-storage
df -h /srv/ente-storage
du -sh /srv/ente-storage/minio /srv/ente-storage/originals
```

## 11. Backups and upgrades

### Required backup material

Back up all of these together:

1. `/var/lib/ente/museum.yaml` and `/var/lib/ente/ente.env`
2. Ente PostgreSQL data, preferably through a consistent `pg_dump` backup
3. `/srv/ente-storage/minio`
4. `/var/lib/caddy`
5. `/var/lib/ente/cloudflare_api_token`
6. Each user’s recovery key and the root-only CLI vault key at `/root/.config/ente-cli/vault-key`
7. `/etc/nixos` and the unencrypted original library where available

Object data alone is not a complete restore: database metadata, file/collection keys, configuration, and user recovery material are required. The Verbatim source and Seagate `originals` copies provide an additional unencrypted recovery path, but they do not preserve Ente album/database state.

No automatic backup schedule has been configured yet. `/srv/ente-storage/backups` is only a reserved directory. Implement and test a full restore before relying on this instance as the only copy.

### Container upgrades

The Compose image references follow registry defaults rather than immutable Ente release digests. Before upgrading:

1. Back up configuration, database, and object storage.
2. Record working image digests.
3. Pull deliberately rather than automatically tracking updates during a rebuild.
4. Restart and verify login, upload, download, thumbnails, and S3 health.

Do not use volume-deleting commands during upgrades. If Caddy or the Cloudflare plugin version changes, update and re-verify the pinned `caddy.withPlugins` vendor hash.

## 12. Migration history and cleanup

- Audited the original NixOS 24.11 host and its old Docker/PostgreSQL applications.
- Added the third flake host with Neovim, OpenCode, OpenSSH, and Ente.
- Built the host locally, copied the closure, and migrated via `boot` plus planned reboot to handle the large NixOS upgrade safely.
- Migrated MinIO from the internal SSD to the dedicated Seagate EXT4 mount.
- Copied the original Verbatim library read-only and verified both directory trees.
- Created and restricted five accounts, raised the administrator quota, and validated web/phone access.
- Moved public access from blocked standard ports to working TCP `8443`.
- Disabled HTTP/3 to avoid failed QUIC fallback on other networks.
- Added and staging-tested Cloudflare DNS-01 renewal.
- Recovered from the Seagate’s USB disconnect and aborted journal, created a configuration archive plus an explicitly incomplete best-effort MinIO rescue, and moved the four affected FotoFrame records to Trash.
- Remounted the Seagate with journal recovery complete and made `errors=remount-ro` persistent.
- Configured logind and systemd sleep settings so the laptop never suspends or hibernates on lid close.
- Removed eight stopped legacy containers and deleted the obsolete legacy PostgreSQL data after approval.
- Removed the unused `/root/result` symlink and old `/root/go` module cache.

The previous system generation and configuration backup remain available for recovery even though legacy application data was intentionally discarded.

## 13. Known limitations

- Public URLs must include `:8443`.
- Standard ports `80` and `443` remain blocked by the upstream network.
- Dynamic WAN address changes require updating the three DNS `A` records.
- The Seagate has a recorded medium error and remains a hardware risk. `/var/lib/ente-rescue/minio` is explicitly incomplete, so it must not be treated as a full restore source.
- No automatic Ente backup schedule or SMTP delivery is configured.
- Web imports require the browser tab to remain open; resume is manual.
- Container images are not pinned to immutable Ente release digests.
- Public Albums is not configured. Review sharing behavior before enabling it.

## Official references

- Ente self-hosting: https://ente.com/help/self-hosting/
- Ente object storage: https://ente.com/help/self-hosting/administration/object-storage
- Ente users and registration: https://ente.com/help/self-hosting/administration/users
- Ente backups: https://ente.com/help/self-hosting/administration/backup
- Caddy automatic HTTPS: https://caddyserver.com/docs/automatic-https
- Caddy Cloudflare plugin: https://github.com/caddy-dns/cloudflare
- Cloudflare API tokens: https://developers.cloudflare.com/fundamentals/api/get-started/create-token/
