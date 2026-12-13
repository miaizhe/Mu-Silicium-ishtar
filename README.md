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
| rEFInd | Ubuntu `refind_0.14.2.orig.tar.gz` + GNU-EFI 3.0.18 | `0.14.2` |

Nothing is copied from local trees: every input comes from a public
repository.  The vendor binaries and FDT are fetched by
`scripts/fetch-inputs.sh`; rEFInd and the Glassy theme are fetched and
built there as well, rather than tracked as prebuilt binaries.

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
`\EFI\BOOT\BOOTAA64.EFI` as the first boot option.

The firmware now runs the stock ishtar vendor stack (`ISHTAR_VENDOR_HW = 1`,
`USE_CUSTOM_DISPLAY_DRIVER = 1`): the stock DisplayDxe with the M1 42 02 0a
panel XML brings up the panel, and the vendor XHCI/USB host, UFS, charger,
PMIC and clock drivers are present.  `IshtarDisplayDepexDxe` supplies the
two orphan DEPEX protocols that the unmodified stock DisplayDxe expects.

## Build

```sh
# one-time: vendor binaries, DTB, rEFInd/GNU-EFI sources and the theme
./scripts/fetch-inputs.sh

# firmware + Mu-ishtar.img (fastboot-bootable Android boot image)
./scripts/build.sh          # RELEASE, or ./scripts/build.sh DEBUG
```

Requirements: `clang lld llvm nasm iasl device-tree-compiler mtools
build-essential python3-venv gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu
patch file` (see `setup_env.sh` for the full package list).  The script pins
the submodules to the superproject commits, installs `pip-requirements.txt`
into `venv/`, runs `stuart_update` (reusing the git-configured proxy for the
external downloads), builds the patched rEFInd application, packs the FAT
image and then runs `build_uefi.py -d ishtar`.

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

Menu keys: volume up/down move the selection and wrap at the ends of the
list, power selects.  The Mu menu and rEFInd both use the same Up/Down
mapping; the rEFInd source is patched so its graphical menu accepts those
keys.  rEFInd's `Exit` entry returns to the Mu boot manager.

Before BDS starts the first boot option, `PlatformBootManagerPriorityBoot`
dispatches and connects all controllers (`EfiBootManagerConnectAll`), so
rEFInd sees the USB and UFS volumes exposed by the vendor stack as well as
its embedded FAT volume.  USB host needs a USB-C OTG adapter/drive; the
stock charger/PMIC/UCDxe stack handles Type-C role and VBUS.  Insert the
drive before booting.

## Status

Adaptation of the upstream tree; the UniXNU boot chain is removed.  Build
verification is on a host.  The stock vendor driver chain is now enabled
for the panel, UFS and USB; the stock display chain and USB/UFS enumeration
are under hardware test.  The previous `ISHTAR_VENDOR_HW = 0` image remains
the fallback if the panel does not come up.  The equivalent vendor stack
blanks the panel on sheng, which is why the fallback is kept.

## Attribution

- UniXNU/uefi-sheng: UEFI firmware for sheng (SM8550), a Mu-Silicium fork for
  UniXNU, under its own license.
- The ishtarPkg board package, its drivers and the boot-image configuration
  come from markakash/UniXNU-ishtar (`firmware/`), attributed to Akash
  Srivastava and the ishtar port authors.
- Binaries/ishtar and ishtar.dtb are published by
  laggantulley-debug/ishtar-uefi-ci.
- rEFInd is by Roderick W. Smith and contributors.  It is built from the
  Ubuntu 0.14.2 source in CI with GNU-EFI and the menu patch under
  `Platforms/Xiaomi/ishtarPkg/refind/` (see that directory's `README.md`
  and `COPYING`).
- The Glassy menu theme is by Pr0cella and contributors, based on Sunset
  and including icons from munlik/refind-theme-regular; the pinned source
  and licence are documented in `Platforms/Xiaomi/ishtarPkg/refind/README.md`.
