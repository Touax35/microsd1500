; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; Addresses of the interface: pc1500/devices/microsd1500/doc/SPECIFICATION.md
ROMORG  = 0x8000        ; ROM, ME0, PV = 0, two banks chosen by PU
TABLE   = ROMORG+0x1000 ; keyword table
CODE2   = ROMORG+0x1240 ; code after the table and the bank switch routines
B1TAB   = ROMORG+0x0030 ; bank 1: table of JMP to its routines
IO      = 0x9000        ; LH5810, ME1
BUF     = 0x9800        ; 512 bytes of RAM, ME1, even page: data sector
FBUF    = 0x9A00        ; 512 bytes of RAM, ME1, even page: FAT or folder sector
VARS    = 0x9C00        ; 512 bytes of RAM, ME1: variables
                        ; 9E00H: 512 bytes of RAM, ME1: the open files

; ME1 has no load or store with increment or decrement. These are LIN, SIN,
; LDE and SDE for the RAM of the interface. The flags are those of the load.
        .macro  LINM    r
        LDA     #(r)
        INC     r
        .endm
        .macro  SINM    r
        STA     #(r)
        INC     r
        .endm
        .macro  LDEM    r
        LDA     #(r)
        DEC     r
        .endm
        .macro  SDEM    r
        STA     #(r)
        DEC     r
        .endm
