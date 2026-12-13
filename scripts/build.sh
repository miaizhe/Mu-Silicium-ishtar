#!/usr/bin/env bash
# Build the ishtar UEFI firmware (SILICIUM_UEFI.fd) and Mu-ishtar.img
# from this Mu-Silicium tree.  Everything comes from GitHub:
#
#   UniXNU/uefi-sheng                    @ 20ac23d5 (ishtarPkg base, PR #2 head)
#   markakash/UniXNU-ishtar              firmware/ ishtarPkg patches (0001, 0002)
#   laggantulley-debug/ishtar-uefi-ci    Binaries/ishtar + dtb/ishtar.dtb
#
# The firmware is plain Mu-Silicium: the UniXNU boot components
# (UniXNU, UniXNUDxe, UniXNURamDiskDxe, DarwinBoot, UniXNULib) have been
# removed from ishtarPkg; the standard Silicium boot path remains.
#
#   ./scripts/build.sh [RELEASE|DEBUG]
#
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
TARGET=${1:-RELEASE}
cd "$HERE"

command -v clang >/dev/null || { echo "missing clang"; exit 1; }
command -v lld-link >/dev/null || { echo "missing lld-link"; exit 1; }
command -v iasl >/dev/null || { echo "missing iasl"; exit 1; }
command -v nasm >/dev/null || { echo "missing nasm"; exit 1; }
command -v dtc >/dev/null || { echo "missing dtc"; exit 1; }
command -v mtools >/dev/null || { echo "missing mtools"; exit 1; }
command -v mformat >/dev/null || { echo "missing mformat"; exit 1; }
command -v mcopy >/dev/null || { echo "missing mcopy"; exit 1; }
command -v mmd >/dev/null || { echo "missing mmd"; exit 1; }

# 1. Vendor inputs (plain directory, not the Device-Binaries submodule).
if [ ! -f Binaries/ishtar/RawFiles/SecParti.cfg ]; then
  echo "error: Binaries/ishtar missing; run scripts/fetch-inputs.sh" >&2
  exit 1
fi
if [ ! -f Resources/DTBs/ishtar.dtb ]; then
  echo "error: Resources/DTBs/ishtar.dtb missing; run scripts/fetch-inputs.sh" >&2
  exit 1
fi

# 2. Embedded rEFInd FAT image.  rEFInd must run from a filesystem so that
#    its InitRefitLib() can open the volume root and its own directory; the
#    image is carried in the FV and IshtarRefindDxe exposes it as a RAM disk.
REFIND_DIR=Platforms/Xiaomi/ishtarPkg/refind
REFIND_IMG=$REFIND_DIR/refind.img
REFIND_THEME=$REFIND_DIR/themes/rEFInd-glassy
REFIND_IMG_SECTORS=6144   # 3 MiB; room for the theme and future files
if [ ! -f "$REFIND_DIR/refind_aa64.efi" ]; then
  echo "error: $REFIND_DIR/refind_aa64.efi missing" >&2
  exit 1
fi
if [ ! -f "$REFIND_THEME/theme.conf" ] || [ ! -d "$REFIND_THEME/icons" ]; then
  echo "error: rEFInd-glassy theme missing; run scripts/fetch-inputs.sh" >&2
  exit 1
fi
echo "f8c9c4168c68a60aed9fd1c8e9349220b9d20d0a1c83479fda8e4195980de07c  $REFIND_DIR/refind_aa64.efi" \
  | sha256sum --check --status || {
    echo "error: $REFIND_DIR/refind_aa64.efi checksum mismatch" >&2
    exit 1
  }

