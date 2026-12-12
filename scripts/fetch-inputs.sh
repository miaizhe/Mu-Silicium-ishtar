#!/usr/bin/env bash
# Fetch the ishtar vendor inputs from the public GitHub CI repository.
#
#   Binaries/ishtar      -> laggantulley-debug/ishtar-uefi-ci/binaries/ishtar
#   Resources/DTBs/ishtar.dtb -> laggantulley-debug/ishtar-uefi-ci/dtb/ishtar.dtb
#
# Binaries/ishtar was extracted from ishtar's stock HyperOS uefi image;
# the DTB is the live /sys/firmware/fdt dump (902,020 bytes).  Both stay
# out of git: Binaries/ is a plain directory, not the Device-Binaries
# submodule the upstream patches pointed at.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC="https://github.com/laggantulley-debug/ishtar-uefi-ci.git"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

git clone -q --depth 1 "$SRC" "$TMP/ci"
mkdir -p "$HERE/Binaries" "$HERE/Resources/DTBs"
cp -r "$TMP/ci/binaries/ishtar" "$HERE/Binaries/"
cp "$TMP/ci/dtb/ishtar.dtb" "$HERE/Resources/DTBs/"
echo "fetched Binaries/ishtar and Resources/DTBs/ishtar.dtb"
