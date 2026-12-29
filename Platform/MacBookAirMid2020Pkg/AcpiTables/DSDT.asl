/**
 * Copyright (c) 2023, amarioguy (AppleWOA authors).
 * 
 * Module Name:
 *     DSDT.asl
 * 
 * Abstract:
 *     Differentiated System Description Table. This source file implements the DSDT table
 *     for the MacBook Air (Mid 2020) platform.
 * 
 * Environment:
 *     UEFI firmware/runtime services.
 * 
 * License:
 *     SPDX-License-Identifier: BSD-2-Clause-Patent OR MIT
 * 
 **/
#include <IndustryStandard/Acpi65.h>

 DefinitionBlock("DSDT.aml", "DSDT", 0x02, "Apple", "J31x", 0x8103) {
    Scope(\_SB) {
        // Platform-wide _OSC: grant what the OS requests, notably CPPC (bit 5), CPPC
        // revision 2 (bit 6) and flexible CPPC register address spaces (bit 7) so FxPPM
        // uses the SystemMemory _CPC registers below.
        Method(_OSC, 4) {
            CreateDWordField(Arg3, 0x00, PCDW)
            If (Arg0 != ToUUID("0811b06e-4a27-44f9-8d60-3cbbc22e7b48")) {
                PCDW |= 0x04                          // unrecognized UUID
            }
            Return (Arg3)
        }

#ifdef J313_ANS_NATIVE_ACPI
        // Native wrapper only. EL2 must arm ownership before Windows entry.
        Name (ANSN, One)
#ifdef J313_ANS_DIRECT_ACPI
        Include ("J313AppleAnsDirect.asl.inc")
#else
        Include ("J313AppleAns.asl.inc")
#endif
#endif

        // Generated from config/j313-apple-input.json.  Keep the firmware,
        // hypervisor, and Windows driver resource contracts byte-for-byte in
        // sync; never duplicate these machine-specific values in this DSDT.
        Include ("J313AppleInput.asl.inc")

#ifdef J313_KBD_BACKLIGHT_ACPI
        // Generated from public_windows config/j313-kbd-backlight.json
        // (tools/generate_kbd_backlight_contract.py): keyboard backlight PWM
        // window, PMGR FPWM1 _PS0/_PS3/PSTA/PSTH, KCFG machine contract.
        Include ("J313AppleKbdBacklight.asl.inc")
#endif

#ifdef J313_SMC_ACPI
        // Generated from public_windows config/j313-smc.json
        // (tools/generate_smc_contract.py): AppleSmc APPL0008, SMC mailbox RW + SRAM RO,
        // no interrupt (v1 polled); docs/drivers/power/PWR1_DESIGN.md.
        Include ("J313AppleSmc.asl.inc")
#endif

#ifdef J313_AUDIO_ACPI
        // Generated from public_windows config/j313-audio.json
        // (tools/generate_audio_contract.py): AppleAudio APPL0006, MCA/ADMAC/
        // NCO/codec-I2C/DART MMIO, ADMAC + codec-I2C vINTIDs 963/964, AMID machine id.
#ifdef J313_AUDIO_SPEAKER_ACPI
        // plus the left amplifier bus and the m1n1 SDZ guard page
        Include ("J313AppleAudioSpeakerPrereq.asl.inc")
#else
        Include ("J313AppleAudio.asl.inc")
#endif
#endif

        //
        // Cluster low power states. On T8101/T8103, there are only 2 clusters, the P and E core clusters,
        // so should be easier to track
        //
        Name (CLPI, Package() {
            0, // Version
            0, // Level Index
            1, // Count
            Package() { // Power Gating state for Cluster
            1, // Min residency (uS)
            1, // Wake latency (uS)
            1, // Flags
            1, // Arch Context Flags
            0, //Residency Counter Frequency
            0, // No Parent State
            0x00000000, // Integer Entry method (currently NULL, TODO actually add an entry method)
            ResourceTemplate() { // Null Residency Counter
                Register (SystemMemory, 0, 0, 0, 0)
            },
            ResourceTemplate() { // Null Usage Counter
                Register (SystemMemory, 0, 0, 0, 0)
            },
            "ClusterRetention"
            },
        })

        //
        // Per processor low power states.
        //
        Name(PLPI, Package() {
            0, // Version
            0, // Level Index
            2, // Count
            Package() { // WFI for CPU
            1, // Min residency (uS)
            1, // Wake latency (uS)
            1, // Flags
            0, // Arch Context Flags
            0, //Residency Counter Frequency
            0, // No parent state
            ResourceTemplate () {
                // Register Entry method
                Register (SystemMemory,
                0x00,               // Bit Width
                0x00,               // Bit Offset
                0x00,         // Address
                0x00,               // Access Size
                )
            },
            ResourceTemplate() { // Null Residency Counter
                Register (SystemMemory, 0, 0, 0, 0)
            },
            ResourceTemplate() { // Null Usage Counter
                Register (SystemMemory, 0, 0, 0, 0)
            },
            "WFI",
            },
            Package() { // Power Gating state for CPU
            1, // Min residency (uS)
            1, // Wake latency (uS)
            1, // Flags
            1, // Arch Context Flags
            0, //Residency Counter Frequency
            1, // Parent node can be in any state
            ResourceTemplate () {
                // Register Entry method
                Register (SystemMemory,
                0x00,               // Bit Width
                0x00,               // Bit Offset
                0x00000000,         // Address
                0x00,               // Access Size
                )
            },
            ResourceTemplate() { // Null Residency Counter
                Register (SystemMemory, 0, 0, 0, 0)
            },
            ResourceTemplate() { // Null Usage Counter
                Register (SystemMemory, 0, 0, 0, 0)
            },
            "CorePwrDn"
            },
        })

        Device(COM0) {
            Name(_HID, "APPL8900") // naming it APPL8900 since the Samsung based UART was used since the 8900
            Name(_UID, Zero)
            Name (_CRS, ResourceTemplate () {
                QWordMemory (
                ResourceProducer,     // ResourceUsage
                PosDecode,            // Decode
                MinFixed,             // IsMinFixed
                MaxFixed,             // IsMaxFixed
                NonCacheable,         // Cacheable
                ReadWrite,            // ReadAndWrite
                0x0000000000000000,   // AddressGranularity - GRA
                //
                // Literals on purpose. Trim.py does substitute the PCD here, but it emits
                // 0x235200000ULL - and iasl understands neither the ULL suffix nor the
                // parenthesised addition that produced the maximum, so the descriptor came
                // out with Min > Max (ASL error 6051). This file is T8103-specific anyway;
                // the value is PcdAppleUartBase from T810XFamilyPkg.dsc.inc.
                //
                0x0000000235200000,   // AddressMinimum - MIN
                0x0000000235200FFF,   // AddressMaximum - MAX
                0x0000000000000000,   // AddressTranslation - TRA
                0x0000000000001000    // RangeLength - LEN
                )
                Interrupt(ResourceConsumer, Level, ActiveHigh, Exclusive) { 1097 }            
            })
            Method (_STA) {
                Return (0xF)
            }
        }

        //
        // The Type-C port not occupied by the m1n1 proxy. AppleUsbTypeCBringupDxe
        // leaves this DWC3 instance in xHCI host mode and its DARTs in bypass, so
        // Windows can bind the inbox USBXHCI driver directly to the standard xHCI
        // register window. AIC 857 is usb-drd1's level-high interrupt on T8103.
        //
#ifdef J313_EXT_DISPLAY_ACPI
        // USB-C ports that Windows owns, and XTPO (port).
        Include ("ExtPorts.asl.inc")
#endif

        Device(XHC1) {
            // This DWC3 has no standard xHCI debug capability.  PNP0D10 selects the
            // DebuggerSafe install path and, with KD active, Windows preserves a
            // debugger-owned controller instead of creating the normal xHCI rings.
            // PNP0D15 selects the inbox no-standard-debug path used by the other M1 boards.
            Name(_HID, EISAID("PNP0D15"))
            Name(_UID, One)
            Name(_CCA, One)
            Name(_CRS, ResourceTemplate() {
                QWordMemory(
                    ResourceConsumer, PosDecode, MinFixed, MaxFixed, NonCacheable, ReadWrite,
                    0x0000000000000000, // Granularity
                    0x0000000502280000, // Min - usb-drd1 / xHCI
                    0x000000050237FFFF, // Max
                    0x0000000000000000, // Translation
                    0x0000000000100000  // Length (1 MB)
                )
                Interrupt(ResourceConsumer, Level, ActiveHigh, Exclusive) { 857 }
            })
#ifdef J313_EXT_DISPLAY_ACPI
            // Windows owns the port: m1n1 has not set up its DARTs, and USB1 has these registers.
            Method(_STA) { If (XTPO (One)) { Return(Zero) } Return(0xF) }
#else
            Method(_STA) { Return(0xF) }
#endif
        }

        //
        // Emulated PCIe root bridge (host: m1n1 hv_pci.c). ECAM is described by MCFG; this
        // node gives the OS the bus range, the MMIO window downstream BARs live in, and INTx
        // routing. Bare hex literals only (Trim.py/iasl PCD caveat, see COM0 above).
        //
        Device(PCI0) {
            Name(_HID, EISAID("PNP0A08"))   // PCIe host bridge
            Name(_CID, EISAID("PNP0A03"))   // ...also a legacy PCI host bridge
            Name(_SEG, Zero)
            Name(_BBN, Zero)
            Name(_CCA, One)                 // DMA is cache-coherent (guest RAM is coherent)
            Name(_UID, Zero)

            Name(_CRS, ResourceTemplate() {
                WordBusNumber(
                    ResourceProducer, MinFixed, MaxFixed, PosDecode,
                    0x0000,             // Granularity
                    0x0000,             // Min bus
                    0x0000,             // Max bus (single bus, 1 MB ECAM)
                    0x0000,             // Translation
                    0x0001              // Length (1 bus)
                )
                // MMIO window downstream BAR0 is assigned from (== PcdPciMmio64Base/Size).
                QWordMemory(
                    ResourceProducer, PosDecode, MinFixed, MaxFixed, NonCacheable, ReadWrite,
                    0x0000000000000000, // Granularity
                    0x0000000400000000, // Min
                    0x000000041FFFFFFF, // Max
                    0x0000000000000000, // Translation
                    0x0000000020000000  // Length (512 MB)
                )
            })

            // INTx routing: device 0 INTA -> GSIV 64. A small vSPI that m1n1 injects DIRECTLY
            // into the vGIC (write a Group-1 LR + update_vi, same as the timer PPIs) with level
            // semantics tied to "unread CQ entries" - no AIC software line, so no AIC<->vGIC
            // namespace mixing. Level/ActiveLow is the INTx default for a GSIV _PRT entry.
            Name(_PRT, Package() {
                Package() { 0x0000FFFF, 0, Zero, 64 }   // dev0 INTA -> GSIV 64 (vSPI, direct inject)
            })

            // _OSC: hard NT requirement for a PNP0A08 root. Without it acpi.sys treats the
            // bridge as incomplete and never brings the segment up (MCFG present, ECAM never
            // read). Grant everything the OS asks for (no masking of CDW3).
            Method(_OSC, 4) {
                CreateDWordField(Arg3, 0x00, CDW1)   // status
                CreateDWordField(Arg3, 0x08, CDW3)   // control (left as requested)
                If (Arg0 == ToUUID("33db4d5b-1ff7-401c-9657-7441c03dd766")) {
                    // PCI Host Bridge UUID: grant all - CDW3 unchanged
                } Else {
                    CDW1 |= 0x04                      // unrecognized UUID
                }
                Return (Arg3)
            }

            Method(_STA) { Return(0xF) }
        }

        //
        // PCI Firmware Spec: the ECAM range from MCFG must be claimed as a motherboard
        // resource (PNP0C02) or pci.sys may ignore MCFG entirely - same silent symptom as a
        // missing _OSC. Reserve the 1 MB ECAM window at 0x690000000.
        //
        Device(RES0) {
            Name(_HID, EisaId("PNP0C02"))
            Name(_CRS, ResourceTemplate() {
                QWordMemory(
                    ResourceConsumer, PosDecode, MinFixed, MaxFixed, NonCacheable, ReadWrite,
                    0x0000000000000000, // Granularity
                    0x0000000690000000, // Min - ECAM base
                    0x00000006900FFFFF, // Max - ECAM base + 1 MB - 1
                    0x0000000000000000, // Translation
                    0x0000000000100000  // Length (1 MB)
                )
            })
            Method(_STA) { Return(0xF) }
        }

        //
        // T8101/T8103 *only* have 1 CPU die, ever, so everything in this node will comprise
        // most of the SoC.
        //
        Device(SOC) {
            Name(_HID, "ACPI0010") // all "processor containers" must have this HID
            Name(_UID, Zero) // unique identifier of the container

            //
            // E-core cluster, typically bootstrap core is here
            //
            Device(CLU0) {
                Name(_HID, "ACPI0010") // all "processor containers" must have this HID
                Name(_UID, 0x1) // unique identifier of the container

                Device(CPU0) {
                    Name(_HID, "ACPI0007")
                    Name(_UID, 0)
                    // ACPI CPPC (m1n1 hv_cppc.c: trapped page 0x300040000, counters 0x300044000); performance = capacity scale (MHz x 714/1024, P cluster = reference); frequencies in MHz.
                    Name(_CPC, Package() {
                        23,          // NumEntries
                        3,           // Revision
                        1439,        // Highest Performance
                        1439,        // Nominal Performance
                        418,         // Lowest Nonlinear Performance
                        418,         // Lowest Performance
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Guaranteed Performance Register
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040000, 3) }, // Desired Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Minimum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Maximum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Performance Reduction Tolerance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Time Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Counter Wraparound Time (null register; FxPPM accepts only a Buffer here)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044000, 4) }, // Reference Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044008, 4) }, // Delivered Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040018, 3) }, // Performance Limited Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // CPPC Enable Register
                        0,           // Autonomous Selection Enable
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Autonomous Activity Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Energy Performance Preference Register
                        1439,        // Reference Performance
                        600,         // Lowest Frequency (MHz)
                        2064         // Nominal Frequency (MHz)
                    })
                    // One P-state per cluster; the HV coordinates (max over the cluster).
                    Name(_PSD, Package() { Package() { 5, 0, 0, 0xFE, 4 } })
                    // Method (_LPI, 0, NotSerialized) {
                    // return(PLPI)
                    // }
                    Method (_STA) {
                        Return (0xF)
                    }
                }

                Device(CPU1) {
                    Name(_HID, "ACPI0007")
                    Name(_UID, 1)
                    // ACPI CPPC (m1n1 hv_cppc.c: trapped page 0x300040000, counters 0x300044000); performance = capacity scale (MHz x 714/1024, P cluster = reference); frequencies in MHz.
                    Name(_CPC, Package() {
                        23,          // NumEntries
                        3,           // Revision
                        1439,        // Highest Performance
                        1439,        // Nominal Performance
                        418,         // Lowest Nonlinear Performance
                        418,         // Lowest Performance
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Guaranteed Performance Register
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040040, 3) }, // Desired Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Minimum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Maximum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Performance Reduction Tolerance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Time Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Counter Wraparound Time (null register; FxPPM accepts only a Buffer here)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044010, 4) }, // Reference Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044018, 4) }, // Delivered Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040058, 3) }, // Performance Limited Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // CPPC Enable Register
                        0,           // Autonomous Selection Enable
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Autonomous Activity Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Energy Performance Preference Register
                        1439,        // Reference Performance
                        600,         // Lowest Frequency (MHz)
                        2064         // Nominal Frequency (MHz)
                    })
                    // One P-state per cluster; the HV coordinates (max over the cluster).
                    Name(_PSD, Package() { Package() { 5, 0, 0, 0xFE, 4 } })
                    // Method (_LPI, 0, NotSerialized) {
                    // return(PLPI)
                    // }
                    Method (_STA) {
                        Return (0xF)
                    }
                }
                Device(CPU2) {
                    Name(_HID, "ACPI0007")
                    Name(_UID, 2)
                    // ACPI CPPC (m1n1 hv_cppc.c: trapped page 0x300040000, counters 0x300044000); performance = capacity scale (MHz x 714/1024, P cluster = reference); frequencies in MHz.
                    Name(_CPC, Package() {
                        23,          // NumEntries
                        3,           // Revision
                        1439,        // Highest Performance
                        1439,        // Nominal Performance
                        418,         // Lowest Nonlinear Performance
                        418,         // Lowest Performance
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Guaranteed Performance Register
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040080, 3) }, // Desired Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Minimum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Maximum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Performance Reduction Tolerance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Time Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Counter Wraparound Time (null register; FxPPM accepts only a Buffer here)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044020, 4) }, // Reference Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044028, 4) }, // Delivered Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040098, 3) }, // Performance Limited Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // CPPC Enable Register
                        0,           // Autonomous Selection Enable
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Autonomous Activity Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Energy Performance Preference Register
                        1439,        // Reference Performance
                        600,         // Lowest Frequency (MHz)
                        2064         // Nominal Frequency (MHz)
                    })
                    // One P-state per cluster; the HV coordinates (max over the cluster).
                    Name(_PSD, Package() { Package() { 5, 0, 0, 0xFE, 4 } })
                    // Method (_LPI, 0, NotSerialized) {
                    // return(PLPI)
                    // }
                    Method (_STA) {
                        Return (0xF)
                    }
                }
                Device(CPU3) {
                    Name(_HID, "ACPI0007")
                    Name(_UID, 3)
                    // ACPI CPPC (m1n1 hv_cppc.c: trapped page 0x300040000, counters 0x300044000); performance = capacity scale (MHz x 714/1024, P cluster = reference); frequencies in MHz.
                    Name(_CPC, Package() {
                        23,          // NumEntries
                        3,           // Revision
                        1439,        // Highest Performance
                        1439,        // Nominal Performance
                        418,         // Lowest Nonlinear Performance
                        418,         // Lowest Performance
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Guaranteed Performance Register
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x3000400C0, 3) }, // Desired Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Minimum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Maximum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Performance Reduction Tolerance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Time Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Counter Wraparound Time (null register; FxPPM accepts only a Buffer here)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044030, 4) }, // Reference Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044038, 4) }, // Delivered Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x3000400D8, 3) }, // Performance Limited Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // CPPC Enable Register
                        0,           // Autonomous Selection Enable
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Autonomous Activity Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Energy Performance Preference Register
                        1439,        // Reference Performance
                        600,         // Lowest Frequency (MHz)
                        2064         // Nominal Frequency (MHz)
                    })
                    // One P-state per cluster; the HV coordinates (max over the cluster).
                    Name(_PSD, Package() { Package() { 5, 0, 0, 0xFE, 4 } })
                    // Method (_LPI, 0, NotSerialized) {
                    // return(PLPI)
                    // }
                    Method (_STA) {
                        Return (0xF)
                    }
                }
            }

            //
            // P-core cluster.
            //
            Device(CLU1) {
                Name(_HID, "ACPI0010") // all "processor containers" must have this HID
                Name(_UID, 0x2) // unique identifier of the container
                Device(CPU4) {
                    Name(_HID, "ACPI0007")
                    Name(_UID, 4)
                    // ACPI CPPC (m1n1 hv_cppc.c: trapped page 0x300040000, counters 0x300044000); unit = MHz.
                    Name(_CPC, Package() {
                        23,          // NumEntries
                        3,           // Revision
                        2988,        // Highest Performance
                        2988,        // Nominal Performance
                        600,         // Lowest Nonlinear Performance
                        600,         // Lowest Performance
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Guaranteed Performance Register
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040100, 3) }, // Desired Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Minimum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Maximum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Performance Reduction Tolerance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Time Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Counter Wraparound Time (null register; FxPPM accepts only a Buffer here)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044040, 4) }, // Reference Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044048, 4) }, // Delivered Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040118, 3) }, // Performance Limited Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // CPPC Enable Register
                        0,           // Autonomous Selection Enable
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Autonomous Activity Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Energy Performance Preference Register
                        2988,        // Reference Performance
                        600,         // Lowest Frequency (MHz)
                        2988         // Nominal Frequency (MHz)
                    })
                    // One P-state per cluster; the HV coordinates (max over the cluster).
                    Name(_PSD, Package() { Package() { 5, 0, 1, 0xFE, 4 } })
                    // Method (_LPI, 0, NotSerialized) {
                    // return(PLPI)
                    // }
                    Method (_STA) {
                        Return (0xF)
                    }
                }

                Device(CPU5) {
                    Name(_HID, "ACPI0007")
                    Name(_UID, 5)
                    // ACPI CPPC (m1n1 hv_cppc.c: trapped page 0x300040000, counters 0x300044000); unit = MHz.
                    Name(_CPC, Package() {
                        23,          // NumEntries
                        3,           // Revision
                        2988,        // Highest Performance
                        2988,        // Nominal Performance
                        600,         // Lowest Nonlinear Performance
                        600,         // Lowest Performance
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Guaranteed Performance Register
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040140, 3) }, // Desired Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Minimum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Maximum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Performance Reduction Tolerance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Time Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Counter Wraparound Time (null register; FxPPM accepts only a Buffer here)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044050, 4) }, // Reference Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044058, 4) }, // Delivered Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040158, 3) }, // Performance Limited Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // CPPC Enable Register
                        0,           // Autonomous Selection Enable
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Autonomous Activity Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Energy Performance Preference Register
                        2988,        // Reference Performance
                        600,         // Lowest Frequency (MHz)
                        2988         // Nominal Frequency (MHz)
                    })
                    // One P-state per cluster; the HV coordinates (max over the cluster).
                    Name(_PSD, Package() { Package() { 5, 0, 1, 0xFE, 4 } })
                    // Method (_LPI, 0, NotSerialized) {
                    // return(PLPI)
                    // }
                    Method (_STA) {
                        Return (0xF)
                    }
                }
                Device(CPU6) {
                    Name(_HID, "ACPI0007")
                    Name(_UID, 6)
                    // ACPI CPPC (m1n1 hv_cppc.c: trapped page 0x300040000, counters 0x300044000); unit = MHz.
                    Name(_CPC, Package() {
                        23,          // NumEntries
                        3,           // Revision
                        2988,        // Highest Performance
                        2988,        // Nominal Performance
                        600,         // Lowest Nonlinear Performance
                        600,         // Lowest Performance
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Guaranteed Performance Register
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040180, 3) }, // Desired Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Minimum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Maximum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Performance Reduction Tolerance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Time Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Counter Wraparound Time (null register; FxPPM accepts only a Buffer here)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044060, 4) }, // Reference Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044068, 4) }, // Delivered Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x300040198, 3) }, // Performance Limited Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // CPPC Enable Register
                        0,           // Autonomous Selection Enable
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Autonomous Activity Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Energy Performance Preference Register
                        2988,        // Reference Performance
                        600,         // Lowest Frequency (MHz)
                        2988         // Nominal Frequency (MHz)
                    })
                    // One P-state per cluster; the HV coordinates (max over the cluster).
                    Name(_PSD, Package() { Package() { 5, 0, 1, 0xFE, 4 } })
                    // Method (_LPI, 0, NotSerialized) {
                    // return(PLPI)
                    // }
                    Method (_STA) {
                        Return (0xF)
                    }
                }
                Device(CPU7) {
                    Name(_HID, "ACPI0007")
                    Name(_UID, 7)
                    // ACPI CPPC (m1n1 hv_cppc.c: trapped page 0x300040000, counters 0x300044000); unit = MHz.
                    Name(_CPC, Package() {
                        23,          // NumEntries
                        3,           // Revision
                        2988,        // Highest Performance
                        2988,        // Nominal Performance
                        600,         // Lowest Nonlinear Performance
                        600,         // Lowest Performance
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Guaranteed Performance Register
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x3000401C0, 3) }, // Desired Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Minimum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Maximum Performance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Performance Reduction Tolerance Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Time Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Counter Wraparound Time (null register; FxPPM accepts only a Buffer here)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044070, 4) }, // Reference Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 64, 0, 0x300044078, 4) }, // Delivered Performance Counter (memory-backed, HV-refreshed 1 kHz)
                        ResourceTemplate() { Register(SystemMemory, 32, 0, 0x3000401D8, 3) }, // Performance Limited Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // CPPC Enable Register
                        0,           // Autonomous Selection Enable
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Autonomous Activity Window Register
                        ResourceTemplate() { Register(SystemMemory, 0, 0, 0, 0) }, // Energy Performance Preference Register
                        2988,        // Reference Performance
                        600,         // Lowest Frequency (MHz)
                        2988         // Nominal Frequency (MHz)
                    })
                    // One P-state per cluster; the HV coordinates (max over the cluster).
                    Name(_PSD, Package() { Package() { 5, 0, 1, 0xFE, 4 } })
                    // Method (_LPI, 0, NotSerialized) {
                    // return(PLPI)
                    // }
                    Method (_STA) {
                        Return (0xF)
                    }
                }
            }
        }
    }
 }
