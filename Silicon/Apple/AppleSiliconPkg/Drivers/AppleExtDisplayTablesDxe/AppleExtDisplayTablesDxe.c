/** @file
  Installs the tables for the USB-C ports and display pipes that Windows owns.

  The hypervisor's owner mark (EXT_MARK_OFFSET in the emulated UART page) says which these
  are; without it nothing is installed.  If a pipe is not as expected, its tables are left out
  and the port keeps its own; if the port is not, nothing is installed.  The panel and all other
  devices work as always.  The byte work is shared, host-tested code (ExtTables/).

  SPDX-License-Identifier: BSD-2-Clause-Patent OR MIT
**/

#include <PiDxe.h>
#include <Protocol/AcpiTable.h>
#include <Library/DebugLib.h>
#include <Library/IoLib.h>
#include <Library/MemoryAllocationLib.h>
#include <Library/PcdLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiLib.h>

#include "ExtTables/ext_publish.h"

/* Upper limit for the tree; its own counts say where it ends. */
#define ADT_LIMIT  SIZE_1MB

STATIC
uint32_t
ReadWord (
  void      *Context,
  uint64_t  Address
  )
{
  return MmioRead32 ((UINTN)Address);
}

STATIC
int
InstallTable (
  void           *Context,
  const uint8_t  *Table,
  size_t         Length,
  size_t         *Key
  )
{
  EFI_ACPI_TABLE_PROTOCOL  *AcpiTable = Context;
  UINTN                    TableKey   = 0;
  EFI_STATUS               Status;

  Status = AcpiTable->InstallAcpiTable (AcpiTable, (VOID *)Table, Length, &TableKey);
  DEBUG ((DEBUG_ERROR, "EXT: table %.4a, %u bytes: %r\n", (CONST CHAR8 *)Table, (UINT32)Length, Status));
  *Key = TableKey;
  return EFI_ERROR (Status) ? 1 : 0;
}

STATIC
int
RemoveTable (
  void    *Context,
  size_t  Key
  )
{
  EFI_ACPI_TABLE_PROTOCOL  *AcpiTable = Context;

  return EFI_ERROR (AcpiTable->UninstallAcpiTable (AcpiTable, Key)) ? 1 : 0;
}

STATIC
VOID
EFIAPI
ExtDisplayOnReadyToBoot (
  IN EFI_EVENT  Event,
  IN VOID       *Context
  )
{
  EFI_ACPI_TABLE_PROTOCOL  *AcpiTable;
  EXT_PUBLISHED            Result;
  EXT_STATUS               Why;
  EXT_INPUT                Input;
  EXT_ACPI                 Acpi;
  uint8_t                  *Room;

  gBS->CloseEvent (Event);

  Input.Mark = MmioRead32 ((UINTN)FixedPcdGet64 (PcdAppleUartBase) + EXT_MARK_OFFSET);
  DEBUG ((DEBUG_ERROR, "EXT: owner mark %08x\n", Input.Mark));
  if (!EXT_MARK_VALID (Input.Mark)) {
    return;
  }

  if (EFI_ERROR (gBS->LocateProtocol (&gEfiAcpiTableProtocolGuid, NULL, (VOID **)&AcpiTable))) {
    DEBUG ((DEBUG_ERROR, "EXT: no ACPI table protocol\n"));
    return;
  }

  Room = AllocatePool (EXT_TABLE_ROOM);
  if (Room == NULL) {
    DEBUG ((DEBUG_ERROR, "EXT: no memory\n"));
    return;
  }

  Input.Tree        = (const uint8_t *)(UINTN)FixedPcdGet64 (PcdAdtPointer);
  Input.TreeSize    = ADT_LIMIT;
  Input.LowGuest    = FixedPcdGet64 (PcdLowMemoryWindowBase);
  Input.LowPhysical = FixedPcdGet64 (PcdLowMemoryWindowBackingBase);
  Input.LowSize     = FixedPcdGet32 (PcdLowMemoryWindowSize);
  Input.Read32      = ReadWord;
  Input.Context     = NULL;
  Acpi.Install      = InstallTable;
  Acpi.Remove       = RemoveTable;
  Acpi.Context      = AcpiTable;

  Result = ExtPublish (&Input, &Acpi, Room, &Why);
  DEBUG ((DEBUG_ERROR, "EXT: result %d, reason %d\n", (INT32)Result, (INT32)Why));
  FreePool (Room);
}

EFI_STATUS
EFIAPI
AppleExtDisplayTablesDxeEntry (
  IN EFI_HANDLE        ImageHandle,
  IN EFI_SYSTEM_TABLE  *SystemTable
  )
{
  EFI_EVENT  Event;

  //
  // The order among the ReadyToBoot callbacks does not matter: this one uses nothing that
  // another one makes, and the operating system's loader reads the tables after all of them.
  //
  return EfiCreateEventReadyToBootEx (TPL_CALLBACK, ExtDisplayOnReadyToBoot, NULL, &Event);
}
