# DaVinci Resolve on Rocky Linux / RHEL-family: Installer Fix

Fixes two real, reproducible problems installing **DaVinci Resolve (Free or Studio)**
on Rocky Linux 10.2 and other RPM/dnf-based distros descended from RHEL/Fedora
(Bazzite, Fedora, Nobara, AlmaLinux, etc).

Not affiliated with or endorsed by Blackmagic Design. Use at your own risk — this
edits your RPM database with a package that intentionally installs nothing.

## Who this is for

You downloaded `DaVinci_Resolve_Studio_XX.X_Linux.run` (or the free version),
tried to install it, and hit one or both of:

1. The installer only ever offers **"Ready to Uninstall"** — never "Install" —
   no matter what you do.
2. The installer gets past that, launches its GUI, and then reports:
   > Missing or outdated system packages detected.
   > Please install the following missing packages: **zlib**

...even though `zlib` functionality is clearly present on your system.

## Root cause #1 — running the installer binary directly instead of through the AppImage

The `.run` file is a **type-2 AppImage**. If you extract it manually
(`--appimage-extract`) and then run the inner `installer` binary directly, it's
missing environment context that AppRun normally sets up (`LD_LIBRARY_PATH`,
`QT_QPA_PLATFORM_PLUGIN_PATH`, etc). Depending on exactly how you patch around
that, you can end up with a broken environment that causes the installer to
only ever show the Uninstall path.

**Fix:** don't extract manually. Run the `.run` file itself, directly, as root.
Let the AppImage runtime mount and launch it the way it's designed to:

```bash
chmod +x DaVinci_Resolve_Studio_*_Linux.run
sudo ./DaVinci_Resolve_Studio_*_Linux.run
```

If this fails with a FUSE error (`Cannot mount AppImage, please check your FUSE
setup`), install the FUSE2 compatibility layer — Rocky 10 and other newer
RHEL-family releases ship FUSE3 by default, and older-style AppImages need FUSE2:

```bash
sudo dnf install -y fuse fuse-libs
```

If your download was interrupted or resumed at any point, verify it's not
truncated before troubleshooting further — a partial file produces the same
FUSE error:

```bash
ls -lh DaVinci_Resolve_Studio_*_Linux.run
# Studio builds are roughly 10-11GB. Anything drastically smaller is truncated — re-download it.
```

## Root cause #2 — the `zlib` package name check fails against `zlib-ng-compat`

Rocky 10 (and other current RHEL 10 rebuilds) ship **`zlib-ng-compat`** instead
of the classic `zlib` package. It's a drop-in replacement — it provides the same
`libz.so.1` library and even declares `Provides: zlib` for `dnf`'s dependency
resolver — but it does **not** register under the literal package name `zlib`.

Blackmagic's installer dependency checker does a literal package-name lookup
(effectively `rpm -q zlib`), not a `Provides:` lookup, so it fails even though
the actual library is present and working.

You can confirm this yourself:

```bash
rpm -q zlib                    # → package zlib is not installed
ldconfig -p | grep libz.so     # → libz.so.1 IS present, via zlib-ng-compat
```

**Fix:** build and force-install an empty "dummy" RPM literally named `zlib`.
It installs zero files, so it cannot conflict with anything real — it only
exists to satisfy the installer's naming check. See `fix-zlib-dummy.sh` in this
repo, or do it manually:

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

# zlib-ng-compat declares Conflicts: zlib at the metadata level (not a real
# file conflict — our package touches zero files), so --nodeps is required:
sudo rpm -i --nodeps ~/rpmbuild/RPMS/x86_64/zlib-1.3.1-1.x86_64.rpm

rpm -q zlib   # should now return zlib-1.3.1-1.x86_64
```

Then re-run the installer:

```bash
sudo ./DaVinci_Resolve_Studio_*_Linux.run
```

It should now offer **Install** correctly and complete normally.

## Bazzite specifically (Fedora Atomic / immutable / rpm-ostree)

Bazzite is RPM-based but uses an **immutable, image-based** filesystem —
`dnf`/`rpm` don't work the same way as on traditional Rocky/Fedora. The dummy
package approach still works in spirit, but the mechanics differ:

- Use `rpm-ostree install` (layered package) instead of `sudo dnf install` for
  `rpm-build`/`rpmdevtools`, and expect to **reboot** after layering.
- Building and force-installing the dummy `zlib` RPM directly into the live
  root filesystem is not the intended workflow on an atomic system. The safer
  path is to build the dummy RPM as above (building doesn't touch the base
  image) and layer it with `rpm-ostree install --force <path-to-rpm>`, then
  reboot.
- This is untested by the repo author on real Bazzite hardware — **PRs and
  reports from actual Bazzite users very welcome.**

## CachyOS — different distro family, this fix does not apply

CachyOS is **Arch-based** (pacman/AUR), not RPM-based at all. It doesn't have
`zlib-ng-compat`, doesn't use `rpm`, and won't hit this specific error. If
you're on CachyOS and DaVinci Resolve won't install, your issue is unrelated
to this repo — check the AUR `davinci-resolve` package instead of the
Blackmagic `.run` installer.

## `fix-zlib-dummy.sh`

Automates the Root Cause #2 fix on traditional (non-atomic) RPM/dnf systems —
Rocky, Fedora Workstation/Server, AlmaLinux, Nobara, etc.

```bash
chmod +x fix-zlib-dummy.sh
sudo ./fix-zlib-dummy.sh
```

It's idempotent — safe to re-run if the dummy package is already installed.

## Tested on

- Rocky Linux 10.2 (Red Quartz), KDE Plasma, DaVinci Resolve Studio 21.1

If this fixed it for you on another distro/version, please open a PR to add it
to this list.

## Not covered here

This repo only addresses the *installer* failing to install. GPU drivers,
OpenCL/CUDA setup, and DaVinci-specific rendering issues are separate topics.
