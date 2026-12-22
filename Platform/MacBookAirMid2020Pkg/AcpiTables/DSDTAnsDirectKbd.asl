/** SPDX-License-Identifier: BSD-2-Clause-Patent OR MIT **/
/* ANS-DIRECT wrapper plus the keyboard backlight device (APPL0005). */
#define J313_ANS_NATIVE_ACPI 1
#define J313_ANS_DIRECT_ACPI 1
#define J313_KBD_BACKLIGHT_ACPI 1
#define J313_SMC_ACPI 1 /* MUSMC001 candidate: + AppleSmc APPL0008 */
#include "DSDT.asl"
