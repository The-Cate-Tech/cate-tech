# An All-Purpose Enterprise Linux Desktop — Design & Strategy Document

**Working concept:** a downstream-of-RHEL distribution for people who do everything on one powerful machine — game, edit video, run local LLMs, host services, and reach it all remotely — without those roles fighting each other, without telemetry, and without the newcomer having to learn LVM to get their second SSD mounted.

**Status:** planning. No code written. This document is the strategy, the hard constraints, and the phased path.

**Companion document:** `rocky-homelab-full-handoff.md` — the practical field notes this plan grew out of.

---

## 1. The Thesis

Every existing distro picks a lane:

| Distro | Lane | Why it doesn't fit |
|---|---|---|
| Bazzite | Gaming, immutable | Telemetry; immutability limits tinkering; Fedora's release churn |
| CachyOS | Performance gaming | Arch base — bleeding edge means breakage |
| Fedora Workstation | Desktop | 13-month lifecycle; constant major-version churn |
| Rocky / RHEL | Server | 10-year stability, but newcomer-hostile as a desktop |
| Pop!\_OS / Mint | Newcomer desktop | Ubuntu base; weak on server/homelab roles |

Nobody serves the person with a **single high-end box that has to be a workstation, a game rig, a media server, and a homelab node at the same time.** That person exists in large numbers and currently solves it by fighting their distro.

**Positioning statement:** Enterprise-grade stability and security posture, desktop-grade usability, and first-class support for the four roles a modern enthusiast machine actually plays — simultaneously.

**Three non-negotiables:**
1. **No telemetry.** Not opt-out. Not anonymized. None.
2. **Stable base.** RHEL lifecycle, not a 13-month treadmill.
3. **It works out of the box** for the things this audience actually does.

---

## 2. The Hard Constraints (Read This First)

These are structural. Every design decision downstream is shaped by them. Getting these wrong wastes years.

### 2.1 ⚠️ EL10 has NO multilib. This is the single biggest constraint.

Rocky Linux 10, RHEL 10, and CentOS Stream 10 **dropped i686/32-bit packages entirely.** There are no 32-bit libraries in the x86_64 repos, at all.

This matters enormously because:
- The **Steam client itself is 32-bit**
- **Wine/Proton traditionally need 32-bit libraries** for 32-bit Windows titles
- A large fraction of the Steam back catalogue is 32-bit

When Ubuntu tried this in 19.10, Valve publicly dropped official support for the distro and Canonical reversed course. Fedora has debated the same move for Fedora 44 and it remains contentious.

**But it is survivable, and the escape hatch is already proven on the reference machine:**

| Path | Viability |
|---|---|
| **Steam via Flatpak** | ✅ **Works today.** The Flatpak runtime ships `org.freedesktop.Platform.Compat.i386` — 32-bit compatibility lives *inside the sandbox*, independent of the host. This is why Steam already works on the reference Rocky 10 box. |
| Steam native RPM | ❌ Dead on EL10. No 32-bit deps available. |
| Wine native (WoW64 build) | ⚠️ Viable but immature. Wine's new WoW64 mode runs 32-bit Windows apps on 64-bit-only hosts, with known performance regressions for 32-bit OpenGL titles. |
| Rebuild an i686 multilib repo | ❌ Enormous. Essentially re-bootstrapping an architecture. Not a one-person job. |

**DECISION: Flatpak is the gaming runtime. Embrace it, don't fight it.**

This is not a compromise position — it's arguably the *correct* architecture. The sandbox insulates the game runtime from the stable-but-old host, which is exactly what you want when the host is on a 10-year lifecycle. It also means the gaming layer can move fast while the base stays frozen.

**What the distro adds on top** (this is where the real value is — all of these are current, genuine Flatpak Steam friction points):
- Steam Flatpak **pre-installed and pre-permissioned** — filesystem access to secondary drives and game libraries already granted, so games on a second SSD just work
- **NVIDIA runtime extension version-matching automated** — Flatpak needs `org.freedesktop.Platform.GL.nvidia-XXX-YY` to match the host driver exactly; when they drift, games break in confusing ways. A hook that keeps them in sync eliminates a whole class of "it worked yesterday" bug reports.
- **Controller udev rules shipped by default** (see §5.4)
- MangoHud, Gamescope, vkBasalt available and wired up

### 2.2 ⚠️ EL's Mesa: NOT as old as assumed — this section was partially wrong and is corrected below

**Correction, logged 2026-09-16 from live evidence on the reference machine.** This section originally claimed RHEL ships an old, conservative Mesa snapshot that materially hurts AMD/Intel gaming. That was checked against reality and is **wrong as a blanket statement.** As of Rocky 10.2, `mesa-dri-drivers` and `mesa-vulkan-drivers` are at **25.2.7**, a current-2025 Mesa release, and it comes straight from Rocky's own **`appstream`** base repo — not RPM Fusion, not a custom repo, not a years-old freeze. Confirmed via `dnf repoquery --qf '%{repoid}' mesa-dri-drivers` → `appstream`.

**What remains genuinely unresolved** is not the *current version* but the *cadence over EL10's full 10-year lifecycle.* One current snapshot at 10.2 does not prove AppStream will keep bumping Mesa's minor version at each ~6-month point release (10.3, 10.4, …) versus freezing it and only backporting security fixes. So the honest, defensible claim is:

> **Mesa is current as of EL 10.2 (25.2.7, from base AppStream). Cadence over the lifecycle is unconfirmed — re-check at 10.3 to establish the pattern before making any lifecycle claim in marketing.**

**Net effect on the rest of this section:** the "AMD/Intel are materially worse, NVIDIA-first is forced by Mesa staleness" reasoning is **weaker than originally written.** The reference machine hasn't yet tested a current-gen AMD GPU (the 8700G RDNA3 test in the hardware matrix is exactly what will settle this empirically). Until that test runs, treat AMD viability as **unconfirmed either way**, not confirmed-bad.

**NVIDIA-first still stands as the marketing posture — but on stronger, different grounds than "Mesa is old":** the market data is the real basis. NVIDIA holds ~90–94% of discrete GPU shipments (Jon Peddie Research, Q4 2025–Q1 2026) and ~72% of surveyed gaming configs (Steam Hardware Survey, mid-2026), and CUDA is the decisive advantage for the LLM/Resolve/editing workloads this distro targets — none of which depends on Mesa being old. NVIDIA's proprietary driver ships its own complete userspace stack independent of Mesa, so NVIDIA users are unaffected by the Mesa cadence question entirely. Lead the marketing with *market reality + CUDA*, not with a Mesa-staleness claim that live evidence just undercut.

**Options for the AMD/Intel path (revised):**
- **Test before deciding.** The 8700G RDNA3 result determines whether current AppStream Mesa is genuinely fine for modern AMD gaming or not. Don't write the AMD story until that data exists.
- **Mesa via Flatpak runtime for games** remains a free hedge regardless — the Flatpak gaming runtime carries its own current Mesa, so games get a known-current Mesa independent of whatever the host ships, and the desktop rides the stable host Mesa. This is belt-and-suspenders that costs nothing and de-risks the cadence question entirely for gaming specifically.

**DECISION (revised): Flatpak-runtime Mesa for games as the free hedge; NVIDIA-first as marketing posture grounded in market share + CUDA, not Mesa age; AMD/Intel viability marked UNCONFIRMED pending the 8700G test. Re-check base Mesa version at every EL point release and log it.**



### 2.3 ⚠️ Kernel 6.12 will age

RHEL 10 ships kernel 6.12 and will backport selectively for a decade. New GPUs, Wi-Fi chips, and handheld controllers released in year three will not be supported by the stock kernel.

**Options:** ELRepo `kernel-ml` (mainline) as an *opt-in* alternative, presented as "new hardware support, outside the stability guarantee." Never the default. A one-click toggle in the setup tool with a clear explanation of the tradeoff.

### 2.4 ⚠️ x86-64-v3 baseline

EL10 default x86 media requires **x86-64-v3** (roughly Haswell/2013 and newer, AVX2 required). Anything older cannot install. Document this prominently — it will otherwise generate a steady trickle of confused bug reports from people with older hardware.

### 2.5 ⚠️ Legal: what cannot ship on the ISO

The "always legal" stipulation is a design constraint, and a few popular asks fail it:

| Software | Can it be pre-installed? | Correct approach |
|---|---|---|
| **DaVinci Resolve** | ❌ No. Proprietary, EULA prohibits redistribution. | Ship a **first-run installer helper** that downloads from Blackmagic and applies the known EL fixes. This is nearly as good a user experience and is clean. |
| **MakeMKV** | ❌ No. `makemkv-bin` is a closed-source blob. | Same pattern — a verifying installer script. |
| **NVIDIA driver** | ⚠️ Conditional. RPM Fusion nonfree redistributes under NVIDIA's license terms. | Depend on RPM Fusion rather than mirroring it yourself, at least initially. |
| **Media codecs** | ⚠️ Patent-encumbered. | Same — RPM Fusion. This is exactly why it exists. |
| **Xodus** | ⚠️ Reverse-engineered Microsoft runtime. | Novel legal territory. Ship as an opt-in component with clear provenance and upstream credit. **Do not** bundle anything requiring circumvention of DRM. |

**"Ships with DaVinci Resolve" must be worded as "one-click DaVinci Resolve setup."** The difference is legally significant and the user experience is nearly identical.

### 2.6 ⚠️ Trademark

You cannot call it Rocky, or use Rocky/Red Hat branding. A derivative needs its own name, logo, and a clear "built on Rocky Linux" attribution consistent with their trademark policy. Worth reading RESF's policy before picking a name.

---

## 3. Architecture: What This Actually Is

### 3.1 Not a rebuild. A respin.

| Approach | Verdict |
|---|---|
| Rebuild RHEL from source (what Rocky does, via Peridot) | ❌ **No.** Enormous infrastructure. Rocky already does this well. Zero differentiation. |
| **Respin on top of Rocky** — Rocky base + extra repos + curated packages + custom kickstart + custom defaults | ✅ **Yes.** This is the answer. |
| Immutable / bootc image-based (the Bazzite model) | ❌ Conflicts with the stated goal. Immutability is precisely what was disliked about Bazzite, and this audience tinkers. |

**You inherit from Rocky:** the entire security update pipeline, 10-year lifecycle, SELinux policy, a QA'd base. That is millions of dollars of work you get for free and must not duplicate.

**You add:** repos, packages, defaults, installer, a setup tool, identity, and documentation.

### 3.2 Build toolchain

Red Hat already ships everything needed:

