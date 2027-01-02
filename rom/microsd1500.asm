; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; ROM of the microSD interface, bank 0 (PU = 0), 8000H-9FFFH (ME0, PV = 0).
; Bank 1 has the same entry points and table: tools/mkrom.py.
        .lh5801
        .include "config.inc"
        .include "limits.inc"
        .include "vars.inc"
        .area   CODE (ABS)
        .org    ROMORG
        .macro  ENTRY   target          ; 4 bytes
        RPU
        JMP     target
        .endm
; Entry points for machine code programs. The first byte must not be 55H.
        ENTRY   FMOUNT                  ; 8000
        ENTRY   FOPEN                   ; 8004
        ENTRY   FREAD                   ; 8008
        ENTRY   FCLOSE                  ; 800C
        ENTRY   FLIST                   ; 8010
        ENTRY   FNEXT                   ; 8014
        ENTRY   FNEW                    ; 8018
        ENTRY   FWRITE                  ; 801C
        ENTRY   FWCLOS                  ; 8020
        ENTRY   FWABRT                  ; 8024
        ENTRY   FDEL                    ; 8028
        ENTRY   FRENAM                  ; 802C
        .include "sdfat.asm"
        .include "sdcard.asm"
        .include "sdwrite.asm"
TEXEND:
        .org    TABLE
        .include "header.asm"
        .org    CODE2
        .include "text.asm"
        .include "basic.asm"
ROMEND:
