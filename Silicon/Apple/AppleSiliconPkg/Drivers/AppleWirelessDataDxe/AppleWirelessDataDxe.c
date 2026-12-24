/** @file
  The Wi-Fi data of this machine's ADT, published in ACPI for \_SB.PCI1.RP00.WLAN.

  Address: the wireless SSDT (OEM table id "J313WPC1"), installed by AcpiPlatformDxe, carries
  an object XDSD whose local-mac-address holds six placeholder bytes (a multicast pattern).
  For a valid /chosen mac-address-wifi0 (6 bytes, unicast, non-zero) this driver writes it over
  the placeholders, renames XDSD to _DSD and replaces the installed table.  On any failure the
  table stays as installed: the device then has no _DSD at all.

  Calibration: /arm-io/wlan wifi-calibration-msf goes into its own data-only SSDT
  ("J313WCAL", method WLAN.WCAL).  That table refers to WLAN, so it is installed only
  after, and only if, the wireless SSDT is found installed.

  Both run at ReadyToBoot.  The byte work is shared, host-tested code
  (public_windows drivers/wifi-bt/mu-wireless).

  Privacy: neither value is printed; the debug output holds lengths and status codes only.

  SPDX-License-Identifier: BSD-2-Clause-Patent OR MIT
**/

#include <PiDxe.h>
#include <Protocol/AcpiTable.h>
#include <Protocol/AcpiSystemDescriptionTable.h>
#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>
#include <Library/DebugLib.h>
#include <Library/MemoryAllocationLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiLib.h>
#include <Library/AppleDTLib.h>
#include <Guid/EventGroup.h>
#include <IndustryStandard/Acpi.h>

#include "WlanAcpi/wlan_acpi_mac.c"
#include "WlanAcpi/wlan_acpi_cal.c"

STATIC CONST CHAR8  mOemTableId[8] = { 'J', '3', '1', '3', 'W', 'P', 'C', '1' };

/* The installed wireless SSDT, or NULL. */
STATIC
EFI_ACPI_SDT_HEADER *
FindWirelessSsdt (
  IN  EFI_ACPI_SDT_PROTOCOL  *Sdt,
  OUT UINTN                  *TableKey
  )
{
  EFI_ACPI_SDT_HEADER     *Header;
  EFI_ACPI_TABLE_VERSION  Version;
  UINTN                   Index;

  for (Index = 0; !EFI_ERROR (Sdt->GetAcpiTable (Index, &Header, &Version, TableKey)); Index++) {
    if ((Header->Signature == SIGNATURE_32 ('S', 'S', 'D', 'T')) &&
        (CompareMem (Header->OemTableId, mOemTableId, sizeof (mOemTableId)) == 0))
    {
      return Header;
    }
  }

  return NULL;
}

STATIC
CONST UINT8 *
WirelessAdtProp (
  IN  CONST CHAR8  *Node,
  IN  CONST CHAR8  *Name,
  OUT size_t       *Length
  )
{
  dt_node_t  *Dt = dt_get (Node);

  *Length = 0;
  return (Dt == NULL) ? NULL : dt_node_prop (Dt, Name, Length);
}