- **`lorax`** — builds the Anaconda installer boot image and installation tree
- **`mkksiso`** — embeds a kickstart file into an existing ISO (this alone gets you a working custom installer)
- **`osbuild-composer` / `image-builder`** — TOML blueprints → images. Supports `[customizations.installer.kickstart]` and `partitioning_mode = "lvm"` directly, which addresses the exact partitioning complaint that started this whole idea.

Minimum viable path to a real ISO:

```bash
# 1. Write ks.cfg (packages, partitioning, repos, post-install)
# 2. Embed it
mkksiso --ks ks.cfg Rocky-10.2-x86_64-dvd.iso custom-distro.iso
# 3. Test in a VM
```

That is a working custom distro ISO in an afternoon. Everything after that is refinement.

### 3.3 Desktop: KDE Plasma

Not a close call:
- Rocky 10 GNOME is **Wayland-only** (X11 session dropped upstream in RHEL 10). KDE still ships a real X11 session — the escape hatch that makes DaVinci Resolve usable at full performance (Resolve has no native Wayland support and runs degraded under XWayland).
- Configurable enough for genuinely different default layouts
- Familiar to Windows switchers
- Already the reference platform

Ship a **Wayland session by default, X11 session available at login**, and have the Resolve helper explain when to use which.

---

## 4. Storage: Fix the Thing That Started This

The originating complaint: Rocky's installer didn't partition all selected disks, requiring manual `pvcreate`/`vgcreate`/`lvcreate` afterward. Then, separately, root filled at 70GB while 1.8TB sat unused in another volume group. Later still, reclaiming that idle space for a real workflow required a live `pvresize`/`parted`/`vgextend` sequence run by hand, in a terminal, on a running system — because nothing in the original setup had asked what that disk was *for*.

All three incidents are the same root problem, stated precisely: **space gets committed to the wrong place at install time, with no easy, non-technical path to move it later.** The fix is not "one big pool" or "one disk per drive" — it's building the system so the *user's stated intent* decides which of those two shapes each disk gets, and then keeping that decision visible and changeable without ever requiring a terminal.

### 4.1 The core design principle: ask intent, per disk, in plain language — then get out of the way

This section was previously stated as "one thin pool by default." That was too weak, and reference-machine experience overturned it directly: a striped, isolated `resolve_vg` proved to be the *correct* architecture for sustained ProRes editing, precisely because it was separate from root and couldn't be starved by, or starve, anything else. Isolation isn't a fallback for when the "real" design (one merged pool) doesn't apply — it's the right answer for any workload that is heavy, sustained, and known in advance. A single shared pool is the right answer only for the workloads that *aren't* known in advance — general system use, home directories, everyday files.

So the installer's job is to ask, per disk, which situation it's in — not to silently pick one shape for everything:

- **"This disk is for the system"** → joins the shared thin pool (root, home, the general-purpose case)
- **"This disk is for [named heavy workflow]"** → video projects, game library, VM images, a database — gets its **own dedicated volume group**, isolated from the shared pool, sized and striped appropriately for that workload
- **"This disk is for media/storage"** → simple, standalone filesystem, not LVM at all unless the user asks for it (see 4.4 — plenty of users want "my drive," not "part of a pool," full stop)
- **"Leave this disk alone"** → untouched, no assumptions

This is the resolution of what looked like a contradiction: dedicated pools and a shared pool aren't competing designs, they're both available, and the installer's entire job is picking correctly between them **based on what the user says they're doing**, not based on what's mathematically tidiest for LVM.

### 4.2 Keep people out of the terminal, and out of the partition manager, entirely

This is a hard requirement, not an aspiration, and it applies to both directions — install-time and every time after.

The audience for this distro is explicitly people coming from Windows and macOS, where "which drive is which" is a concept everyone already understands natively — My Computer, Finder, a letter or a name, done. That mental model is not a limitation to route around; **it is the correct default UI**, and the technical machinery underneath (LVM, thin pools, striping) should be implementation detail the user never has to see unless they go looking for it on purpose.

Two concrete consequences:

- **KDE Partition Manager is not the answer, even though it's already installed and already easier than the terminal.** It is still a tool built for people who already understand partition tables, physical volumes, and volume groups. Someone who has successfully used a Windows PC for twenty years without knowing what a partition table is should never need to open it. If reclaiming space, adding a drive, or resizing a project pool requires opening Partition Manager, the distro has failed this requirement — that's a power-user escape hatch, not the primary path.
- **The primary path is a purpose-built storage tool** (already listed in 4.6 below, and worth restating with teeth): it shows the user their actual physical drives, by name and by role, in plain language — "Games (1TB SSD)," "Video Projects (2TB pool)," "Photos (8TB HDD)" — not `/dev/sdg`, not `rl`, not a thin pool percentage bar. Adding a drive, dedicating it to a workflow, or reclaiming idle space from one role and handing it to another are single guided actions in this tool. The LVM commands it runs underneath — `vgextend`, `lvextend`, `xfs_growfs`, or a `pvresize`/`parted` sequence for splitting an already-allocated disk — are exactly the sequence proven safe-in-practice on the reference machine, wrapped in dry-run validation before anything commits, with the terminal-equivalent output available in an "Advanced" pane for the minority who want it, never required for the majority who don't.

The design test for this whole section is simple and literal: **a person who has never opened a terminal, and would visibly recoil at KDE Partition Manager, must be able to plug in a new drive, tell the system "this one's for my games," and have it just work — without ever seeing a device path, a volume group name, or a command.**

### 4.3 Mechanics that support both shapes

