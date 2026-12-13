# Mu-Silicium ishtar (Xiaomi 13 Ultra) — plain UEFI, no UniXNU

Standalone Mu-Silicium firmware for the Xiaomi 13 Ultra (`ishtar`, SM8550-AB)
based on the **UniXNU upstream ishtar adaptation**, with the UniXNU boot
components removed.

## Lineage

| Input | Source | Revision |
| --- | --- | --- |
| Mu-Silicium fork | [UniXNU/uefi-sheng](https://github.com/UniXNU/uefi-sheng) | `20ac23d5` (PR #2 head, the pinned ishtar base) |
| ishtarPkg board package | [markakash/UniXNU-ishtar](https://github.com/markakash/UniXNU-ishtar) `firmware/` patches 0001 + 0002 | `main` |
| Vendor binaries `Binaries/ishtar` | [laggantulley-debug/ishtar-uefi-ci](https://github.com/laggantulley-debug/ishtar-uefi-ci) `binaries/ishtar` | `main` |
| Live FDT `ishtar.dtb` | same repository, `dtb/ishtar.dtb` | `main` |

Nothing is copied from local trees: every input is fetched from GitHub.

## What was removed

The upstream ishtarPkg embeds the UniXNU boot chain.  This repository drops it:

- `ishtar.dsc`: `UniXNU.efi`, `UniXNUDxe`, `UniXNURamDiskDxe`,
  `DarwinBoot` components and the `UniXNULib` library class.
- `Include/DXE.inc`: the `UniXNURamDiskDxe` and `DarwinBoot` driver entries.
- `ishtar.fdf`: the `UniXNU` application/driver block.
- `DeviceBuild.py`: the `UNIXNU_ROOT`/`UniXNU/package` PACKAGES_PATH entry
  (and `Binaries` is a plain directory instead of a required submodule).

What remains is the standard Mu-Silicium boot path: BDS, the UEFI boot
manager menu (`BootManagerMenuApp` via `SiliciumPkg/Extra.fdf.inc`), the
Silicium SEC/PEI chain, and the ishtar board drivers (key input via SPMI,
boot memory from the FDT, GOP log, display DEPEX glue).  `ISHTAR_VENDOR_HW`
stays `0`: the firmware runs Mu drivers and `SimpleFbDxe` on the 1440x3200
panel that XBL already lit.

## Build

```sh
# one-time: vendor binaries + live DTB (from the public GitHub CI repo)
./scripts/fetch-inputs.sh

# firmware + Mu-ishtar.img (fastboot-bootable Android boot image)
./scripts/build.sh          # RELEASE, or ./scripts/build.sh DEBUG
```

Requirements: `clang lld llvm nasm iasl device-tree-compiler mtools
build-essential python3-venv` (see `setup_env.sh` for the full package
list).  The script pins the submodules to the superproject commits, installs
`pip-requirements.txt` into `venv/`, runs `stuart_update` (reusing the
git-configured proxy for the external downloads), and then
`build_uefi.py -d ishtar`.

Artifacts: `Build/ishtarPkg/<TARGET>_CLANGPDB/FV/SILICIUM_UEFI.fd`
(0x300000 bytes) and `Mu-ishtar.img` (BootShim + gzipped FD + ishtar.dtb,
header version 1).

## Boot

```sh
fastboot boot Mu-ishtar.img
```

BootShim hands the FD over to the firmware on the XBL-lit framebuffer.
The Boot Manager menu is presented automatically on every boot, because this
port has no bootable OS yet; selecting `Internal Storage` or `USB Storage`
that does not boot returns to the menu.  The image is loaded into RAM and
nothing is flashed.

Menu keys: volume up = up, volume down = down, power = enter.  Holding volume
up during the three-second countdown also works (`[Volume Up] Boot Manager`).

## Status

Adaptation of the upstream tree; the UniXNU boot chain is removed.  Build
verification is on a host.  On hardware the same caveats as the upstream
ishtar port apply: vendor hardware drivers are off, so storage, USB
peripherals and charging need the stock driver chain (`ISHTAR_VENDOR_HW = 1`)
before they work; that path was untested upstream and blanks the panel on
the sibling sheng port.

## Attribution

- UniXNU/uefi-sheng: UEFI firmware for sheng (SM8550), a Mu-Silicium fork for
  UniXNU, under its own license.
- The ishtarPkg board package, its drivers and the boot-image configuration
  come from markakash/UniXNU-ishtar (`firmware/`), attributed to Akash
  Srivastava and the ishtar port authors.
- Binaries/ishtar and ishtar.dtb are published by
  laggantulley-debug/ishtar-uefi-ci.
