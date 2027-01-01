; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; =============================================================
; BASIC command table of the microSD ROM, at 9000H (PV = 0). The system ROM
; finds it by its 55H mark. Tokens E2xx belong to this page.
;
; The system ROM can call with PU at any value, so both banks hold this table
; and the stubs after it at the same addresses. A stub selects bank 0 (RPU)
; and goes on in that bank.
; =============================================================

; Word NAME, token, routine. "first" is 0x10 for the first word of a letter.
; "attr" goes into the head of the NEXT word: 0x40 = typed and in programs,
; 0x20 = in programs only for a command; for a function 0x40 = no argument,
; 0x20 = one argument.
        .db     0x55
        .db     15                      ; device number
        .ascii  "DISK"
        .db     0x0D,0x0D,0x0D,0x0D
        JMP     SPWRON                  ; +0A: power-on and ALL RESET
        LDI     UH,#0x1B                ; +0D: INPUT #-15: ERROR 27
        .db     0xE0
        BCH     .-3                     ; +10: PRINT #-15: the same
        .db     0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A
        .dw     0xC4AF                  ; +1D: TRACE of the system ROM
        .db     0xFF
        .dw     0,0,0                   ; A B C
        .dw     WORDS+2                 ; D: second letter of the first word
        .dw     0,0,0,0,0,0,0,0,0,0,0   ; E to O
        .dw     0,0,0,0,0,0,0,0,0,0,0   ; P to Z
WORDS:  .db     0x80+0x10+4
        .ascii  "DCMD"
        .dw     0xE281,SDCMD
        .db     0x80+0x40+6
        .ascii  "DCHAIN"
        .dw     0xE282,SDCHN
        .db     0x80+0x20+4
        .ascii  "DFRE"
        .dw     0xE250,SDFRE
        .db     0x80+0x40+4
        .ascii  "DIR$"
        .dw     0xE260,SDIRS
        .db     0x80+0x20+3
        .ascii  "DIR"
        .dw     0xE283,SDIR
        .db     0x80+0x40+5
        .ascii  "DLOAD"
        .dw     0xE284,SDLOAD
        .db     0x80+0x40+5
        .ascii  "DSAVE"
        .dw     0xE286,SDSAVE
        .db     0x80+0x40+6
        .ascii  "DSTAT$"
        .dw     0xE251,SDSTAT
        .db     0x80+0x40+7
        .ascii  "DVERIFY"
        .dw     0xE287,SDVER
        .db     0x80+0x40+0x10          ; end of the letter and of the table
        .db     0xD0

; Stubs
        .macro  STUB    target
        RPU
        JMP     target
        .endm
SPWRON: STUB    PWRON
SDCMD:  STUB    CDCMD
SDCHN:  STUB    CDCHN
SDFRE:  STUB    FDFRE
SDIRS:  STUB    FDIR
SDIR:   STUB    CDIR
SDLOAD: STUB    CDLOAD
SDSAVE: STUB    CDSAVE
SDSTAT: STUB    FDSTAT
SDVER:  STUB    CDVER
TABEND:
