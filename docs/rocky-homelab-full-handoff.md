# Rocky Linux 10.2 Homelab — Complete Project Handoff

**Purpose:** Full context transfer document. Paste into a new LLM conversation to bring it up to speed on this entire project — hardware, completed work, solved problems, open items, and long-term goals.

**Covers:** DaVinci Resolve storage pool, 8TB static storage, Jellyfin server, Tailscale remote access, Xbox controller pairing, DaVinci Resolve install (with a novel fix), MakeMKV build from source, root filesystem expansion, Android tooling, Pixel 6 Pro postmarketOS flash (in progress), and a long-term custom distro concept.

---

## 1. The Operator

- **Name:** Dennis Godowsky
- **Location:** Creedmoor / Stem / Oxford, NC area
- **Experience level:** Advanced overall, newer to Linux specifically
  - Built first PC at age 6 in 1992 (Cyrix 686, kilobytes of RAM)
  - Owned an IT consultancy for 6 years
  - Former enterprise sales at Citrix
  - Has flashed and unbricked many Android devices going back to the Galaxy Nexus / CyanogenMod era
  - Familiar with GPL2, has distro-hopped extensively
- **Priorities:** Privacy and security are high priority, informed by Eastern Catholic theology (human rights as set by the catechism). Stipulation is always *legal* — privacy as a matter of conscience, not concealment.
- **Avoids:** Windows except when forced on work machines. Google services where avoidable. Google Pay / Play billing for subscriptions.
- **Interests being developed:** Learning LLMs, learning terminal BASH better, learning to code.
- **Self-described:** ENTP (per a family therapist's assessment; doesn't put much stock in MBTI generally). Many projects open at once; one interesting thing spawns three more.

---

## 2. Hardware Inventory

### Main workstation ("Rocky box")
- **OS:** Rocky Linux 10.2 (Red Quartz), KDE Plasma, Wayland session
- **Motherboard:** MSI MAG B550 Tomahawk
- **CPU:** AMD Ryzen 9 5900X
- **RAM:** 128GB Crucial Pro DDR4
- **GPU:** NVIDIA RTX 4070 Ti Super
- **Cooling:** Noctua NH-D15, all Noctua fans
- **Case:** SilverStone FLP-02
- **Capture card:** EZ Cap
- **Optical drive:** ASUS BW-16D1X-U (BD-RE), firmware A105, serial KLINBJF2603
- **Multi-card reader** installed (CF, SD, microSD, MS/MS-Pro, SM/xD) — shows as `sdc`, `sde`, `sdg`, `sdh` at 0B; these are empty slots, not missing drives
- **Software:** DaVinci Resolve Studio (lifetime license)

### Storage layout (current, post-expansion)
| Device | Model | Size | Role |
|---|---|---|---|
| `nvme0n1` | WDC SN530 | 953.9G | Part of `rl` VG (swap 32G, home) |
| `nvme1n1` | Crucial P3 | 465.8G | Part of `rl` VG (root, home) |
| `sdb` | Crucial BX500 | 931.5G | `resolve_vg` (after expansion) |
| `sdf` | TEAM T253 | 1.9T | Part of `rl` VG |
| `sdi` | Seagate ST8000DM004 | 7.3T | `static_storage` |
| `sr0` | ASUS BW-16D1X-U | — | Blu-ray drive |

- **Root (`/`)**: extended from 70GB → **250GB** (XFS, LVM)
- **`/home`**: ~4.1TB pool
- **`resolve_vg` → `/mnt/resolve_projects`**: 932GB (was 1.82TB striped across two disks; one disk reclaimed to rescue root)
- **`static_storage` → `/mnt/static_storage`**: 7.3TB

### Other devices
- **Pixel 10 Pro Fold** — GrapheneOS, daily driver
- **Pixel 10 Pro XL** — stock Pixel AOSP
- **Pixel Tablet**
- **Pixel 6 Pro** — EOL for security updates, being flashed to postmarketOS (sacrificial test device)
- **Google TV** device (named "Google Spyware" in Tailscale)
- **HTPC** running Bazzite

### Spare parts inventory (for future builds)
- Motherboards: Gigabyte B650E AORUS Elite X AX ICE (AM5), ASRock B450M-HDV (AM4), ASRock B550M-ITX/ac (AM4), ASRock B650I Phantom Gaming Lightning (AM5)
- GPU: Gigabyte RTX 4060 OC Low Profile 8G
- CPUs: spare Ryzen 9 5900XT (16C/32T, AM4), Ryzen 7 8700G (APU with integrated Radeon)
- RAM: ~50 sticks mixed DDR4/DDR5, including multiple 128GB DDR5 kits and one 48GB DDR5 kit
- AIO cooler, various PSUs

---

## 3. Completed Work — Storage

