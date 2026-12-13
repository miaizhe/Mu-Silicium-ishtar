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
| Embedded rEFInd | Ubuntu ports `refind_0.14.2-2.1_arm64.deb` | `0.14.2` |

Nothing is copied from local trees: every input comes from a GitHub
repository (the embedded rEFInd binary is tracked here; the vendor binaries
and FDT are fetched by `scripts/fetch-inputs.sh`).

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
boot memory from the FDT, GOP log, display DEPEX glue).  A 3 MiB FAT12
image carrying rEFInd and the Glassy theme is embedded in the firmware and
published as a RAM disk by `IshtarRefindDxe`, which registers
`\EFI\BOOT\BOOTAA64.EFI` as the first boot option.  `ISHTAR_VENDOR_HW` stays
`0`: the firmware runs Mu drivers and `SimpleFbDxe` on the 1440x3200 panel
that XBL already lit.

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
After the three-second countdown the first boot option is `rEFInd`, which
runs from the embedded FAT image with the Glassy theme.  Hold volume up
during the countdown (`[Volume Up] Boot Manager`) to open the Mu boot
manager menu instead; if no boot option succeeds, the menu is the last
entry in `BootOrder` and opens anyway.  The image is loaded into RAM and
nothing is flashed.

Menu keys: volume up/down move the selection, power selects.  The Mu menu
uses them as Up/Down; while rEFInd is the current boot option they are
mapped to Left/Right for its horizontal graphical menu.  rEFInd's `Exit`
entry returns to the Mu boot manager.

rEFInd currently sees only its own embedded FAT volume: the base build has
no UFS or XHCI controller driver, so internal storage and USB volumes are
not enumerated yet.  Enabling the stock storage stack is a separate step
(`ISHTAR_VENDOR_HW = 1`).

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
- rEFInd is by Roderick W. Smith and contributors; the embedded AArch64
  binary is from the Ubuntu ports package (see
  `Platforms/Xiaomi/ishtarPkg/refind/README.md` and `COPYING`).
- The Glassy menu theme is by Pr0cella and contributors, based on Sunset
  and including icons from munlik/refind-theme-regular; the pinned source
  and licence are documented in `Platforms/Xiaomi/ishtarPkg/refind/README.md`.
