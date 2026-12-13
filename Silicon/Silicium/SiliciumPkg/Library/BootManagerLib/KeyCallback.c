/**
  Copyright (C) Microsoft Corporation. All rights reserved.
  SPDX-License-Identifier: BSD-2-Clause-Patent
**/

#include <Library/DebugLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/MemoryAllocationLib.h>
#include <Library/DevicePathLib.h>
#include <Library/UefiLib.h>

#include <Protocol/SimpleTextIn.h>

#include "BootManager.h"

//
// Ishtar has no vendor keypad controller: IshtarKeyInputDxe publishes the
// power/volume keys directly as SimpleTextIn.  Poll that protocol during the
// boot timeout instead of using a SimpleTextInEx key notification.
//
STATIC EFI_SIMPLE_TEXT_INPUT_PROTOCOL *mSimpleInProtocol  = NULL;
STATIC EFI_EVENT                       mPollTimer         = NULL;
STATIC BOOLEAN                         mEnterBootManager  = FALSE;

STATIC
VOID
EFIAPI
PollKey (
  IN EFI_EVENT  Event,
  IN VOID       *Context
  )
{
  EFI_INPUT_KEY Key;

  if (mSimpleInProtocol == NULL) {
    return;
  }

  while (!EFI_ERROR (mSimpleInProtocol->ReadKeyStroke (mSimpleInProtocol, &Key))) {
    if (Key.ScanCode == SCAN_UP) {
      mEnterBootManager = TRUE;
    }
  }
}

EFI_STATUS
SetupKeypad (IN EFI_DEVICE_PATH_PROTOCOL *DevicePath)
{
  EFI_STATUS  Status;
  EFI_HANDLE  StiHandle;
  EFI_HANDLE *KeypadBuffer;
  UINTN       KeypadCount;

  // Start vendor keypad controllers when the platform has them.
  Status = gBS->LocateHandleBuffer (ByProtocol, &gKeypadDeviceProtocolGuid, NULL, &KeypadCount, &KeypadBuffer);
  if (!EFI_ERROR (Status)) {
    for (UINTN i = 0; i < KeypadCount; i++) {
      gBS->ConnectController (KeypadBuffer[i], NULL, NULL, TRUE);
    }

    FreePool (KeypadBuffer);
  }

  // Locate the SimpleTextIn handle named by the console keypad device path.
  Status = gBS->LocateDevicePath (&gEfiSimpleTextInputProtocolGuid, &DevicePath, &StiHandle);
  if (EFI_ERROR (Status)) {
    DEBUG ((EFI_D_ERROR, "%a: Failed to Locate STI Device Path! Status = %r\n", __FUNCTION__, Status));
    return Status;
  }

  // Get STI Protocol from Handle
  Status = gBS->HandleProtocol (StiHandle, &gEfiSimpleTextInputProtocolGuid, (VOID **)&mSimpleInProtocol);
  if (EFI_ERROR (Status)) {
    DEBUG ((EFI_D_ERROR, "%a: Failed to get STI Protocol from Handle! Status = %r\n", __FUNCTION__, Status));
    return Status;
  }

  // Reset STI Device
  Status = mSimpleInProtocol->Reset (mSimpleInProtocol, TRUE);
  if (EFI_ERROR (Status)) {
    DEBUG ((EFI_D_ERROR, "%a: Failed to Reset STI Device! Status = %r\n", __FUNCTION__, Status));
  }

  return EFI_SUCCESS;
}

EFI_STATUS
RegisterKeyCallback (IN EFI_DEVICE_PATH_PROTOCOL *DevicePath)
{
  EFI_STATUS Status;

  // Setup Keypad
  Status = SetupKeypad (DevicePath);
  if (EFI_ERROR (Status)) {
    return Status;
  }

  // Poll Volume Up while BDS waits for the boot timeout
  Status = gBS->CreateEvent (EVT_TIMER | EVT_NOTIFY_SIGNAL, TPL_CALLBACK, PollKey, NULL, &mPollTimer);
  if (EFI_ERROR (Status)) {
    DEBUG ((EFI_D_ERROR, "%a: Failed to create key poll timer! Status = %r\n", __FUNCTION__, Status));
    mSimpleInProtocol = NULL;
    return Status;
  }

  Status = gBS->SetTimer (mPollTimer, TimerPeriodic, EFI_TIMER_PERIOD_MILLISECONDS (20));
  if (EFI_ERROR (Status)) {
    gBS->CloseEvent (mPollTimer);
    mPollTimer        = NULL;
    mSimpleInProtocol = NULL;
    return Status;
  }

  return EFI_SUCCESS;
}

VOID
UnregisterKeyCallback ()
{
  if (mPollTimer != NULL) {
    gBS->SetTimer (mPollTimer, TimerCancel, 0);
    gBS->CloseEvent (mPollTimer);
    mPollTimer = NULL;
  }

  mSimpleInProtocol = NULL;
}

BOOLEAN
EnterBootManager ()
{
  // Pass Boot Manager Flag
  return mEnterBootManager;
}