### 3.1 DaVinci Resolve project storage (`resolve_vg`)

Two Crucial 1TB SSDs weren't picked up by Rocky's installer despite being selected during setup. Set up manually as a striped LVM volume for Resolve project/cache work.

```bash
lsblk -f                                    # identify the blank drives
sudo wipefs -a /dev/sda
sudo wipefs -a /dev/sdf
sudo pvcreate /dev/sda /dev/sdf
sudo vgcreate resolve_vg /dev/sda /dev/sdf
sudo lvcreate -i2 -I256 -l 100%FREE -n resolve_lv resolve_vg
sudo mkfs.xfs -L resolve_prj /dev/resolve_vg/resolve_lv
sudo mkdir -p /mnt/resolve_projects
sudo blkid /dev/resolve_vg/resolve_lv       # get UUID
# add to /etc/fstab:
# UUID=cfb5cc73-3b5c-4806-a298-79aec3a2fcf7 /mnt/resolve_projects   xfs     defaults        0 2
sudo systemctl daemon-reload
sudo mount -a
sudo chown -R $USER:$USER /mnt/resolve_projects
```

**Gotcha learned:** XFS labels are capped at **12 characters**. `resolve_projects` (17 chars) was rejected; used `resolve_prj` instead. The mount path can be any length — only the FS label is capped.

**Design note:** `-i2 -I256` = stripe across 2 disks at 256KiB stripe width, chosen for large sequential video I/O.

### 3.2 8TB static storage + Jellyfin media library

```bash
sudo smartctl -i /dev/sdi | grep -i seagate  # confirm target
sudo wipefs -a /dev/sdi
sudo parted /dev/sdi mklabel gpt             # GPT required >2TB
sudo parted /dev/sdi mkpart primary xfs 0% 100%
sudo mkfs.xfs -L static_stg /dev/sdi1        # again, 12-char label cap
sudo mkdir -p /mnt/static_storage
sudo blkid /dev/sdi1
# fstab: UUID=dfa4ad51-0083-43e8-be7a-e8152816dcd1 /mnt/static_storage     xfs     defaults        0 2
sudo systemctl daemon-reload
sudo mount -a
sudo chown -R $USER:$USER /mnt/static_storage

# folder structure
sudo mkdir -p /mnt/static_storage/media/{movies,tv,music}
sudo mkdir -p /mnt/static_storage/files
sudo chown -R $USER:$USER /mnt/static_storage
sudo chmod -R 755 /mnt/static_storage
```

**Gotcha learned:** `df -h` showed 143G "used" on a freshly formatted empty drive while `du -sh` showed 0. This is normal XFS metadata/allocation-group overhead on a large volume (8 allocation groups each reserving internal log/metadata space). Not a problem, not lost space.

### 3.3 Root filesystem expansion (70GB → 250GB)

Root filled up mid-`dnf` transaction during a driver/kernel update. Rather than buy hardware, reclaimed a disk from the underused `resolve_vg` (1.82TB at 2% used).

Broad strokes: removed one PV from `resolve_vg`, added it to the `rl` VG, extended the root LV, grew the XFS filesystem live (`xfs_growfs`) — no reboot required until the new kernel itself was ready.

**Follow-up applied:** set `installonly_limit=3` in `/etc/dnf/dnf.conf` to cap kernel retention and prevent recurrence.

**Lesson recorded for future builds:** use **LVM thin provisioning** so root/home/project storage share one flexible pool rather than hard-committing space upfront. This whole incident was "space pre-committed to the wrong LV."

---

## 4. Completed Work — Jellyfin

### 4.1 Install (with a dependency fight)

The official jellyfin.org RPM repo is **deprecated and returns HTTP 410**. Current correct path for RHEL-family is RPM Fusion.

```bash
sudo rm /etc/yum.repos.d/jellyfin.repo       # remove the dead repo
sudo dnf install -y https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-$(rpm -E %rhel).noarch.rpm https://mirrors.rpmfusion.org/nonfree/el/rpmfusion-nonfree-release-$(rpm -E %rhel).noarch.rpm
sudo dnf install -y --allowerasing jellyfin
sudo systemctl enable --now jellyfin
```

**The `--allowerasing` was required** due to a conflict: EPEL's `libswscale-free` conflicts with RPM Fusion's `ffmpeg-libs`, which Jellyfin needs. This is a recurring theme on this box (see MakeMKV section).

### 4.2 Networking config for remote access

