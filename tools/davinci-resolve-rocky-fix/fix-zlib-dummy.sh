#!/usr/bin/env bash
#
# fix-zlib-dummy.sh
#
# Fixes DaVinci Resolve's installer failing on Rocky/RHEL 10-family distros
# with "Missing or outdated system packages detected: zlib" — even though
# zlib functionality is present via zlib-ng-compat.
#
# Builds an empty RPM literally named "zlib" and force-installs it, purely to
# satisfy the installer's literal package-name check. Installs zero files, so
# it cannot conflict with anything real on your system.
#
# Does NOT work on immutable/atomic systems (Bazzite, Silverblue, etc) — see
# README.md for the rpm-ostree variant on those.
#
# Repo: https://github.com/<your-username>/davinci-resolve-rocky-fix

set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "Don't run this script directly as root — it will use sudo where needed."
    exit 1
fi

if ! command -v rpm-ostree &>/dev/null && [[ -f /run/ostree-booted ]]; then
    echo "This looks like an immutable/ostree-based system (e.g. Bazzite)."
    echo "This script targets traditional dnf/rpm systems only."
    echo "See README.md for the rpm-ostree variant."
    exit 1
fi

echo "== Checking whether the fix is already applied =="
if rpm -q zlib &>/dev/null; then
    echo "zlib is already registered ($(rpm -q zlib)). Nothing to do."
    exit 0
fi

echo "== Confirming zlib-ng-compat is what's actually providing libz =="
if ! ldconfig -p | grep -q "libz.so.1"; then
    echo "WARNING: libz.so.1 not found on this system at all."
    echo "This script assumes zlib-ng-compat (or similar) already provides it."
    echo "Proceeding anyway, but this may not be the right fix for your system."
fi

echo "== Installing build tools =="
sudo dnf install -y rpm-build rpmdevtools

echo "== Setting up rpmbuild tree =="
rpmdev-setuptree

SPEC_PATH="$HOME/rpmbuild/SPECS/zlib-dummy.spec"

echo "== Writing dummy spec file =="
cat > "$SPEC_PATH" << 'EOF'
Name: zlib
Version: 1.3.1
Release: 1
Summary: Dummy package satisfying DaVinci Resolve's zlib name check
License: None
BuildArch: x86_64

%description
Empty package registering the "zlib" name in the RPM database, solely to
satisfy DaVinci Resolve's installer dependency check on systems that ship
zlib-ng-compat instead of the classic zlib package. Installs zero files.
Actual zlib functionality is provided by zlib-ng-compat.

%files

%changelog
EOF

echo "== Building the package =="
rpmbuild -bb "$SPEC_PATH"

RPM_PATH=$(find "$HOME/rpmbuild/RPMS" -name "zlib-1.3.1-1*.rpm" | head -n1)

if [[ -z "$RPM_PATH" ]]; then
    echo "ERROR: build did not produce the expected RPM. Check rpmbuild output above."
    exit 1
fi

echo "== Force-installing $RPM_PATH =="
echo "(--nodeps is required: zlib-ng-compat declares a metadata-level Conflicts"
echo " against the 'zlib' name, even though this package touches zero files.)"
sudo rpm -i --nodeps "$RPM_PATH"

echo "== Verifying =="
if rpm -q zlib &>/dev/null; then
    echo "Success: $(rpm -q zlib) is now registered."
    echo "You can now re-run the DaVinci Resolve installer:"
    echo "  sudo ./DaVinci_Resolve_Studio_*_Linux.run"
else
    echo "ERROR: install appeared to succeed but rpm -q zlib still fails. Please open an issue."
    exit 1
fi
