#!/usr/bin/env bash
#
# install-makemkv-rocky.sh
#
# Builds and installs MakeMKV from source on Rocky Linux 10 / RHEL 10-family
# distros, with GPG signature + SHA256 verification of the downloaded
# tarballs before anything is compiled or installed.
#
# makemkv-bin is a closed-source binary component. This script verifies it
# against MakeMKV's own signed checksums before building, rather than
# trusting a bare download.
#
# Requires: RPM Fusion already enabled (for ffmpeg-free-devel). If you set
# that up for DaVinci Resolve/Jellyfin earlier, you're already covered.

set -euo pipefail

MAKEMKV_VERSION="${MAKEMKV_VERSION:-1.18.4}"
MAKEMKV_GPG_KEY="2ECF23305F1FC0B32001673394E3083A18042697"
BUILD_DIR="$(mktemp -d /tmp/makemkv-build.XXXXXX)"

echo "== Building MakeMKV ${MAKEMKV_VERSION} =="
echo "Build dir: ${BUILD_DIR}"
echo "(Check https://forum.makemkv.com/forum/viewtopic.php?f=3&t=224 if a"
echo " newer version exists and re-run with MAKEMKV_VERSION=x.y.z ./install-makemkv-rocky.sh)"
echo

if [[ $EUID -eq 0 ]]; then
    echo "Don't run this directly as root — it uses sudo where needed."
    exit 1
fi

echo "== Installing build dependencies =="
sudo dnf groupinstall -y "Development Tools"
sudo dnf install -y \
    openssl-devel \
    expat-devel \
    ffmpeg-free-devel \
    mesa-libGL-devel \
    qt5-qtbase-devel \
    zlib-ng-devel \
    gnupg2 \
    pkgconf-pkg-config

cd "$BUILD_DIR"

echo
echo "== Downloading tarballs and signed checksum file =="
curl -fSLO "https://www.makemkv.com/download/makemkv-oss-${MAKEMKV_VERSION}.tar.gz"
curl -fSLO "https://www.makemkv.com/download/makemkv-bin-${MAKEMKV_VERSION}.tar.gz"
curl -fSLo "sha256sums.txt.sig" "https://www.makemkv.com/download/makemkv-sha-${MAKEMKV_VERSION}.txt"

echo
echo "== Verifying MakeMKV's GPG signature on the checksum file =="
export GNUPGHOME="${BUILD_DIR}/gnupg"
mkdir -p "$GNUPGHOME"
chmod 700 "$GNUPGHOME"

gpg --batch --keyserver keyserver.ubuntu.com --recv-keys "$MAKEMKV_GPG_KEY"
gpg --batch --decrypt --output sha256sums.txt sha256sums.txt.sig

echo
echo "== Verifying tarball checksums against the signed, verified list =="
for pkg in "makemkv-oss-${MAKEMKV_VERSION}.tar.gz" "makemkv-bin-${MAKEMKV_VERSION}.tar.gz"; do
    expected="$(grep " ${pkg}\$" sha256sums.txt | awk '{print $1}')"
    if [[ -z "$expected" ]]; then
        echo "ERROR: no checksum entry found for ${pkg}. Aborting — do not trust this download."
        exit 1
    fi
    echo "${expected}  ${pkg}" | sha256sum -c -
done

echo
echo "== Signature and checksums verified. Extracting =="
tar xzf "makemkv-oss-${MAKEMKV_VERSION}.tar.gz"
tar xzf "makemkv-bin-${MAKEMKV_VERSION}.tar.gz"

echo
echo "== Building makemkv-oss =="
cd "${BUILD_DIR}/makemkv-oss-${MAKEMKV_VERSION}"
./configure
make -j"$(nproc)"
sudo make install

echo
echo "== Building makemkv-bin =="
echo "(This will prompt you to accept MakeMKV's EULA interactively.)"
cd "${BUILD_DIR}/makemkv-bin-${MAKEMKV_VERSION}"
make -j"$(nproc)"
sudo make install

echo
echo "== Cleaning up build directory =="
cd /
rm -rf "$BUILD_DIR"

echo
echo "== Done =="
echo "Launch with: makemkv"
echo
echo "MakeMKV runs on a free 'beta' license that expires roughly monthly."
echo "Get a current key from the pinned thread at forum.makemkv.com when it"
echo "expires — MakeMKV -> Help -> Register."
