/** @file
  Publish the embedded rEFInd FAT image as a RAM disk.

  The firmware carries a small FAT12 image as an FFS raw section.  This
  driver exposes it as a normal block device (with a stable VenHw device
  path) so EnhancedFatDxe can mount it, then registers the standard
  \EFI\BOOT\BOOTAA64.EFI fallback path as the first boot option.

  Loading rEFInd from a real FAT volume, rather than directly from the FV,
  matters: rEFInd opens the root and its own directory to read refind.conf
  and to identify its self volume.

  SPDX-License-Identifier: BSD-2-Clause-Patent
**/

#include <Uefi.h>
#include <Pi/PiFirmwareFile.h>
#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>
#include <Library/DebugLib.h>
#include <Library/DevicePathLib.h>
#include <Library/DxeServicesLib.h>
#include <Library/MemoryAllocationLib.h>
#include <Library/UefiBootManagerLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiDriverEntryPoint.h>
#include <Library/UefiLib.h>
#include <Library/UefiRuntimeServicesTableLib.h>
#include <Protocol/BlockIo.h>
#include <Protocol/DevicePath.h>
#include "../IshtarRefind.h"

#define ISHTAR_REFIND_BLOCK_SIZE  512

//
// FFS file name GUID of the raw FAT image in ishtar.fdf.
//
STATIC CONST EFI_GUID  mIshtarRefindDiskGuid = {
  0x6B5B4C0E, 0x2F4A, 0x4E8B, { 0x9D, 0x7C, 0x1A, 0x3F, 0x5E, 0x8C, 0x2B, 0x71 }
};

STATIC EFI_GUID  mIshtarRefindVariableGuid = ISHTAR_REFIND_VARIABLE_GUID;

typedef struct {
  EFI_BLOCK_IO_PROTOCOL    BlockIo;
  EFI_BLOCK_IO_MEDIA       Media;
  UINT8                    *Image;
  UINTN                    ImageSize;
  EFI_HANDLE               Handle;
} ISHTAR_REFIND_PRIVATE;

STATIC ISHTAR_REFIND_PRIVATE  mPrivate;

STATIC
EFI_STATUS
EFIAPI
IshtarRefindReset (
  IN EFI_BLOCK_IO_PROTOCOL  *This,
  IN BOOLEAN                ExtendedVerification
  )
{
  return EFI_SUCCESS;
}

STATIC
EFI_STATUS
EFIAPI
IshtarRefindReadBlocks (
  IN EFI_BLOCK_IO_PROTOCOL  *This,
  IN UINT32                 MediaId,
  IN EFI_LBA                Lba,
  IN UINTN                  BufferSize,
  OUT VOID                  *Buffer
  )
{
  ISHTAR_REFIND_PRIVATE  *Private;
  UINTN                  NumberOfBlocks;

  Private = BASE_CR (This, ISHTAR_REFIND_PRIVATE, BlockIo);

  if (MediaId != Private->Media.MediaId) {
    return EFI_MEDIA_CHANGED;
  }

  if (BufferSize == 0) {
    return EFI_SUCCESS;
  }

  if (Buffer == NULL) {
    return EFI_INVALID_PARAMETER;
  }

  if ((BufferSize % Private->Media.BlockSize) != 0) {
    return EFI_BAD_BUFFER_SIZE;
  }

  NumberOfBlocks = BufferSize / Private->Media.BlockSize;
  if ((Lba > Private->Media.LastBlock) ||
      ((UINT64)NumberOfBlocks > (Private->Media.LastBlock - Lba + 1)))
  {
    return EFI_INVALID_PARAMETER;
  }

  CopyMem (
    Buffer,
    Private->Image + (UINTN)MultU64x32 (Lba, Private->Media.BlockSize),
    BufferSize
    );

  return EFI_SUCCESS;
}