# The upstream icons include a few large PNGs; optipng keeps the FAT image
# and the compressed FVMAIN comfortably inside the 3 MiB flash device.
if command -v optipng >/dev/null; then
  optipng -quiet -o2 "$REFIND_THEME"/icons/*.png || true
fi

rm -f "$REFIND_IMG"
dd if=/dev/zero of="$REFIND_IMG" bs=512 count=$REFIND_IMG_SECTORS status=none
mformat -i "$REFIND_IMG" -T $REFIND_IMG_SECTORS -h 32 -s 32 -v REFIND ::
mmd -i "$REFIND_IMG" ::/EFI ::/EFI/BOOT
mmd -i "$REFIND_IMG" ::/EFI/BOOT/themes ::/EFI/BOOT/themes/rEFInd-glassy
mmd -i "$REFIND_IMG" ::/EFI/BOOT/themes/rEFInd-glassy/icons \
                    ::/EFI/BOOT/themes/rEFInd-glassy/fonts
mcopy -i "$REFIND_IMG" "$REFIND_DIR/refind_aa64.efi" ::/EFI/BOOT/BOOTAA64.EFI
mcopy -i "$REFIND_IMG" "$REFIND_DIR/refind.conf" ::/EFI/BOOT/refind.conf
# The theme's 1920x1080 banner is adapted to the ishtar panel elsewhere;
# keep the upstream filename so theme.conf needs no edits.
mcopy -i "$REFIND_IMG" "$REFIND_DIR/background-1440x3200.png" \
      ::/EFI/BOOT/themes/rEFInd-glassy/background.png
mcopy -i "$REFIND_IMG" "$REFIND_THEME/theme.conf" "$REFIND_THEME/LICENSE" \
      "$REFIND_THEME/README.md" ::/EFI/BOOT/themes/rEFInd-glassy/
mcopy -i "$REFIND_IMG" "$REFIND_THEME/fonts/nimbus-mono-28.png" \
      ::/EFI/BOOT/themes/rEFInd-glassy/fonts/
mcopy -s -i "$REFIND_IMG" "$REFIND_THEME/icons" \
      ::/EFI/BOOT/themes/rEFInd-glassy/
echo "refind: $REFIND_IMG ($(stat -c%s "$REFIND_IMG") bytes, theme rEFInd-glassy)"

# 3. Submodules pinned by the superproject.
git submodule update --init --recursive
git ls-tree HEAD -r | awk '$2=="commit"{print $3" "$4}' | while read -r sha path; do
  [ "$path" = "Binaries" ] && continue
  [ -e "$path/.git" ] || continue
  # actions/checkout normally already has the recorded commit; only fetch
  # when the object is missing (avoids a redundant network round-trip).
  if ! git -C "$path" cat-file -e "$sha^{commit}" 2>/dev/null; then
    if ! git -C "$path" fetch -q origin "$sha"; then
      echo "error: cannot fetch $sha for $path" >&2
      exit 1
    fi
  fi
  git -C "$path" checkout -q "$sha"
done

# 4. Python build environment.
#    The extdep downloader uses Python urllib, which does not read git's
#    proxy config; expose the git-configured proxy to pip/stuart when the
#    caller has not set one.
if [ -z "${http_proxy:-}" ] && [ -z "${https_proxy:-}" ]; then
  GIT_PROXY=$(git config --get http.proxy || true)
  case "$GIT_PROXY" in
    socks5://*|socks5h://*|http://*|https://*)
      PROXY_HOSTPORT=${GIT_PROXY#*://}
      PROXY_HOSTPORT=${PROXY_HOSTPORT%%/*}
      PROXY_HOST=${PROXY_HOSTPORT%:*}
      PROXY_PORT=${PROXY_HOSTPORT##*:}
      # urllib does not speak socks5; the local proxy also serves HTTP.
      export http_proxy="http://${PROXY_HOST}:${PROXY_PORT}"
      export https_proxy="$http_proxy"
      ;;
  esac
fi
if [ ! -x venv/bin/python ]; then
  python3 -m venv venv
fi
venv/bin/pip -q install --upgrade pip
venv/bin/pip -q install -r pip-requirements.txt

# 5. External dependencies (Mu-Basetools, OneCrypto, nasm).
venv/bin/stuart_update -c Platforms/Xiaomi/ishtarPkg/DeviceBuild.py

# 6. Build the firmware and pack the boot image.
venv/bin/python build_uefi.py -d ishtar -r "$TARGET"

FD=$(find Build -path '*ishtarPkg*' -name 'SILICIUM_UEFI.fd' | head -1)
[ -n "$FD" ] || { echo "build.sh: no SILICIUM_UEFI.fd produced"; exit 1; }
echo "== done: $FD ($(stat -c %s "$FD") bytes, expected 0x300000 = 3145728) =="
echo "== boot image: Mu-ishtar.img =="
