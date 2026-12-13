/** @file
  Shared identifiers between IshtarRefindDxe and IshtarKeyInputDxe.

  IshtarRefindDxe records the Boot#### number of the rEFInd option so the
  key driver can give rEFInd a horizontal key mapping while leaving the Mu
  boot manager menu on its usual up/down mapping.

  SPDX-License-Identifier: BSD-2-Clause-Patent
**/

#ifndef ISHTAR_REFIND_H_
#define ISHTAR_REFIND_H_

#define ISHTAR_REFIND_VARIABLE_GUID \
  { 0x7E2D4B9A, 0x5C31, 0x4F6E, { 0xA8, 0x2B, 0x91, 0x64, 0xD3, 0x0F, 0x7C, 0x55 } }

#define ISHTAR_REFIND_OPTION_VARIABLE  L"IshtarRefindOption"

#endif