STATIC
EFI_STATUS
EFIAPI
IshtarRefindWriteBlocks (
  IN EFI_BLOCK_IO_PROTOCOL  *This,
  IN UINT32                 MediaId,
  IN EFI_LBA                Lba,
  IN UINTN                  BufferSize,
  IN VOID                   *Buffer
  )
{
  ISHTAR_REFIND_PRIVATE  *Private;
  UINTN                  NumberOfBlocks;

  Private = BASE_CR (This, ISHTAR_REFIND_PRIVATE, BlockIo);

  if (MediaId != Private->Media.MediaId) {
    return EFI_MEDIA_CHANGED;
  }

  if (Private->Media.ReadOnly) {
    return EFI_WRITE_PROTECTED;
  }

  if (BufferSize == 0) {
    return EFI_SUCCESS;
  }

  if (Buffer == NULL) {
    return EFI_INVALID_PARAMETER;
  }

  if ((BufferSize % Private->Media.BlockSize) != 0) {
    return EFI_BAD_BUFFER_SIZE;
  }

  NumberOfBlocks = BufferSize / Private->Media.BlockSize;
  if ((Lba > Private->Media.LastBlock) ||
      ((UINT64)NumberOfBlocks > (Private->Media.LastBlock - Lba + 1)))
  {
    return EFI_INVALID_PARAMETER;
  }

  CopyMem (
    Private->Image + (UINTN)MultU64x32 (Lba, Private->Media.BlockSize),
    Buffer,
    BufferSize
    );

  return EFI_SUCCESS;
}

STATIC
EFI_STATUS
EFIAPI
IshtarRefindFlushBlocks (
  IN EFI_BLOCK_IO_PROTOCOL  *This
  )
{
  return EFI_SUCCESS;
}

STATIC
EFI_STATUS
IshtarRefindRegisterBootOption (
  IN EFI_HANDLE  Handle
  )
{
  EFI_STATUS                    Status;
  EFI_DEVICE_PATH_PROTOCOL      *FilePath;
  EFI_BOOT_MANAGER_LOAD_OPTION  Option;
  EFI_BOOT_MANAGER_LOAD_OPTION  *Existing;
  UINTN                         ExistingCount;
  INTN                          Index;
  UINT16                        RefindOption;

  FilePath = FileDevicePath (Handle, L"\\EFI\\BOOT\\BOOTAA64.EFI");
  if (FilePath == NULL) {
    return EFI_OUT_OF_RESOURCES;
  }

  Status = EfiBootManagerInitializeLoadOption (
             &Option,
             LoadOptionNumberUnassigned,
             LoadOptionTypeBoot,
             LOAD_OPTION_ACTIVE,
             L"rEFInd",
             FilePath,
             NULL,
             0
             );
  FreePool (FilePath);
  if (EFI_ERROR (Status)) {
    return Status;
  }

  Existing      = NULL;
  ExistingCount = 0;
  Existing      = EfiBootManagerGetLoadOptions (&ExistingCount, LoadOptionTypeBoot);
  Index         = EfiBootManagerFindLoadOption (&Option, Existing, ExistingCount);
  if (Index == -1) {
    Status = EfiBootManagerAddLoadOptionVariable (&Option, 0);
    if (EFI_ERROR (Status)) {
      DEBUG ((DEBUG_ERROR, "%a: failed to add rEFInd boot option: %r\n", __FUNCTION__, Status));
    } else {
      DEBUG ((DEBUG_INFO, "%a: rEFInd is the first boot option\n", __FUNCTION__));
    }

    RefindOption = Option.OptionNumber;
  } else {
    Status       = EFI_SUCCESS;
    RefindOption = Existing[Index].OptionNumber;
    DEBUG ((DEBUG_INFO, "%a: rEFInd boot option already exists\n", __FUNCTION__));
  }

  if (!EFI_ERROR (Status)) {
    //
    // The key driver uses this to give rEFInd a horizontal key mapping and
    // the Mu boot manager menu its usual vertical mapping.
    //
    Status = gRT->SetVariable (
                    ISHTAR_REFIND_OPTION_VARIABLE,
                    &mIshtarRefindVariableGuid,
                    EFI_VARIABLE_BOOTSERVICE_ACCESS,
                    sizeof (RefindOption),
                    &RefindOption
                    );
    if (EFI_ERROR (Status)) {
      DEBUG ((DEBUG_WARN, "%a: failed to record rEFInd option %u: %r\n", __FUNCTION__, RefindOption, Status));
      Status = EFI_SUCCESS;
    }
  }

  if (Existing != NULL) {
    EfiBootManagerFreeLoadOptions (Existing, ExistingCount);
  }

  EfiBootManagerFreeLoadOption (&Option);
  return Status;
}

