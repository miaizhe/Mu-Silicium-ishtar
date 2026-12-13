#!/usr/bin/env bash
# Fetch the ishtar build inputs from public GitHub repositories.
#
#   Binaries/ishtar            -> laggantulley-debug/ishtar-uefi-ci/binaries/ishtar
#   Resources/DTBs/ishtar.dtb  -> laggantulley-debug/ishtar-uefi-ci/dtb/ishtar.dtb
#   Platforms/Xiaomi/ishtarPkg/refind/themes/rEFInd-glassy
#                              -> Pr0cella/rEFInd-glassy @ dcf38cc
#
# Binaries/ishtar was extracted from ishtar's stock HyperOS uefi image;
# the DTB is the live /sys/firmware/fdt dump (902,020 bytes).  Both stay
# out of git: Binaries/ is a plain directory, not the Device-Binaries
# submodule the upstream patches pointed at.  The rEFInd theme is pinned by
# commit and tarball checksum; the generated theme directory is ignored.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC="https://github.com/laggantulley-debug/ishtar-uefi-ci.git"
THEME_SRC="https://codeload.github.com/Pr0cella/rEFInd-glassy/tar.gz/dcf38ccca2d4503dcd632549347e5a1ecdf8c100"
THEME_SHA256="bf1b7ad85cd1d2ceccf45ab27e5a609f06dcd49bce6dd242e6e4f380a5344a7c"
THEME_DIR="$HERE/Platforms/Xiaomi/ishtarPkg/refind/themes/rEFInd-glassy"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

git clone -q --depth 1 "$SRC" "$TMP/ci"
mkdir -p "$HERE/Binaries" "$HERE/Resources/DTBs"
cp -r "$TMP/ci/binaries/ishtar" "$HERE/Binaries/"
cp "$TMP/ci/dtb/ishtar.dtb" "$HERE/Resources/DTBs/"

curl -L --fail --retry 3 -o "$TMP/rEFInd-glassy.tar.gz" "$THEME_SRC"
echo "$THEME_SHA256  $TMP/rEFInd-glassy.tar.gz" | sha256sum --check --status || {
  echo "error: rEFInd-glassy tarball checksum mismatch" >&2
  exit 1
}
rm -rf "$THEME_DIR"
mkdir -p "$THEME_DIR"
tar -xzf "$TMP/rEFInd-glassy.tar.gz" -C "$THEME_DIR" --strip-components=1

test -f "$THEME_DIR/theme.conf"
test -f "$THEME_DIR/background.png"
test -f "$THEME_DIR/fonts/nimbus-mono-28.png"
test -d "$THEME_DIR/icons"
echo "fetched Binaries/ishtar, Resources/DTBs/ishtar.dtb and the rEFInd-glassy theme"