STATIC
VOID
PublishAddress (
  IN EFI_ACPI_SDT_PROTOCOL    *Sdt,
  IN EFI_ACPI_TABLE_PROTOCOL  *AcpiTable
  )
{
  EFI_ACPI_SDT_HEADER  *Header;
  UINTN                TableKey;
  UINTN                NewKey;
  UINT8                *Copy;
  UINT8                *Orig;
  UINTN                Length;
  size_t               MacLen;
  CONST UINT8          *Mac = WirelessAdtProp ("/chosen", "mac-address-wifi0", &MacLen);
  int                  Rc;
  EFI_STATUS           Status;

  DEBUG ((DEBUG_ERROR, "WLAN MAC present len %u\n", (UINT32)MacLen));
  if (!wlan_acpi_mac_valid (Mac, MacLen)) {
    DEBUG ((DEBUG_ERROR, "WLAN MAC absent or not a unicast address: no _DSD published\n"));
    return;
  }

  Header = FindWirelessSsdt (Sdt, &TableKey);
  if (Header == NULL) {
    DEBUG ((DEBUG_ERROR, "WLAN MAC: wireless SSDT not installed\n"));
    return;
  }

  /* Header points into the installed table, which UninstallAcpiTable frees: keep its length
     and a pristine copy (the wireless SSDT also carries PCI1 itself, so it must never be left
     uninstalled: on an install failure the original goes back). */
  Length = Header->Length;
  Copy   = AllocateCopyPool (Length, Header);
  Orig   = AllocateCopyPool (Length, Header);
  if ((Copy != NULL) && (Orig != NULL)) {
    Rc = wlan_acpi_mac_patch (Copy, Length, Mac, MacLen);
    DEBUG ((DEBUG_ERROR, "WLAN MAC: SSDT patch rc=%d\n", Rc));
    if (Rc == WLAN_ACPI_MAC_OK) {
      Status = AcpiTable->UninstallAcpiTable (AcpiTable, TableKey);
      if (!EFI_ERROR (Status)) {
        NewKey = 0;
        Status = AcpiTable->InstallAcpiTable (AcpiTable, Copy, Length, &NewKey);
        if (EFI_ERROR (Status)) {
          NewKey = 0;
          DEBUG ((
            DEBUG_ERROR,
            "WLAN MAC: install failed %r, original SSDT back: %r\n",
            Status,
            AcpiTable->InstallAcpiTable (AcpiTable, Orig, Length, &NewKey)
            ));
        }
      }

      DEBUG ((DEBUG_ERROR, "WLAN MAC: wireless SSDT replaced: %r\n", Status));
    }

    /* The copy held the address (InstallAcpiTable keeps its own copy): clear it. */
    ZeroMem (Copy, Length);
  }

  if (Copy != NULL) {
    FreePool (Copy);
  }

  if (Orig != NULL) {
    FreePool (Orig);
  }
}

STATIC
VOID
PublishCalibration (
  IN EFI_ACPI_SDT_PROTOCOL    *Sdt,
  IN EFI_ACPI_TABLE_PROTOCOL  *AcpiTable
  )
{
  size_t       CalLen;
  CONST UINT8  *Cal   = WirelessAdtProp ("/arm-io/wlan", "wifi-calibration-msf", &CalLen);
  UINTN        Length = (Cal == NULL) ? 0 : wlan_acpi_cal_table_len (CalLen);
  UINT8        *Table;
  UINTN        Key;
  EFI_STATUS   Status = EFI_NOT_FOUND;

  DEBUG ((DEBUG_ERROR, "WLAN cal present len %u table %u\n", (UINT32)CalLen, (UINT32)Length));
  if ((Length == 0) || (FindWirelessSsdt (Sdt, &Key) == NULL)) {
    return;
  }

  Table = AllocatePool (Length);
  if (Table == NULL) {
    return;
  }

  if (wlan_acpi_cal_build (Table, Length, Cal, CalLen) == 0) {
    Key    = 0;
    Status = AcpiTable->InstallAcpiTable (AcpiTable, Table, Length, &Key);
  }

  DEBUG ((DEBUG_ERROR, "WLAN cal: SSDT installed: %r\n", Status));
  ZeroMem (Table, Length);
  FreePool (Table);
}

STATIC
VOID
EFIAPI
WirelessOnReadyToBoot (
  IN EFI_EVENT  Event,
  IN VOID       *Context
  )
{
  EFI_ACPI_SDT_PROTOCOL    *Sdt;
  EFI_ACPI_TABLE_PROTOCOL  *AcpiTable;

  gBS->CloseEvent (Event);

  if (EFI_ERROR (gBS->LocateProtocol (&gEfiAcpiSdtProtocolGuid, NULL, (VOID **)&Sdt)) ||
      EFI_ERROR (gBS->LocateProtocol (&gEfiAcpiTableProtocolGuid, NULL, (VOID **)&AcpiTable)))
  {
    DEBUG ((DEBUG_ERROR, "WLAN: ACPI protocols missing\n"));
    return;
  }

  PublishAddress (Sdt, AcpiTable);
  PublishCalibration (Sdt, AcpiTable);
}

EFI_STATUS
EFIAPI
AppleWirelessDataDxeEntry (
  IN EFI_HANDLE        ImageHandle,
  IN EFI_SYSTEM_TABLE  *SystemTable
  )
{
  EFI_EVENT  Event;

  return EfiCreateEventReadyToBootEx (TPL_CALLBACK, WirelessOnReadyToBoot, NULL, &Event);
}
