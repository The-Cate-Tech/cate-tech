# Rocky Workstation — Build Reference

Keep this file updated as you add/change things. If you ever reinstall Rocky from scratch, paste this whole document into a new conversation with Claude and say "help me rebuild this from a fresh Rocky install" — it has everything needed to reproduce the setup deliberately, without reintroducing cruft picked up along the way.

## Hardware
- MSI MAG B550 Tomahawk, Ryzen 5900X, 128GB Crucial Pro DDR4
- RTX 4070 Ti Super
- Noctua NH-D15 cooler, all-Noctua case fans, FLP02 case
- EZ Cap capture card
- 2x NVMe SSD (WDC SN530 953.9G, Crucial P3 465.8G)
- Storage drives (see layout below)

## OS
- Rocky Linux 10.2 "Red Quartz", KDE Plasma / Wayland

## Storage Layout

**`rl` volume group (general system — root/home/swap):**
- `nvme0n1` (WDC SN530) — swap (32G) + contributes to `rl-home`
- `nvme1n1` (Crucial P3) — root (70G) + contributes to `rl-home`
- `sdb` (Crucial BX500 1TB) — `/boot`, `/boot/efi` + contributes to `rl-home`
- `sdf` (TEAM 2TB SSD) — contributes to `rl-home`
- Total `rl-home`: ~4.1TB

**`resolve_vg` (dedicated, striped LVM pool):**
- 2x Crucial 1TB SSDs (`sda` MX500, `sdd` BX500), striped (`lvcreate -i2 -I256`)
- XFS, label `resolve_prj` (12-char label limit!), mounted at `/mnt/resolve_projects`
- Purpose: DaVinci Resolve Studio project files + cache, kept separate from general pool for performance/timeline work
- Not part of LVM `rl` group — standalone VG

**Static storage (standalone, not LVM):**
- 8TB Seagate HDD (ST8000DM004), XFS, label `static_stg`, mounted at `/mnt/static_storage`
- Folders: `media/movies`, `media/tv`, `media/music` (Jellyfin libraries), `files` (general static storage)

## Software Stack

**RPM Fusion** (free + nonfree) — enabled for FFmpeg/codec support:
```
sudo dnf install -y https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-$(rpm -E %rhel).noarch.rpm https://mirrors.rpmfusion.org/nonfree/el/rpmfusion-nonfree-release-$(rpm -E %rhel).noarch.rpm
```

**Jellyfin** — installed via RPM Fusion, NOT the official jellyfin.org repo (that repo returns HTTP 410, deprecated as of this build):
```
sudo dnf install -y --allowerasing jellyfin
sudo systemctl enable --now jellyfin
```
- `--allowerasing` is required — EPEL's `libswscale-free` conflicts with RPM Fusion's `ffmpeg-libs`
- Local LAN address: `http://192.168.1.53:8096`
- Libraries point at `/mnt/static_storage/media/*`
- **Networking settings required for remote apps to work** (Dashboard → Networking):
  - Remote access: **enabled**
  - LAN networks: add `100.64.0.0/10` (Tailscale's range)
  - Published Server URIs: `100.64.0.0/10=http://<tailscale-ip>:8096`

**Tailscale** — used for secure remote access instead of port-forwarding:
```
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --authkey=<key>
tailscale ip -4   # get the persistent tailnet IP
```
- Devices on tailnet: Rocky server, Google TV ("Google Spyware"), Pixel 10 Pro XL
- Signed in via a burnable Microsoft account aliased through Proton (can be fully discarded/rotated)
- On Rocky: ProtonVPN (Flatpak) runs alongside Tailscale via split-tunneling ProtonVPN around the `tailscaled` process
- firewalld: no manual rule needed for `tailscale0` — Tailscale manages its own routing outside firewalld zones

**Bluetooth (Xbox Wireless Controller):**
- bluez 5.85's interactive `bluetoothctl` shell has a segfault bug when multiple commands are pasted/piped in rapid succession — type one command at a time, or use standalone `bluetoothctl <command>` invocations instead
- Xbox controllers pair over BLE, not classic BR/EDR — must explicitly set scan transport:
  ```
  bluetoothctl
  menu scan
  transport le
  back
  scan on
  ```
- Stock kernel HID driver handles it fine once paired — no xpadneo/DKMS module needed (confirmed via `jstest`)

## System hardening applied
- Sleep/suspend/hibernate masked so the box stays up as a 24/7 server:
  ```
  sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target
  ```
- Screen blanking left alone (KDE power settings) — only suspend is disabled

## Known gotchas (avoid re-learning these)
- XFS filesystem labels are capped at **12 characters** (`mkfs.xfs -L`)
- `mkfs.xfs` on SSDs triggers a "Discarding blocks" TRIM pass — normal, can take a minute; use `-K` to skip if desired
- `jstest-gtk` isn't in Rocky/EPEL repos — use the `joystick` package's `jstest`, or `evtest`, instead
- `bluez-tools` isn't available/needed — base `bluez` package already includes `bluetoothctl`

## Open items / not yet done
- Flatpak GPU acceleration review: keep enabled for Steam, decide on/manage separately for Alpaca and other local LLM flatpaks (per-app via Flatseal)
- Pixel 10 Pro Fold (GrapheneOS) not yet added to Tailscale — pending, since it stays on ProtonVPN as daily driver
- DaVinci Resolve Studio itself not yet installed (license activation pending) — install to NVMe/root as normal, point project library + cache at `/mnt/resolve_projects`