In Jellyfin Dashboard → Networking:
- **Enable "Allow remote connections to this server"** — this was off by default and was the actual blocker for remote access
- **LAN networks:** add `100.64.0.0/10` (Tailscale's CGNAT range) so tailnet clients are treated as local
- **Published Server URIs:** `100.64.0.0/10=http://100.118.132.109:8096`
- HTTPS not enabled; port 8096 HTTP, 8920 HTTPS (unused)

### 4.3 Current install method — IMPORTANT DISCREPANCY

Jellyfin was **later discovered to be running as a Flatpak**, not the native RPM install:

```bash
ps aux | grep -i jellyfin
# worksta+ 7980 /usr/bin/bwrap --args 70 -- jellyfin.sh      <- bwrap = Flatpak sandbox
flatpak list | grep -i jellyfin
# Jellyfin Server  org.jellyfin.JellyfinServer  10.11.11  stable  system
systemctl status jellyfin
# Unit jellyfin.service could not be found.
```

The native systemd service no longer exists. Likely swapped during one of the `--allowerasing` dependency operations, or replaced deliberately during troubleshooting.

**⚠️ OPEN ISSUE:** The Flatpak has **no systemd service installed** — it will NOT survive a reboot. A service template exists but is not installed:

```
/var/lib/flatpak/app/org.jellyfin.JellyfinServer/x86_64/stable/0f8e6d19f6fb0686393abc747a5ba025473388fde5c6d00691dfba638039f304/files/share/templates/jellyfin.service
```

**Proposed fix (not yet applied):**
```bash
mkdir -p ~/.config/systemd/user
cp /var/lib/flatpak/app/org.jellyfin.JellyfinServer/x86_64/stable/*/files/share/templates/jellyfin.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now jellyfin.service
loginctl enable-linger $USER     # critical: without this, user services die at logout
```

### 4.4 Addresses

- **Local LAN:** `http://192.168.1.54:8096` — ⚠️ **DHCP-assigned and has changed twice** (`.53` → `.54`). A DHCP reservation binding it to MAC `04:7c:16:be:c1:08` was recommended but **not yet configured**. This has caused repeated "can't reach Jellyfin" confusion.
- **Tailscale (stable):** `http://100.118.132.109:8096` — does not change across reboots
- Library: ~591 movies, 10 series / 857 episodes, 39 albums / 594 songs
- Daughter Layla watches from her room via Jellyfin on AndroidTV

---

## 5. Completed Work — Tailscale Remote Access

### 5.1 Why Tailscale over port forwarding

Deliberate security decision. Port-forwarding 8096 would expose Jellyfin's login page to internet-wide scanners looking for known Jellyfin CVEs. Tailscale creates a private WireGuard mesh — the `100.x.x.x` address is not internet-routable and only resolves for authenticated tailnet members. **No open ports on the router.**

### 5.2 Setup

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --authkey=<key>
tailscale ip -4        # → 100.118.132.109
```

**Account:** Tailscale requires an identity provider (Google/GitHub/Microsoft/Apple) — no plain email signup exists, and **a tailnet cannot be migrated between providers later**. Used a burner Microsoft account behind a Proton Pass alias (`llm.usher189@passmail.com`), which also doubles for Xbox/Forza Steam integration. Whole identity is disposable: kill the alias, everything downstream goes dark.

### 5.3 Tailnet devices

| Name | Tailscale IP | Device |
|---|---|---|
| `syn-2603-...118f` / `localhost-0` | 100.118.132.109 | Rocky workstation |
| `google-spyware` | 100.100.86.100 | Google TV |
| `pixel-10-pro-fold` | 100.74.218.35 | GrapheneOS daily driver |
| `pixel-10-pro-xl` | 100.109.30.125 | Stock Pixel |
| `pixel-tablet` | 100.108.220.124 | Pixel Tablet |

### 5.4 ⚠️ ProtonVPN ↔ Tailscale conflict (SOLVED, recurring)

**Symptom:** `tailscale status` shows the Rocky server itself as `offline` even though `systemctl status tailscaled` shows the service `active (running)`. Remote clients can't reach Jellyfin.

**Diagnosis path:**
```bash
tailscale status                 # localhost-0 shows "offline"
ping -c 4 1.1.1.1                # WORKS — raw internet is fine
cat /etc/resolv.conf             # nameserver 10.2.0.1 = Proton's DNS
nslookup controlplane.tailscale.com   # RESOLVES FINE
# but: "fetch control key: dial tcp 192.200.0.106:443: connect: connection timed out"
ip a | grep proton               # proton0 is up
```

**Root cause:** Proton's tunnel passes DNS queries fine but drops/blocks the actual TCP connection to Tailscale's control plane.

**Fixes, in order of preference:**
1. **Restart `tailscaled` AFTER Proton is already connected** — Tailscale installs a high-priority policy routing rule to escape competing tunnels, but only if it initializes after the competing VPN has grabbed the routing table:
   ```bash
   sudo systemctl restart tailscaled
   ```
2. **Full reboot** — naturally re-establishes routing in the correct order. Confirmed to work.
3. **Disconnect Proton** — immediate fix, confirmed working, but defeats the purpose.

**Why proper split-tunneling isn't available:** ProtonVPN's split tunneling exists on Linux but **only in their native Fedora/Ubuntu RPM/deb apps — NOT in the Flatpak**, which is what's installed here. And Proton has **no RHEL/Rocky native build at all**, so Flatpak was the only option. Health check also flags: `System DNS config not ideal. /etc/resolv.conf overwritten. See https://tailscale.com/s/dns-fight`

### 5.5 Android one-VPN-slot limitation

On Android/Google TV, **only one app can hold the system VPN slot at a time**. Enabling Tailscale kicks off ProtonVPN and vice versa. This is an OS-level constraint with no workaround (unlike Linux, where per-app routing control exists). Practical impact: when streaming Jellyfin remotely, Proton must be off on that device.

### 5.6 GrapheneOS auto-reboot gotcha

The Pixel Fold kept dropping off the tailnet. Cause: **GrapheneOS Auto-Reboot** — default 18 hours; if the phone isn't unlocked before the timer expires, it force-reboots into **BFU (Before First Unlock)** state where *nothing* runs — no VPN, no background apps, no alarms — until physically unlocked.

**Fixes:**
- Settings → Network & Internet → VPN → gear next to Tailscale → **Always-on VPN** (helps with ordinary doze-kill, not BFU)
- Settings → Security → **Auto Reboot** → extend to 20–24h so it doesn't fire during normal overnight idle
- Note: alarms failing post-auto-reboot is an **acknowledged GrapheneOS bug**, not just BFU behavior

### 5.7 Google TV pairing gotcha

Tailscale's TV app showed a QR code + pairing code but stayed stuck on the login screen even after the admin console showed the device as authenticated. **Fix that worked: delete the device from the Tailscale admin console, clear the app's data, and re-pair from scratch.**

---

## 6. Completed Work — Xbox Controller over Bluetooth

**Key insight:** Modern Xbox Wireless Controllers pair over **BLE (Bluetooth Low Energy)**, not classic BR/EDR. `bluetoothctl`'s default scan only does a classic HCI Inquiry, which will *never* see the controller. Confirmed via `btmon` — only Inquiry commands were being sent, no LE scan.

**Also:** `bluetoothctl` v5.85 **segfaults** when multiple commands are pasted in rapid succession (readline race in `rl_handler` / `bt_shell_exec`). Workaround: use standalone non-interactive commands, or type one at a time and wait for each response.

```bash
# standalone mode avoids the crashing interactive shell
bluetoothctl power on
bluetoothctl agent on
bluetoothctl scan on transport=le      # THE critical flag — LE, not classic
bluetoothctl devices
# → Device 78:86:2E:C8:2E:08 Xbox Wireless Controller

bluetoothctl
> pair 78:86:2E:C8:2E:08
> trust 78:86:2E:C8:2E:08
> connect 78:86:2E:C8:2E:08
```

**Result:** paired, trusted, connected, GATT services resolved (HID, Battery, Device Info). Shows up in KDE. Triggers register as proper analog axes via stock kernel HID — **`xpadneo` was NOT needed**, so no DKMS module to maintain across kernel updates.

**Testing:** `jstest-gtk` isn't packaged for Rocky 10 (not in base or EPEL). Use the `joystick` package instead:
```bash
sudo dnf install -y joystick
ls /dev/input/js*
jstest /dev/input/js0
```

**Separate, unrelated:** a Fallout 76 controller issue was fixed simply by **disabling Steam Input** — not a Proton problem.

---

## 7. Completed Work — DaVinci Resolve Studio Install

This one produced a **genuinely novel fix worth publishing**. Rocky is Blackmagic's *official reference distro* for Resolve, yet the installer fails on Rocky 10.2.

### 7.1 The `.run` file is an AppImage

```bash
unzip DaVinci_Resolve_Studio_21.1_Linux.zip     # ~11GB extracted .run
chmod +x DaVinci_Resolve_Studio_21.1_Linux.run
sudo ./DaVinci_Resolve_Studio_21.1_Linux.run    # run the AppImage directly — do NOT extract and run the inner binary
```

**Trap #1 — truncated download.** An interrupted `unzip` (Ctrl+C) produced a `.run` that `file` still identified as a valid ELF binary but failed with `Something went wrong trying to read the squashfs image`. **Always verify size — Studio 21.1 is ~11GB.**

**Trap #2 — don't manually extract.** Running `--appimage-extract` then executing the inner `installer` binary directly causes the installer to **only ever offer "Uninstall"**, never "Install." Reason: the extracted bundle contains `bin/`, `libs/`, `share/`, `plugins/` — the same shape as an installed `/opt/resolve` — so the installer concludes it's sitting inside an existing installation. Many hours were lost to this. There was **never** a real prior install: `/opt/resolve` didn't exist, `rpm -qa | grep -i resolve` was empty, `/tmp` was clean, and a full filesystem search found only unrelated kernel `davinci` SoC drivers, icon themes, and Blender camera presets.

**Trap #3 — FUSE.** If the AppImage won't mount: `sudo dnf install -y fuse fuse-libs`. Rocky 10 ships FUSE3; type-2 AppImages need FUSE2 compat. (In this case the FUSE error was actually caused by the truncated file, not a real FUSE problem.)

### 7.2 ⭐ The zlib fix — the actually novel part

The installer's dependency check fails with:
> Missing or outdated system packages detected. Please install the following missing packages: **zlib**

But zlib works fine:
```bash
rpm -q zlib                     # → package zlib is not installed
ldconfig -p | grep libz.so      # → libz.so.1 IS present
rpm -qa | grep -i zlib          # → zlib-ng-compat-2.2.3-3.el10_1.x86_64
```

**Root cause:** Rocky 10 / RHEL 10 ship **`zlib-ng-compat`** instead of classic `zlib`. It provides `libz.so.1` and declares `Provides: zlib` (so `dnf install zlib` says "nothing to do"), but it does not register under the literal package *name* `zlib`. Blackmagic's checker does a literal name lookup.

**Fix — build an empty dummy RPM literally named `zlib`:**

```bash
sudo dnf install -y rpm-build rpmdevtools
rpmdev-setuptree

cat > ~/rpmbuild/SPECS/zlib-dummy.spec << 'EOF'
Name: zlib
Version: 1.3.1
Release: 1
Summary: Dummy package satisfying DaVinci Resolve's zlib name check
License: None
BuildArch: x86_64

%description
Empty package registering the "zlib" name in the RPM database.
Actual zlib functionality is provided by zlib-ng-compat.

%files

%changelog
EOF

rpmbuild -bb ~/rpmbuild/SPECS/zlib-dummy.spec

# --nodeps is REQUIRED: zlib-ng-compat declares Conflicts: zlib at the
# metadata level. This package installs ZERO files, so there is no real
# file conflict — only a naming one.
sudo rpm -i --nodeps ~/rpmbuild/RPMS/x86_64/zlib-1.3.1-1.x86_64.rpm

rpm -q zlib                     # → zlib-1.3.1-1.x86_64
sudo ./DaVinci_Resolve_Studio_21.1_Linux.run    # now offers Install
```

### 7.3 Launch

Install completed via the above. **Launching** required additional repo work that was handled by a different assistant (Grok) and is not fully documented here — worth re-deriving if reproducing.

### 7.4 Distribution plan

A GitHub repo (`davinci-resolve-rocky-fix`) was drafted with README, an automated `fix-zlib-dummy.sh`, and MIT license. Correctly scoped to **RPM-family only** — Bazzite is RPM-based but *immutable* (needs `rpm-ostree install --force` + reboot, untested), and **CachyOS is Arch-based and does not hit this bug at all**.

---

## 8. Completed Work — MakeMKV (Blu-ray ripping)

Built from source deliberately rather than using Snap, since `makemkv-bin` is a **closed-source binary blob** — GPG verification matters.

### 8.1 Dependencies

```bash
sudo dnf groupinstall -y "Development Tools"
sudo dnf install -y --allowerasing \
    openssl-devel expat-devel ffmpeg-free-devel \
    mesa-libGL-devel qt5-qtbase-devel zlib-ng-devel \
    gnupg2 pkgconf-pkg-config
```
Note `zlib-ng-devel` (not `zlib-devel`) and `--allowerasing` again for the RPM Fusion / EPEL ffmpeg conflict.

### 8.2 Download + verify

```bash
MAKEMKV_VERSION=1.18.4
curl -fSLO "https://www.makemkv.com/download/makemkv-oss-${MAKEMKV_VERSION}.tar.gz"
curl -fSLO "https://www.makemkv.com/download/makemkv-bin-${MAKEMKV_VERSION}.tar.gz"
curl -fSLo sha256sums.txt.sig "https://www.makemkv.com/download/makemkv-sha-${MAKEMKV_VERSION}.txt"
```

**⚠️ Keyserver gotcha — this took several attempts:**
- `hkp://` (port 11371) — **blocked/timed out**
- `hkps://keyserver.ubuntu.com` — **timed out**
- `hkps://keys.openpgp.org` — connected, but returned `new key but contains no user ID - skipped` (that server only serves identity info for owner-verified keys)
- ✅ **What worked — plain HTTPS web interface, bypassing the keyserver protocol entirely:**

```bash
mkdir -p ~/makemkv-gpg && chmod 700 ~/makemkv-gpg
export GNUPGHOME=~/makemkv-gpg
curl -fSLo makemkv-key.asc "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x94E3083A18042697"
gpg --import makemkv-key.asc
# → "MakeMKV (signature) <support@makemkv.com>" imported

gpg --batch --decrypt --output sha256sums.txt sha256sums.txt.sig
# → Good signature from "MakeMKV (signature) <support@makemkv.com>"
#   Primary key fingerprint: 2ECF 2330 5F1F C0B3 2001  6733 94E3 083A 1804 2697
sha256sum -c <(grep -E "makemkv-(oss|bin)-1\.18\.4\.tar\.gz$" sha256sums.txt)
# → both OK
```
The "key is not certified with a trusted signature" warning is expected — it only means the key isn't marked trusted in the local trustdb. The cryptographic verification itself succeeded and the fingerprint matches MakeMKV's published one.

### 8.3 Build

```bash
tar xzf makemkv-oss-1.18.4.tar.gz && tar xzf makemkv-bin-1.18.4.tar.gz
cd makemkv-oss-1.18.4 && ./configure && make -j$(nproc) && sudo make install
cd ../makemkv-bin-1.18.4 && make -j$(nproc) && sudo make install
# EULA shows in a pager — press q to skip to the end, then type: yes
```

### 8.4 ⭐ The SDF hang fix

MakeMKV 1.18.4 **hangs on Linux during SDF probe on stock (non-LibreDrive) ASUS drives.** Fix — add to `~/.MakeMKV/settings.conf`:

```
sdf_Stop = "ASUS_BW-16D1X-U_A105_212012021114_KLINBJF2603"
```

(This is a documented MakeMKV config option, not a hack. The string is the drive's full identifier.)

### 8.5 Other notes

- **Unmount the disc first** — MakeMKV needs raw device access; Dolphin auto-mounting blocks it: `udisksctl unmount -b /dev/sr0`
- `/dev/sr0` is group `cdrom`; `sudo usermod -aG cdrom $USER` **requires logout/login to take effect** (this bit twice)
- MakeMKV's Linux build uses a rotating free beta key from their forum, expires ~monthly
- **First successful rip:** *Hail, Caesar!* — 1:46:05, **31.3GB** remux, DTS-HD MA 5.1, at `~/rips/Hail, Caesar!_t00.mkv`. Still on `rl-home`, not yet moved to the 8TB.

### 8.6 4K/UHD status

Drive is **stock A105 firmware**, LibreDrive status "possible, not yet enabled." **1080p works now; 4K does not.** The BW-16D1X-U ships with two different internal platforms under the same model name — RS8601 (flashable) vs Pioneer RS8F00 (SDFtool incompatible). Flashing to `WH16NS60 1.02-MK` or `HT 3.10-MK` could enable UHD but risks bricking. **Deliberately deferred until the 1080p backlog (~600 discs) is done.**

---

## 9. Media Pipeline (planned, not yet executed)

### Jellyfin naming conventions (scraper works off filenames, not embedded metadata)
```
/mnt/static_storage/media/movies/Movie Name (Year)/Movie Name (Year).mkv
/mnt/static_storage/media/tv/Show Name/Season 01/Show Name S01E01.mkv
```
Optional container-level title without re-encoding:
```bash
mkvpropedit "Movie Name (Year).mkv" --edit info --set "title=Movie Name (Year)"
```

### Shrinking — HandBrake
**Use the Flatpak**, not system packages: `flatpak install flathub fr.handbrake.ghb`. It ships its own encoder and sidesteps the RPM Fusion / `ffmpeg-free` conflict entirely. **Do not `--allowerasing` for HandBrake** unless deliberately swapping the whole ffmpeg stack.

**Settings for this hardware:** Video → Encoder **H.265 (NVEnc)** (uses the 4070 Ti Super), Constant Quality **CQ 19–20**, **8-bit** (source is SDR — 10-bit only matters for HDR). Expect ~30GB → ~4–8GB with no visible loss at normal viewing distance.

**Open decision:** keep lossless MakeMKV originals as archive and shrink only copies, or re-encode in place. 7.3TB available.

---

## 10. Android Tooling on Rocky

`android-tools` (adb/fastboot) is **not packaged in Rocky 10 base repos or EPEL for EL10**. Use Google's platform-tools directly:

```bash
cd ~/Downloads
wget https://dl.google.com/android/repository/platform-tools-latest-linux.zip
unzip platform-tools-latest-linux.zip
cd platform-tools
```

**Make it system-wide:**
```bash
sudo tee /etc/profile.d/android-platform-tools.sh << 'EOF'
export PATH="$PATH:/home/workstation/Downloads/platform-tools"
EOF
sudo chmod +x /etc/profile.d/android-platform-tools.sh
source /etc/profile.d/android-platform-tools.sh
```

**⚠️ udev rules — Rocky ships none for Android, and `plugdev` doesn't exist on RHEL-family** (it's a Debian convention). `adb` works without rules (daemon handles USB differently) but `fastboot` returns `no permissions`. Fix by granting ownership directly rather than creating the group:

```bash
sudo tee /etc/udev/rules.d/51-android.rules << 'EOF'
SUBSYSTEM=="usb", ATTR{idVendor}=="18d1", MODE="0666", OWNER="workstation"
SUBSYSTEM=="usb", ATTR{idVendor}=="04e8", MODE="0666", OWNER="workstation"
EOF
sudo udevadm control --reload-rules
sudo udevadm trigger
# then UNPLUG AND REPLUG the cable — rules apply on (re)connection
```
(`18d1` = Google, `04e8` = Samsung)

---

## 11. IN PROGRESS — Pixel 6 Pro → postmarketOS

**Device state:** Pixel 6 Pro, serial `19071FDEE00721`, EOL for security updates, chosen as a sacrificial test device. USB debugging on, OEM unlocking on, **bootloader UNLOCKED**, currently sitting in **fastboot mode** and confirmed visible:

```bash
adb devices        # → 19071FDEE00721  device
adb reboot bootloader
fastboot devices   # → 19071FDEE00721  fastboot
```

**Next step — install pmbootstrap.** Not packaged for Rocky (Fedora has it, RHEL doesn't). Official from-source method:

```bash
sudo dnf install -y git python3 python3-pip
git clone --depth=1 https://gitlab.postmarketos.org/postmarketOS/pmbootstrap.git
mkdir -p ~/.local/bin
ln -s "$PWD/pmbootstrap/pmbootstrap.py" ~/.local/bin/pmbootstrap
pmbootstrap --version
pmbootstrap init
```

**`pmbootstrap init` answers to decide:**
- Work dir: default (`~/.local/var/pmbootstrap`)
- Channel: **stable** recommended over edge given Pixel 6 Pro support maturity
- Vendor: `google`
- Device codename: ⚠️ **Pixel 6 Pro is `raven`** (Pixel 6 is `oriole`; `raviole` refers to the shared platform) — verify against postmarketOS's device page before committing
- UI: **Phosh** (Wayland phone UI, needs 3D accel) or **XFCE4** (X11, works without accel)

**Purpose of the device:** pocket Linux box for learning and pen testing.

---

## 12. Long-Term Vision — Custom Distro

The homelab work is intended to eventually spin into a **standalone Linux distribution**.

**Positioning:** telemetry-free, security-focused, stable, **and games well out of the box** — aimed at newcomers, where things just work. Explicitly targeting the gap between:
- **CachyOS** — bleeding-edge Arch, too unstable
- **Bazzite** — telemetry and limitations felt to exceed Rocky's own
- **Rocky today** — stable but too rough for newcomers

**Must stay downstream of RHEL.**

**Planned flagship features:**
1. **NVIDIA drivers working out of the box** (most achievable — bake RPM Fusion + proprietary driver + DKMS into kickstart/first-boot)
2. **DaVinci Resolve pre-installed and working** — strong differentiator; many struggle with Resolve on Fedora/Bazzite. The install script essentially already exists from §7.
3. **Xodus integration** (credited fork or upstream) so Forza / CoD / Game Pass titles work — **deliberately sequenced LAST**, after NVIDIA/Resolve foundations are solid, because Xodus is ~1 month old and volatile, which is in tension with the stability story.
4. **Android tooling** — decide between shipping a self-built `android-tools` RPM vs a helper script that fetches Google's platform-tools. Recommendation: ship the script now (five-minute win), build the RPM later.

**Installer:** Rocky's Anaconda **failed to partition all selected disks** during initial setup, forcing manual `pvcreate`/`vgcreate`/`lvcreate` afterward — this is exactly the newcomer-hostile experience the distro exists to fix. Realistic options, lightest to heaviest: (1) kickstart + curated config layer, (2) proper respin with reworked guided installer — **most likely the right target**, (3) from-scratch installer — probably unnecessary, since Anaconda's problems are UX/config, not architectural.

**Storage design:** use **LVM thin provisioning** so root/home/project share one flexible pool.

---

## 13. Xodus / Forza Sandbox (deferred)

**Status: researched, NOT working, no fix exists yet.**

Forza Motorsport = Steam AppID **2440510**, ProtonDB Bronze. The blocker isn't graphics translation — it's Microsoft's proprietary GDK/licensing/runtime layer. **Xodus** is an open-source reimplementation of the Xbox GDK / `xgameruntime.dll` for Wine/Proton, from the Heroic Games Launcher team, launched ~mid-August 2026.

Requirements: build `xodus-service` from Rust source (`cargo build --release --workspace`, needs 2024-edition toolchain + `protoc`), plus a **custom-patched Proton fork** (community builds referenced as "GE-Proton11-3-FM," credited to AllanVester and Hot_DogWater), plus running the service so `xodus.sock` exists.

Working launch options from ProtonDB reports:
```
PRESSURE_VESSEL_FILESYSTEMS_RW=/run/user/1000/xodus.sock WINEDLLOVERRIDES=xgameruntime=b PROTON_VKD3D_HEAP=1 VKD3D_CONFIG=skip_application_workarounds,descriptor_heap,avoid_image_buffer_aliasing PROTON_DISABLE_HIDRAW=1 MANGOHUD_CONFIG="fps_limit=75,no_display" mangohud %command%
```

**Decision: build a dedicated sandbox machine rather than risk the main Rocky box.** Reasoning is explicitly philosophical — a three-week-old from-source project under active Discord-coordinated development is the opposite of Rocky's stability guarantee.

**Planned sandbox spec (from the parts stash):** Ryzen 7 **8700G** (integrated Radeon) + **RTX 4060** — deliberately chosen so AMD and NVIDIA GPU quirks can be A/B tested on otherwise-identical hardware. Still needed: case, boot drive, PSU wattage check. The spare **5900XT** (16C/32T) is separately earmarked as either a Jellyfin/transcode offload node or a compile server.

---

## 14. Open Items / TODO

| # | Item | Priority |
|---|---|---|
| 1 | **Install the Jellyfin Flatpak systemd user service + `loginctl enable-linger`** — Jellyfin will not survive a reboot right now | **HIGH** |
| 2 | **Set a DHCP reservation** for MAC `04:7c:16:be:c1:08` — the LAN IP has drifted `.53`→`.54` and caused repeated confusion | **HIGH** |
| 3 | Move *Hail, Caesar!* remux from `~/rips/` to `/mnt/static_storage/media/movies/Hail, Caesar! (2016)/` with correct naming | Medium |
| 4 | Install HandBrake Flatpak, encode with NVENC H.265 CQ 19–20 8-bit | Medium |
| 5 | Decide: keep lossless originals as archive, or re-encode in place | Medium |
| 6 | Finish pmbootstrap install + `pmbootstrap init` for `raven` | In progress |
| 7 | Rip the remaining ~600-disc Blu-ray library | Ongoing |
| 8 | Review Flatpak GPU acceleration per-app via Flatseal — keep for Steam, evaluate for Alpaca/local LLMs | Low |
| 9 | Publish the `davinci-resolve-rocky-fix` GitHub repo | Low |
| 10 | Build the Xodus sandbox machine (8700G + RTX 4060) | Deferred |
| 11 | Consider LibreDrive firmware flash for 4K — **after** the 1080p backlog | Deferred |
| 12 | Decide `android-tools` packaging approach for the distro | Deferred |

---

## 15. Recurring Patterns Worth Knowing

These bit repeatedly across the whole project:

1. **RPM Fusion ↔ EPEL ffmpeg conflict.** `ffmpeg-libs` (RPM Fusion) vs `libswscale-free`/`libavcodec-free` (EPEL). `--allowerasing` resolves it, but only use it deliberately — prefer Flatpak for HandBrake.
2. **`zlib-ng-compat` ≠ `zlib` by name.** Breaks any installer doing a literal `rpm -q zlib`.
3. **XFS labels cap at 12 characters.** Hit twice.
4. **Group membership changes need a fresh login.** Hit with `cdrom` (MakeMKV) and nearly with `plugdev` (fastboot).
5. **Konsole mangles very long pastes.** Heredocs got corrupted twice. **Paste scripts in smaller chunks and `cat` to verify after each.**
6. **Ctrl+C during extraction produces silently-corrupt files** that still pass `file` checks. Cost hours on the Resolve `.run`.
7. **ProtonVPN drops specific outbound connections while DNS still resolves.** Suspect it first whenever something times out but `ping 1.1.1.1` works.
8. **Files shown in chat are not on disk.** Several attempts to run scripts failed because they were never actually downloaded to the machine.
9. **RHEL-family is a second-class target for a lot of Linux tooling.** No Proton native build, no `android-tools` on EL10, no `jstest-gtk`, no `plugdev`, dead Jellyfin RPM repo. This is precisely the gap the distro concept aims at.

---

## 16. Tone / Working Style Notes

- Prefers doing things **properly and securely** even when it's more work (chose from-source MakeMKV with GPG verification over Snap; chose Tailscale over port forwarding)
- Wants to **understand the why**, not just run commands
- Comfortable with terminal work but appreciates step-by-step with expected output
- Uses multiple LLMs in parallel (Claude, Grok, Gemini, Proton Lumo) and cross-references
- Values honest correction over agreement — several times the right move was saying "that's not what's happening, here's what is"
- Long single-thread conversations burn usage limits fast; separate projects are better as separate threads
