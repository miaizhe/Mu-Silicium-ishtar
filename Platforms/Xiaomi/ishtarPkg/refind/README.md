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

`scripts/build.sh` packs this binary and `refind.conf` into a small FAT12
image (`refind.img`, generated, not tracked).  The image is carried in the
firmware as an FFS raw section and `IshtarRefindDxe` exposes it as a RAM
disk, so rEFInd runs from a real FAT volume and can use its normal
`\EFI\BOOT` self-directory layout.