EFI_STATUS
EFIAPI
IshtarRefindDxeEntry (
  IN EFI_HANDLE        ImageHandle,
  IN EFI_SYSTEM_TABLE  *SystemTable
  )
{
  EFI_STATUS              Status;
  EFI_DEVICE_PATH_PROTOCOL *DevicePath;
  VENDOR_DEVICE_PATH      *VenHw;
  VOID                    *Section;
  UINTN                   SectionSize;

  Section     = NULL;
  SectionSize = 0;
  Status      = GetSectionFromAnyFv (
                  &mIshtarRefindDiskGuid,
                  EFI_SECTION_RAW,
                  0,
                  &Section,
                  &SectionSize
                  );
  if (EFI_ERROR (Status)) {
    DEBUG ((DEBUG_ERROR, "%a: rEFInd FAT image not found: %r\n", __FUNCTION__, Status));
    return Status;
  }

  if ((SectionSize == 0) || ((SectionSize % ISHTAR_REFIND_BLOCK_SIZE) != 0)) {
    DEBUG ((DEBUG_ERROR, "%a: invalid rEFInd FAT image size 0x%lx\n", __FUNCTION__, SectionSize));
    FreePool (Section);
    return EFI_BAD_BUFFER_SIZE;
  }

  ZeroMem (&mPrivate, sizeof (mPrivate));
  mPrivate.Image     = Section;
  mPrivate.ImageSize = SectionSize;

  DevicePath = AllocateZeroPool (sizeof (VENDOR_DEVICE_PATH) + sizeof (EFI_DEVICE_PATH_PROTOCOL));
  if (DevicePath == NULL) {
    FreePool (Section);
    return EFI_OUT_OF_RESOURCES;
  }

  VenHw = (VENDOR_DEVICE_PATH *)DevicePath;
  VenHw->Header.Type       = HARDWARE_DEVICE_PATH;
  VenHw->Header.SubType    = HW_VENDOR_DP;
  VenHw->Header.Length[0]  = (UINT8)sizeof (VENDOR_DEVICE_PATH);
  VenHw->Header.Length[1]  = (UINT8)(sizeof (VENDOR_DEVICE_PATH) >> 8);
  CopyGuid (&VenHw->Guid, &mIshtarRefindDiskGuid);
  SetDevicePathEndNode ((EFI_DEVICE_PATH_PROTOCOL *)((UINT8 *)DevicePath + sizeof (VENDOR_DEVICE_PATH)));

  mPrivate.Media.MediaId          = 0x49534652; // "ISFR"
  mPrivate.Media.RemovableMedia   = FALSE;
  mPrivate.Media.MediaPresent     = TRUE;
  mPrivate.Media.LogicalPartition = FALSE;
  mPrivate.Media.ReadOnly         = FALSE;
  mPrivate.Media.WriteCaching     = FALSE;
  mPrivate.Media.BlockSize        = ISHTAR_REFIND_BLOCK_SIZE;
  mPrivate.Media.IoAlign          = 0;
  mPrivate.Media.LastBlock        = DivU64x32 (SectionSize, ISHTAR_REFIND_BLOCK_SIZE) - 1;

  mPrivate.BlockIo.Revision = EFI_BLOCK_IO_PROTOCOL_REVISION;
  mPrivate.BlockIo.Media    = &mPrivate.Media;
  mPrivate.BlockIo.Reset    = IshtarRefindReset;
  mPrivate.BlockIo.ReadBlocks  = IshtarRefindReadBlocks;
  mPrivate.BlockIo.WriteBlocks = IshtarRefindWriteBlocks;
  mPrivate.BlockIo.FlushBlocks = IshtarRefindFlushBlocks;

  Status = gBS->InstallMultipleProtocolInterfaces (
                  &mPrivate.Handle,
                  &gEfiDevicePathProtocolGuid,
                  DevicePath,
                  &gEfiBlockIoProtocolGuid,
                  &mPrivate.BlockIo,
                  NULL
                  );
  if (EFI_ERROR (Status)) {
    DEBUG ((DEBUG_ERROR, "%a: failed to install RAM disk protocols: %r\n", __FUNCTION__, Status));
    FreePool (DevicePath);
    FreePool (Section);
    return Status;
  }

  DEBUG ((
    DEBUG_INFO,
    "%a: rEFInd FAT image 0x%lx bytes at 0x%lx\n",
    __FUNCTION__,
    SectionSize,
    (UINT64)(UINTN)Section
    ));

  Status = IshtarRefindRegisterBootOption (mPrivate.Handle);
  if (EFI_ERROR (Status)) {
    DEBUG ((DEBUG_WARN, "%a: rEFInd boot option not registered: %r\n", __FUNCTION__, Status));
  }

  return EFI_SUCCESS;
}
