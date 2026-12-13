# Embedded rEFInd

`refind_aa64.efi` is the AArch64 rEFInd application from the Ubuntu 24.04
`refind` package, version 0.14.2-2.1:

- package: `refind_0.14.2-2.1_arm64.deb` from
  <https://ports.ubuntu.com/ubuntu-ports/pool/universe/r/refind/>
- extracted from `usr/share/refind/refind/refind_aa64.efi`
- SHA-256: `f8c9c4168c68a60aed9fd1c8e9349220b9d20d0a1c83479fda8e4195980de07c`

Upstream: <https://www.rodsbooks.com/refind/>.  rEFInd is distributed under
the BSD-3-clause and GPL-3+ licenses; the Debian copyright file is kept as
`COPYING`.

`scripts/build.sh` packs this binary, `refind.conf` and the Glassy theme into
a 3 MiB FAT12 image (`refind.img`, generated, not tracked).  The image is
carried in the firmware as an FFS raw section and `IshtarRefindDxe` exposes
it as a RAM disk, so rEFInd runs from a real FAT volume and can use its
normal `\EFI\BOOT` self-directory layout.

## Glassy theme

The menu theme is [Pr0cella/rEFInd-glassy](https://github.com/Pr0cella/rEFInd-glassy),
pinned at commit `dcf38ccca2d4503dcd632549347e5a1ecdf8c100`:

- tarball: `https://codeload.github.com/Pr0cella/rEFInd-glassy/tar.gz/dcf38ccca2d4503dcd632549347e5a1ecdf8c100`
- tarball SHA-256: `bf1b7ad85cd1d2ceccf45ab27e5a609f06dcd49bce6dd242e6e4f380a5344a7c`
- fetched by `scripts/fetch-inputs.sh` into `themes/rEFInd-glassy/` (ignored by git)
- `theme.conf` sets the banner, 28 px Nimbus Mono font, icons and selection
  graphics; `refind.conf` adds `about` and `exit` to the theme's tool list
  and keeps the menu open with `timeout 0`.

`background-1440x3200.png` is a centre-crop and resize of the theme's
1920x1080 background to the ishtar panel (1440x3200), stored under the same
theme licence.  `scripts/build.sh` installs it as the theme's
`background.png`, so the theme's own `banner`/`banner_scale` lines work
unchanged without stretching the image.

The theme is distributed under the terms in its `LICENSE` file, which is
copied into the embedded image next to `theme.conf`.  Upstream attribution:
the theme is based on
[Sunset](https://gitlab.com/realmain/rEFInd-sunset) and includes OS icons
from [munlik/refind-theme-regular](https://github.com/munlik/refind-theme-regular).
