# Embedded rEFInd

rEFInd is built from source at build time; no prebuilt rEFInd binary is
tracked in this repository.

- rEFInd source: `refind_0.14.2.orig.tar.gz` from Ubuntu ports
  <https://ports.ubuntu.com/ubuntu-ports/pool/universe/r/refind/>
  - SHA-256: `f7d93ce80da76b86c567281ea225b6a87907ce86ff77233c9357a522c115c8f0`
- GNU-EFI: 3.0.18
  - SHA-256: `7f212c96ee66547eeefb531267b641e5473d7d8529f0bd8ccdefd33cf7413f5c`

`scripts/fetch-inputs.sh` unpacks both into `sources/`, and
`scripts/build-refind.sh`:

1. builds GNU-EFI's AArch64 libs and crt0 with `aarch64-linux-gnu-gcc`;
2. applies `patches/0001-menu-wrap-up-down.patch` to `refind/menu.c`;
3. builds libeg/mok/gzip/EfiLib and the rEFInd loader;
4. links it with GNU-EFI and converts the ELF image to a PE32+ EFI
   application with `aarch64-linux-gnu-objcopy` (the same GNU-EFI objcopy
   target the Ubuntu package uses).

The generated `refind_aa64.efi` is ignored by git, like `refind.img`.

## Key patch

The ishtar key driver exposes three hardware keys and sends volume up/down
as `SCAN_UP`/`SCAN_DOWN`.  rEFInd's graphical menu normally uses
left/right for the entry list, so the patch:

- maps Up/Down to previous/next in every non-text menu;
- keeps the original Up/Down row movement in text mode;
- wraps at both ends of the list.

That makes the volume keys work in the Glassy tool row and in the OS icon
row once storage boot entries appear.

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

rEFInd itself is distributed under the BSD-3-clause and GPL-3+ licenses;
`COPYING` is the Debian copyright file from the Ubuntu package.