1. **LVM thin provisioning for the shared pool specifically.** Root, home, and anything the user didn't dedicate elsewhere draw from one thin pool so root cannot starve while space sits idle in that pool — the original 70GB incident, prevented structurally rather than by picking a bigger fixed number.

2. **Dedicated pools are thick-provisioned and sized to the disk(s) the user assigned them**, since the whole point of dedicating a disk to one heavy workflow is predictable, guaranteed capacity — thin provisioning's "borrow from a shared pool" model is the wrong tool once a workload has already been given its own isolated resource.

3. **Every selected disk actually gets used**, per the guided flow in 4.1 — this is the direct fix for the installer silently skipping disks that were selected but never initialized.

4. **Auto-generated fstab with UUIDs, mounted, owned by the user, ready to use.** No post-install chown ritual, regardless of which shape a given disk ended up taking.

5. **`installonly_limit=3` by default** in `/etc/dnf/dnf.conf` — caps kernel retention. A one-line fix for a problem that filled a 70GB root on the reference machine.

6. **Thin pool monitoring on by default, for the shared pool.** Thin provisioning's failure mode (pool exhaustion) is worse than a plain full filesystem, so `thin_pool_autoextend_threshold` must be configured and a desktop notification wired up before this ever ships. Dedicated pools don't need this — they're thick-provisioned by design — but the shared pool absolutely does.

### 4.4 "Just give me my drives" is a fully supported, first-class choice

Some users don't want pooling at all, of any kind — they want to see five drives and know exactly which one is which, the way Windows has always shown them. This must not be treated as the unsupported or degraded path. If a user dedicates every disk to "leave this alone" or a standalone role, the result should be ordinary, individual, non-LVM filesystems with obvious names — exactly like the reference machine's own 8TB static-storage drive, which has worked flawlessly as a plain, standalone, non-pooled disk the entire time. Pooling is a tool offered for the cases where it genuinely helps (the shared system pool, a dedicated heavy-workflow pool); it is never the default for its own sake, and never forced.

### 4.5 Reclaiming space later must be a supported action, not an emergency procedure

The reference machine's real-world reclaim — pulling unused space back out of the shared pool to grow a dedicated project pool — required, in order: `vgs`/`lvs`/`pvs` to find where the space actually was, `vgreduce` (which failed, because the disk wasn't actually empty), `pvdisplay -m` to find out why, a `pvresize --test` dry run to confirm a safe boundary, the real `pvresize`, a fresh `parted` partition table on a disk that had never had one, and finally `vgextend`. Every step of that was necessary, correct, and successfully validated with dry-runs before committing — but it took real LVM knowledge to execute safely, and a mistake at any step could have damaged a live root filesystem.

**That entire sequence is exactly what the storage tool in 4.2 must reduce to one guided action.** Not because the underlying operation becomes simpler — it doesn't — but because the tool's job is to run the same validated sequence on the user's behalf, with the same dry-run-first discipline, and present the user with one plain-language question ("Move 750GB from your system drive to your Video Projects pool?") instead of eight terminal commands and three tools.

### 4.6 A post-install storage tool

Restated with the above folded in: "Add this new disk to my project pool," "Give this drive its own space," and "Reclaim unused space from X and give it to Y" are all single GUI actions, never a terminal sequence — this is the concrete deliverable that satisfies every requirement above.

---

## 5. The Pillars

### 5.1 GPU: Allocation and Contention

This is the most under-served area in Linux distros and the one where this concept can differentiate hardest — because **this audience's GPU is doing four jobs**, and today they silently fight.

On the reference machine, the RTX 4070 Ti Super is simultaneously wanted by: game rendering, DaVinci Resolve (CUDA/OpenCL), local LLM inference (CUDA + large VRAM), and Jellyfin transcoding (NVENC).

**Out of the box:**
- NVIDIA proprietary driver installed and working, **with Secure Boot module signing handled** (MOK enrollment guided during first boot, not left as an exercise)
- `akmod`-based so it survives kernel updates without manual DKMS intervention
- CUDA toolkit available as a one-click add-on (needed for LLMs and Resolve)
- **NVENC wired up for Jellyfin/transcoding by default** — this is free performance most self-hosters never enable
- `nvidia-persistenced` enabled — avoids driver re-initialization latency
- Flatpak GL runtime version-matching automated (see §2.1)

**The genuinely novel piece — a GPU role manager:**

A small tool (CLI + tray applet) that makes GPU contention visible and manageable:
- Live view: what's holding VRAM right now, and how much
- **Warn before starting a game while an LLM holds 10GB of VRAM** — currently this just fails confusingly or thrashes
- Profiles: "Gaming" (unload LLM, cap background transcode), "Editing" (reserve VRAM for Resolve), "Server" (headless, NVENC available, LLM resident)
- Power limit and clock profiles per mode (`nvidia-smi -pl`)

Nobody ships this. On a 16GB card doing four jobs it is the difference between "works" and "mysteriously broken."

**Multi-GPU / passthrough (advanced, later):**
- PRIME offload configured for hybrid setups (`__NV_PRIME_RENDER_OFFLOAD`, `DRI_PRIME`)
- VFIO passthrough helper for users with two GPUs who want a Windows VM for anticheat titles — this is a legitimate, legal answer to "games that will never work on Linux"

### 5.2 Gaming

Given §2.1 and §2.2, the stack is: **Flatpak Steam + Proton + Flatpak runtime Mesa/NVIDIA + host NVIDIA driver.**

