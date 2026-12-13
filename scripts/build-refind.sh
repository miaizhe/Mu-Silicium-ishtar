#!/usr/bin/env bash
# Build a patched rEFInd AArch64 EFI application for the ishtar firmware.
#
# The rEFInd source and GNU-EFI are fetched by scripts/fetch-inputs.sh.
# GNU-EFI's AArch64 crt0 is linked with the normal cross compiler;
# aarch64-linux-gnu-objcopy then converts the ELF image to the PE32+
# application that the firmware loads, using the same GNU-EFI objcopy
# target as the Ubuntu package.  The patch in refind/patches/ makes
# Up/Down (which is what the ishtar key driver sends) move through the
# graphical menu with wrap-around, so the volume keys work everywhere.
#
#   ./scripts/build-refind.sh
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
cd "$HERE"

REFIND_DIR=$HERE/Platforms/Xiaomi/ishtarPkg/refind
SRC_DIR=$REFIND_DIR/sources
GNUEFI_SRC=$SRC_DIR/gnu-efi
REFIND_SRC=$SRC_DIR/refind
PATCH=$REFIND_DIR/patches/0001-menu-wrap-up-down.patch
OUT=$REFIND_DIR/refind_aa64.efi
CROSS=aarch64-linux-gnu-

command -v "${CROSS}gcc" >/dev/null || { echo "missing ${CROSS}gcc" >&2; exit 1; }
command -v "${CROSS}objcopy" >/dev/null || { echo "missing ${CROSS}objcopy" >&2; exit 1; }
command -v make >/dev/null || { echo "missing make" >&2; exit 1; }
command -v patch >/dev/null || { echo "missing patch" >&2; exit 1; }
[ -f "$GNUEFI_SRC/Makefile" ] || { echo "error: GNU-EFI source missing; run scripts/fetch-inputs.sh" >&2; exit 1; }
[ -f "$REFIND_SRC/Makefile" ] || { echo "error: rEFInd source missing; run scripts/fetch-inputs.sh" >&2; exit 1; }
[ -f "$PATCH" ] || { echo "error: $PATCH missing" >&2; exit 1; }

# GNU-EFI's libs and crt0.  The "apps" target is not used (its objcopy
# conversion does not understand the AArch64 EFI target on x86 hosts).
make -C "$GNUEFI_SRC" -j"$(nproc)" CROSS_COMPILE="$CROSS" gnuefi
# The linker script lives next to the crt0 in an installed GNU-EFI.
cp -f "$GNUEFI_SRC/gnuefi/elf_aarch64_efi.lds" "$GNUEFI_SRC/aarch64/gnuefi/"

if ! grep -q 'MaxIndex >= 0' "$REFIND_SRC/refind/menu.c"; then
  patch -p1 -d "$REFIND_SRC" < "$PATCH"
fi

MAKE_ARGS=(
  MAKEWITH=GNUEFI
  ARCH=aarch64
  "EFIINC=$GNUEFI_SRC/inc"
  "GNUEFILIB=$GNUEFI_SRC/aarch64/gnuefi"
  "EFILIB=$GNUEFI_SRC/aarch64/lib"
  "EFICRT0=$GNUEFI_SRC/aarch64/gnuefi"
  GNUEFI_ARM64_TARGET_SUPPORT=y
  OMIT_SBAT=1
)

for dir in libeg mok gzip EfiLib; do
  make -C "$REFIND_SRC/$dir" "${MAKE_ARGS[@]}"
done
make -C "$REFIND_SRC/refind" "${MAKE_ARGS[@]}" refind_aa64.so

"${CROSS}objcopy" -I elf64-littleaarch64 -O efi-app-aarch64 \
  -j .text -j .sdata -j .data -j .dynamic -j .dynsym -j .rodata \
  -j .rel -j .rela -j '.rel.*' -j '.rela.*' -j '.rel*' -j '.rela*' \
  -j .reloc --strip-unneeded \
  "$REFIND_SRC/refind/refind_aa64.so" "$OUT"

python3 - "$OUT" <<'PY'
import struct, sys
path = sys.argv[1]
data = open(path, 'rb').read()
assert data[:2] == b'MZ', 'missing MZ header'
e = struct.unpack_from('<I', data, 0x3c)[0]
assert data[e:e+4] == b'PE\0\0', 'missing PE signature'
assert struct.unpack_from('<H', data, e+4)[0] == 0xaa64, 'not an AArch64 image'
PY
echo "refind: $OUT ($(stat -c%s "$OUT") bytes, menu Up/Down wrap patch)"
