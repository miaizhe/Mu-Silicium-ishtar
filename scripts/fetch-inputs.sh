#!/usr/bin/env bash
# Fetch the ishtar build inputs from public repositories.
#
#   Binaries/ishtar            -> laggantulley-debug/ishtar-uefi-ci/binaries/ishtar
#   Resources/DTBs/ishtar.dtb  -> laggantulley-debug/ishtar-uefi-ci/dtb/ishtar.dtb
#   Platforms/Xiaomi/ishtarPkg/refind/themes/rEFInd-glassy
#                              -> Pr0cella/rEFInd-glassy @ dcf38cc
#   Platforms/Xiaomi/ishtarPkg/refind/sources/gnu-efi
#                              -> gnu-efi 3.0.18
#   Platforms/Xiaomi/ishtarPkg/refind/sources/refind
#                              -> rEFInd 0.14.2 (Ubuntu orig source)
#
# Binaries/ishtar was extracted from ishtar's stock HyperOS uefi image;
# the DTB is the live /sys/firmware/fdt dump (902,020 bytes).  Both stay
# out of git: Binaries/ is a plain directory, not the Device-Binaries
# submodule the upstream patches pointed at.  The theme and the rEFInd
# sources are pinned by commit/tarball checksum and ignored by git.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC="https://github.com/laggantulley-debug/ishtar-uefi-ci.git"
THEME_SRC="https://codeload.github.com/Pr0cella/rEFInd-glassy/tar.gz/dcf38ccca2d4503dcd632549347e5a1ecdf8c100"
THEME_SHA256="bf1b7ad85cd1d2ceccf45ab27e5a609f06dcd49bce6dd242e6e4f380a5344a7c"
GNUEFI_SRC_URL="https://sourceforge.net/projects/gnu-efi/files/gnu-efi-3.0.18.tar.bz2/download"
GNUEFI_SHA256="7f212c96ee66547eeefb531267b641e5473d7d8529f0bd8ccdefd33cf7413f5c"
REFIND_SRC_URL="https://ports.ubuntu.com/ubuntu-ports/pool/universe/r/refind/refind_0.14.2.orig.tar.gz"
REFIND_SHA256="f7d93ce80da76b86c567281ea225b6a87907ce86ff77233c9357a522c115c8f0"
THEME_DIR="$HERE/Platforms/Xiaomi/ishtarPkg/refind/themes/rEFInd-glassy"
SOURCE_DIR="$HERE/Platforms/Xiaomi/ishtarPkg/refind/sources"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

verify() {
  local sha=$1 file=$2 what=$3
  echo "$sha  $file" | sha256sum --check --status || {
    echo "error: $what checksum mismatch" >&2
    exit 1
  }
}

git clone -q --depth 1 "$SRC" "$TMP/ci"
mkdir -p "$HERE/Binaries" "$HERE/Resources/DTBs"
cp -r "$TMP/ci/binaries/ishtar" "$HERE/Binaries/"
cp "$TMP/ci/dtb/ishtar.dtb" "$HERE/Resources/DTBs/"

curl -L --fail --retry 3 --connect-timeout 20 --max-time 300 -o "$TMP/rEFInd-glassy.tar.gz" "$THEME_SRC"
verify "$THEME_SHA256" "$TMP/rEFInd-glassy.tar.gz" "rEFInd-glassy tarball"
rm -rf "$THEME_DIR"
mkdir -p "$THEME_DIR"
tar -xzf "$TMP/rEFInd-glassy.tar.gz" -C "$THEME_DIR" --strip-components=1

curl -L --fail --retry 3 --connect-timeout 20 --max-time 300 -o "$TMP/gnu-efi.tar.bz2" "$GNUEFI_SRC_URL"
verify "$GNUEFI_SHA256" "$TMP/gnu-efi.tar.bz2" "GNU-EFI tarball"
curl -L --fail --retry 3 --connect-timeout 20 --max-time 300 -o "$TMP/refind.tar.gz" "$REFIND_SRC_URL"
verify "$REFIND_SHA256" "$TMP/refind.tar.gz" "rEFInd source tarball"
rm -rf "$SOURCE_DIR/gnu-efi" "$SOURCE_DIR/refind"
mkdir -p "$SOURCE_DIR/gnu-efi" "$SOURCE_DIR/refind"
tar -xjf "$TMP/gnu-efi.tar.bz2" -C "$SOURCE_DIR/gnu-efi" --strip-components=1
tar -xzf "$TMP/refind.tar.gz" -C "$SOURCE_DIR/refind" --strip-components=1

test -f "$THEME_DIR/theme.conf"
test -f "$THEME_DIR/background.png"
test -f "$THEME_DIR/fonts/nimbus-mono-28.png"
test -d "$THEME_DIR/icons"
test -f "$SOURCE_DIR/gnu-efi/Makefile"
test -f "$SOURCE_DIR/refind/Makefile"
echo "fetched Binaries/ishtar, DTB, rEFInd-glassy, GNU-EFI and rEFInd sources"