**Ship configured:**
- Steam (Flatpak) with permissions pre-granted for secondary drives
- Lutris, Heroic (GOG/Epic/Amazon) — Flatpak
- ProtonUp-Qt for GE-Proton management
- MangoHud, Gamescope, vkBasalt
- Controller support: Xbox (BLE and USB), PlayStation, Steam Controller, generic HID — **udev rules shipped**
- **Steam Input guidance surfaced** — the reference machine hit a Fallout 76 controller bug caused entirely by Steam Input, not Proton. A "controller not working in one game?" troubleshooting entry saves hours.
- Gamemode
- Sensible sysctls for gaming (`vm.max_map_count` in particular — Proton titles need it raised)

**Xbox controller specifics worth baking in** (learned the hard way on the reference box): modern Xbox Wireless Controllers pair over **BLE**, and `bluetoothctl`'s default scan only does classic BR/EDR — it will never find them. Ship either a patched default or a pairing helper that uses `transport=le`. Also: stock kernel HID handles these fully — analog triggers and all — so `xpadneo` is not needed and shouldn't be shipped.

**Anticheat: be honest.** Kernel-level anticheat (Vanguard, some EAC/BattlEye configurations) will not work. Say so plainly on the website. The VFIO passthrough path is the honest answer for people who need those titles.

### 5.3 Creative / Media Production

**DaVinci Resolve — the flagship.** Rocky is Blackmagic's *official reference distro* for Resolve, and yet the installer fails on Rocky 10. Fixing that properly is a legitimately strong differentiator, and the fixes are already known:

- The `.run` is an **AppImage** — must be run directly, never manually extracted and the inner `installer` binary executed (that causes the installer to offer only "Uninstall")
- FUSE2 compat required (`fuse`, `fuse-libs`) — EL10 ships FUSE3
- **The zlib fix**: EL10 ships `zlib-ng-compat`, which provides `libz.so.1` and declares `Provides: zlib`, but does not register under the literal package *name* `zlib`. Blackmagic's checker does a literal name lookup and fails. Solution: an empty dummy RPM named `zlib`, force-installed with `--nodeps`.

**The distro should simply ship that dummy `zlib` package in its own repo.** One package, and a whole class of failure disappears for every user, forever. This is the single highest-leverage item in this entire document.

Add: a first-run Resolve helper that downloads, installs, applies fixes, and offers to set project/cache paths to fast storage.

**Cameras — the Lumix problem (and USB cameras generally):**

Research findings, which are less rosy than hoped:
- `libgphoto2` is the foundation; `gphoto2`, Entangle, digiKam, Darktable, Shotwell all sit on it
- **Panasonic officially supports only Windows and macOS for tethering.** Their own Linux statement is essentially "it mounts as Mass Storage."
- **Many Lumix bodies don't support USB PTP tethering at all.** Reports indicate GH4, GH5, GX80 and newer full-frame do; many G/GX bodies don't. Anything else must go over Wi-Fi HTTP or BLE.
- Panasonic has published a **tethering SDK** for recent full-frame and m4/3 bodies, gated behind a valid camera serial number
- **The #1 practical failure** is not driver support — it's `gvfs-gphoto2-volume-monitor` auto-claiming the USB device, producing `Could not claim interface 0 (Device or resource busy)`

**What the distro can genuinely deliver:**
1. `libgphoto2` + `gphoto2` + Entangle + Darktable **pre-installed**
2. **udev rules that stop gvfs from auto-claiming camera devices** when tethering tools are running — this single fix resolves the most common failure
3. A **"Camera Mode" toggle** — one click to release the device from gvfs and hand it to the tethering app
4. **`v4l2loopback` shipped and configured**, with a helper to pipe `gphoto2 --stdout-size` through ffmpeg into a virtual webcam — this is how you get "LUMIX Webcam Software" behavior on Linux, and Panasonic ships no Linux version
5. **Capture card path documented as the reliable alternative.** The reference machine has an EZ Cap; for clean HDMI out to a UVC capture device, this bypasses all PTP limitations and is the honest recommendation for anyone whose body doesn't support USB tethering. A capture card is a better answer than fighting a camera that was never going to cooperate.
6. A **camera compatibility page** that tells users the truth about their specific model before they buy or waste a weekend

**Also ship:** Kdenlive, OBS Studio (with NVENC preconfigured and v4l2loopback available), Blender, GIMP, Krita, Inkscape, Audacity/Ardour, HandBrake (**Flatpak specifically** — it bundles its own encoder and sidesteps the RPM Fusion / `ffmpeg-free` conflict that bites on EL), MakeMKV helper script.

**Ship a codec/ffmpeg policy that actually works.** The RPM Fusion `ffmpeg-libs` vs EPEL `libavcodec-free`/`libswscale-free` conflict bit the reference machine repeatedly — during the Jellyfin install, during the MakeMKV build. **Pick one stack, configure repo priorities so it can't conflict, and document it.** This is unglamorous and enormously valuable.

### 5.4 Server / Homelab

RHEL's actual strength, largely wasted on desktop users.

**Ship configured:**
- **Cockpit** enabled by default, reachable on the local network — a genuine web GUI for storage, services, logs, containers, updates. Newcomers love it. It's already in RHEL and almost nobody turns it on.
- **Podman** (rootless by default — a real security advantage over Docker)
- **Quadlet** — systemd-native container units, the modern RHEL way. Vastly better than docker-compose for services that must survive reboots.

**The differentiating feature — a curated Quadlet library:**

A one-click catalog of homelab services as pre-written, pre-hardened Quadlet units:
- Jellyfin (**with NVENC hardware transcoding already configured**)
- Nextcloud, Immich, Paperless-ngx
- Home Assistant
- Vaultwarden
- Pi-hole / AdGuard Home
- Navidrome, Audiobookshelf
- Gitea/Forgejo

Each: correct storage paths, correct SELinux labels (`:Z` mount flags — the #1 thing that breaks containers on EL and confuses newcomers), sane defaults, auto-start on boot, resource limits so a service can't starve the desktop.

**This is "homelab in a box" and it is a genuinely compelling reason to pick this distro.**

**Also fix the thing that bit the reference machine twice:** services installed as Flatpaks (Jellyfin, in that case) **do not get a systemd unit and do not survive reboot.** Any service the distro offers should either be a Quadlet or come with its systemd user unit and `loginctl enable-linger` already handled.

### 5.5 Remote Access

The reference machine already runs Tailscale for exactly this. Generalize it.

**Ship:**
- **Tailscale** pre-installed, first-run setup offered. Mesh VPN, no port forwarding, no exposure to internet-wide scanners. The correct default posture for reaching a home machine.
- **Sunshine** (host) + Moonlight guidance (clients) — low-latency game/desktop streaming, NVENC-accelerated, works on Wayland. **Sunshine + Tailscale is a spectacular combination** and almost nobody has it set up because each piece alone is fiddly.
- **KRDP** (KDE's RDP server) for ordinary remote desktop on Wayland
- RustDesk as a self-hosted TeamViewer alternative
- SSH hardened by default: key-only, no root login, fail2ban configured

**⚠️ Document the VPN conflict.** Running a commercial VPN (ProtonVPN etc.) alongside Tailscale causes real, hard-to-diagnose breakage — on the reference machine, Proton passed DNS queries fine while silently dropping the TCP connection to Tailscale's control plane, leaving the node "offline" with no obvious cause. Ship:
- A **detection hook** that notices two VPNs competing and says so plainly
- Correct `systemd` ordering so `tailscaled` initializes *after* a competing tunnel has claimed the routing table
- A documented troubleshooting entry

This is exactly the kind of multi-hour mystery that makes people give up on Linux.

**Also document the Android one-VPN-slot limitation** — on Android and Android TV only one app can hold the system VPN slot, so Tailscale and a commercial VPN cannot both be active on a client device. Not fixable, but knowing it prevents an afternoon of confusion.

### 5.6 Privacy & Security Posture

Must be substance, not marketing.

**Defaults:**
- **Zero telemetry.** No opt-out because there is nothing to opt out of. Publish a statement, and make the build reproducible enough that someone can verify it.
- **SELinux enforcing**, with genuinely good tooling when it blocks something — a desktop notification with a plain-language explanation and a suggested fix, not a silent failure. SELinux's bad reputation is almost entirely a UX problem.
- `firewalld` on, sensible zones, obvious per-service toggles
- Automatic security updates on by default, kernel updates deferred to user-chosen reboot
- Full-disk encryption offered prominently at install, with clear explanation
- **Flatpak permissions made visible.** Ship Flatseal, and surface an obvious "what can this app actually access?" view. Flatpak's sandboxing is a real security benefit that's invisible to most users.
- Hardened browser defaults; no vendor-injected search deals or bundled affiliate anything

**Explicitly reject:** any "anonymous usage statistics," any bundled partner software, any default that serves the project rather than the user. If the distro ever needs money, it asks directly.

**Optional hardening profile** for those who want it: FIPS mode, STIG-adjacent settings, auditd rules. RHEL base makes this genuinely credible in a way an Arch respin never can be.

---

## 6. The Installer

The originating complaint. Deserves real attention.

**Don't fork Anaconda.** Its problems are UX and configuration, not architecture, and forking it is a multi-year sink.

**Do:**

1. **A well-crafted kickstart** doing the right thing by default — thin LVM for the shared system pool, dedicated pools for any disk the user names a heavy workflow, all selected disks used, sensible package set.

2. **A guided disk flow in plain language** (§4.2). The single biggest newcomer win available.

3. **A hardware-aware post-install stage.** Detect NVIDIA → install driver, handle Secure Boot signing, match Flatpak GL runtime. Detect AMD → different path. Detect a capture card → install v4l2 tooling. The user shouldn't have to know they needed any of this.

4. **A first-run setup app** — the real unlock. After install, a friendly wizard:
   - "What do you use this machine for?" → Gaming / Video & photo / Development / Home server / AI & LLMs (multi-select)
   - Each selection installs and *configures* the relevant stack
   - Optional components that can't ship on the ISO (Resolve, MakeMKV, CUDA) get offered here as one-click downloads
   - Homelab services offered as Quadlets
   - Tailscale setup offered
   - This is where "it just works" actually happens, and it's far easier to build and iterate on than installer internals

5. **Ship the ISO with a live session** so people can try before installing.

---

## 7. Packaging & Repositories

**Layered:**

| Layer | Source | Notes |
|---|---|---|
| Base | Rocky 10 | BaseOS + AppStream, untouched |
| Extras | EPEL | Standard |
| Multimedia/nonfree | RPM Fusion | NVIDIA, codecs — **do not mirror initially** |
| Distro repo | Yours | Config packages, branding, tools, fixes |
| Applications | Flatpak/Flathub | Desktop apps, games, anything that wants to move fast |

**Your own repo should stay small.** Every package you add is a package you maintain for a decade. Candidates:
- `<distro>-release` (repo configs, GPG keys, branding)
- `<distro>-defaults` (the configuration that makes it *this* distro)
- **`zlib-dummy`** — the DaVinci fix, shipped for everyone
- `<distro>-setup` (first-run wizard)
- `<distro>-gpu-manager` (§5.1)
- `<distro>-quadlets` (the service library)
- `android-tools` — **not packaged in EL10 at all**, and this audience flashes phones. Either build it or ship a fetch-and-install helper. (The helper is the five-minute win; the RPM is the polish.)
- Possibly newer Mesa, if the Flatpak-runtime approach proves insufficient

**Critical: set repo priorities so RPM Fusion and EPEL cannot conflict over ffmpeg.** This single configuration choice prevents the most recurring problem on the reference machine.

**Use COPR** for early builds rather than standing up your own build infrastructure. Fedora's COPR builds for EL targets. Graduate to your own infra only when volume justifies it.

---

## 8. Roadmap

### Phase 0 — Personal reproducible build *(weeks; start here)*
Turn the reference machine into a **script**. A kickstart plus an Ansible playbook or shell script that reproduces it from bare metal. No ISO, no branding, no users but you.

**Why this first:** it forces every implicit decision to become explicit, it's immediately useful, and if the project stops here you've still gained a disaster-recovery path for your own machine.

**Deliverable:** `ks.cfg` + `post-install.sh` in a git repo, tested in a VM.

### Phase 1 — First ISO *(months)*
`mkksiso` against the Rocky ISO. Your kickstart, your package set, your defaults. Name and minimal branding. Test on real hardware and in VMs.

**Deliverable:** an ISO that installs a working system with NVIDIA, Steam, and the shared-pool-plus-dedicated-pools storage model from §4, unattended.

### Phase 2 — The setup app *(months)*
The first-run wizard (§6.4). This is where most of the actual user-facing value lives, and it's ordinary application development rather than distro engineering.

**Deliverable:** role-based post-install configuration, plus the Resolve helper.

### Phase 3 — Own repo and signature tools *(months)*
COPR-based repo. The `zlib-dummy` package. GPU manager. Quadlet library. Camera tooling.

**Deliverable:** things that exist nowhere else.

### Phase 4 — Project *(ongoing)*
Website, documentation, forum/Matrix, issue tracker, release cadence, security advisory process, a second maintainer.

### Phase 5 — Xodus *(deferred, correctly)*
Only after upstream matures and it's proven on dedicated sandbox hardware. Opt-in component, never a default, with full upstream credit.

---

## 9. Honest Risks

**Single-maintainer burnout is the #1 killer of distros.** More die from one person running out of energy than from any technical problem. Mitigations: keep your own package count minimal, inherit aggressively from Rocky, automate everything, and find a second maintainer before you need one.

**Security response obligation.** Shipping an OS means being responsible when something in *your* layer has a CVE. Inheriting Rocky's base covers most of it, but your packages are yours. Have a plan before the first user installs.

**The "why not just use Bazzite/Nobara" question** will be asked constantly. The answer needs to be crisp: *10-year stable base, zero telemetry, mutable and tinker-friendly, homelab and workstation as first-class citizens rather than afterthoughts.*

**AMD users will be disappointed** unless §2.2 is handled well and communicated honestly. Don't oversell.

**Scope creep.** This document lists a lot. Phase 0 and 1 are what matter. Everything else is a maybe.

**A realistic ceiling:** most respins peak at hundreds to low thousands of users. That is still a real contribution and plenty of people to help — but "much traction, very quickly" is unlikely and shouldn't be the measure of success.

---

## 10. Immediate Next Steps

1. **Write `ks.cfg` for the current Rocky box.** Thin LVM, all disks handled, `installonly_limit=3`, RPM Fusion + EPEL with priorities set, KDE, NVIDIA, Flatpak + Flathub, Steam, Cockpit, Podman.
2. **Write `post-install.sh`.** Everything the kickstart can't do: Flatpak installs, Flatpak permission grants, udev rules (Android, cameras, controllers), the `zlib-dummy` build, Tailscale, service enablement.
3. **Test both in a VM.** Iterate until a from-scratch install needs zero manual steps.
4. **Package `zlib-dummy` properly** and publish it to COPR. Smallest useful artifact, real value to strangers on day one.
5. **Publish the DaVinci-on-EL fix repo.** Free credibility, zero maintenance, and it seeds an audience before the distro exists.
6. **Pick a name.** Check trademarks. Register the domain and the GitHub org.

Steps 1–3 are genuinely useful even if the distro never ships. Steps 4–5 help people this month.

---

## Appendix A — Problems Already Solved (from the reference machine)

Each is a fix the distro can ship so nobody hits it again. Full detail in `rocky-homelab-full-handoff.md`.

| Problem | Fix | Ship as |
|---|---|---|
| DaVinci installer fails on `zlib` | Empty dummy RPM named `zlib` | **Package** |
| DaVinci AppImage won't mount | `fuse`, `fuse-libs` (FUSE2 compat) | Default package |
| DaVinci installer only offers "Uninstall" | Run the `.run` directly; never extract and run the inner binary | Helper script + docs |
| Jellyfin RPM repo dead (HTTP 410) | RPM Fusion | Repo config |
| RPM Fusion ↔ EPEL ffmpeg conflict | Repo priorities | Config package |
| Xbox controller invisible to Bluetooth | `scan on transport=le` — modern pads are BLE | Pairing helper |
| `bluetoothctl` 5.85 segfaults on fast input | Use non-interactive mode | Documented |
| `jstest-gtk` missing on EL10 | `joystick` package instead | Default package |
| No `android-tools` on EL10 | Fetch helper, or build the RPM | Package/helper |
| No Android udev rules; `plugdev` doesn't exist on EL | Ship rules using `OWNER=` or create the group | Config package |
| gvfs blocks gphoto2 camera access | udev rules + "Camera Mode" toggle | Config + tool |
| Flatpak services don't survive reboot | Systemd units + `loginctl enable-linger` | Quadlets/units |
| Proton VPN silently breaks Tailscale | Service ordering + detection hook | Config + tool |
| Root fills while other VGs sit empty | Thin LVM + `installonly_limit=3` | Installer default |
| Installer ignores selected disks | Guided disk flow | Installer |
| XFS labels cap at 12 characters | Validate in the installer | Installer |
| MakeMKV hangs on ASUS drives | `sdf_Stop` in `settings.conf` | Helper script |
| GPG keyservers blocked/timing out | Fetch keys over plain HTTPS instead | Helper scripts |
| Reclaiming idle space from the shared pool for a dedicated pool requires `vgreduce`→`pvdisplay -m`→`pvresize --test`→`pvresize`→`parted mklabel/mkpart`→`vgextend`, and a wrong step risks root | Wrap the exact validated, dry-run-first sequence in the storage tool from §4.2/4.6 as a single guided action | Tool (highest-priority item in §4) |

---

## Appendix B — Reference Hardware

The machine this design grew from, and the profile it targets:

- Ryzen 9 5900X, 128GB DDR4, RTX 4070 Ti Super
- MSI MAG B550 Tomahawk, SilverStone FLP-02, Noctua cooling
- 2× NVMe + 4× SATA SSD + 8TB HDD, LVM throughout
- ASUS BW-16D1X-U Blu-ray, EZ Cap capture card, multi-card reader
- Rocky Linux 10.2, KDE Plasma

**Simultaneous roles:** video editing (DaVinci Studio), gaming (Steam/Proton), media server (Jellyfin, ~600-disc library), local LLM inference, remote access (Tailscale), Blu-ray archival, Android development and flashing.

This is the target user. They exist in numbers, and nothing currently serves them well.

---

## Appendix C — Verified System Baseline (reference machine, as of 2026-09-16)

Actual confirmed versions on the Rocky 10.2 reference machine, pulled live rather than assumed. Useful as the "known-good" starting point for the eventual kickstart, and as the before-picture for tracking EL point-release drift.

- **Rocky Linux:** 10.2 (Red Quartz)
- **Kernel:** 6.12.0-211.54.1.el10_2.0.1.x86_64
- **KDE Plasma:** 6.6.4 — notably *newer* than the "EPEL ships ~6.1 for EL10" assumption used earlier in planning. EPEL is tracking Plasma closer than expected; re-evaluate the "waiting on 6.7/6.8 for the VRR/wallpaper wake-from-sleep bug" concern against this — the fix may arrive via normal EPEL updates sooner than a distro-level workaround would be needed.
- **Mesa:** 25.2.7-4.el10, from base `appstream` (see corrected §2.2 — current, not stale)
- **NVIDIA driver:** 615.71.09, **open kernel module** (`kmod-nvidia-open-dkms` / `nvidia-open`), akmod/DKMS-built — survives kernel updates cleanly, confirmed working
- **VRR/display:** RTX 4070 Ti Super driving an LG UltraGear over DisplayPort; VRR wake-from-sleep wallpaper-scramble bug present, mitigated by setting Adaptive Sync to a fixed policy via `kscreen-doctor` rather than "Automatic" (driver-version- and cable-dependent; not safe to force distro-wide — document as known-issue with test/revert commands, don't hardcode)

**To re-verify at each point release** (10.3, 10.4, …), for the cadence question in §2.2:
```
rpm -q mesa-dri-drivers mesa-vulkan-drivers   # is base Mesa still current?
plasmashell --version                          # how far is EPEL tracking Plasma?
uname -r                                        # kernel backport level
```

## Appendix D — Repo hygiene note (reference machine)

During cleanup, the reference machine was found carrying repos that Anaconda enabled by default but a desktop/workstation build doesn't need: **CRB, High Availability, Realtime, Extras, Plus** (server/cluster-oriented). Not a security risk, but dead weight against the "keep it lean" goal. Petra's kickstart should enable only what a workstation actually uses (BaseOS, AppStream, EPEL, RPM Fusion free+nonfree, plus whatever specific third-party repos ship — CUDA, Tailscale, etc.) and leave the enterprise/cluster repos disabled by default. This is also a data point for the Anaconda complaint: the stock installer's default repo set is server-shaped, not desktop-shaped.

Also removed during this session: a stray `xpadneo` Copr repo + akmod that had been installed a week earlier during controller setup but was never actually needed — stock kernel HID handles the Xbox controller (sticks/triggers) fine on its own. Lesson for the kickstart/first-run: don't install `xpadneo` by default; it's only worth adding if a user specifically needs its rumble/force-feedback support that stock HID lacks.
