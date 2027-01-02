; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; =============================================================
; BASIC command table of the microSD ROM, at 9000H (PV = 0). The system ROM
; finds it by its 55H mark. Tokens E2xx belong to this page.
;
; The system ROM can call with PU at any value, so both banks hold this table
; and the routines after it at the same addresses (9000H to 923FH). A stub
; selects the bank of its command and goes on there. Every function of this ROM
; comes back with bank 0.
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
        JMP     SINPUT                  ; +0D: INPUT #-15
        JMP     SPRINT                  ; +10: PRINT #-15
        .db     0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A,0x9A ; +13
        .dw     0xC4AF                  ; +1D: TRACE of the system ROM
        .db     0xFF
        .dw     0,0                     ; A B
        .dw     WORDSC+2                ; C: second letter of the first word
        .dw     WORDSD+2                ; D
        .dw     0,0,0,0,0,0,0,0,0,0     ; E to N
        .dw     WORDSO+2                ; O
        .dw     0,0,0,0,0,0,0,0,0,0,0   ; P to Z
WORDSC: .db     0x80+0x10+5
        .ascii  "CLOSE"
        .dw     0xE280,SCLOSE
WORDSD: .db     0x80+0x40+0x10+4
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
        .db     0x80+0x40+7
        .ascii  "DRECPOS"
        .dw     0xE285,SDRECP
        .db     0x80+0x40+6
        .ascii  "DSHOW$"
        .dw     0xE261,SDSHOW
        .db     0x80+0x20+5
        .ascii  "DSAVE"
        .dw     0xE286,SDSAVE
        .db     0x80+0x40+6
        .ascii  "DSTAT$"
        .dw     0xE251,SDSTAT
        .db     0x80+0x40+7
        .ascii  "DVERIFY"
        .dw     0xE287,SDVER
WORDSO: .db     0x80+0x40+0x10+4
        .ascii  "OPEN"
        .dw     0xE288,SOPEN
        .db     0x80+0x40+0x10          ; end of the letter and of the table
        .db     0xD0

; Commands and functions
        .macro  STUB    target          ; in bank 0
        RPU
        JMP     target
        .endm
        .macro  STUB1   number          ; in bank 1, by its place in B1TAB
        SPU
        JMP     B1TAB+3*number
        .endm
SDCMD:  STUB    CDCMD
SDCHN:  STUB    CDCHN
SDFRE:  STUB    FDFRE
SDIRS:  STUB    FDIR
SDIR:   STUB    CDIR
SDLOAD: STUB    CDLOAD
SDSAVE: STUB    CDSAVE
SDVER:  STUB    CDVER
SPWRON: STUB1   0
SCLOSE: STUB1   1
SOPEN:  STUB1   2
SDRECP: STUB1   3
SDSHOW: STUB1   4
SINPUT: STUB1   5
SPRINT: STUB1   6
SDSTAT: STUB1   7
XSAVEV: STUB1   8                       ; DSAVE V, from bank 0
XLOADV: STUB1   9                       ; DLOAD V and DVERIFY V
GPWRON: STUB    PWRON0                  ; the jumps from bank 1
GRETST: STUB    RETSTR
GFAIL:  STUB    FAIL
GRTN:   RPU                             ; end of a function of bank 1
        RTN

; Bank 1 calls a routine of bank 0. Keeps A and the flags of the routine.
        .macro  GATE    target
        RPU
        SJP     target
        SPU
        RTN
        .endm
GMOUNT: GATE    MOUNTF
GFOPEN: GATE    FOPENV
GFCLOS: GATE    FCLOSE
GFNEW:  GATE    FNEWV
GFWCLO: GATE    FWCLOS
GFWABR: GATE    FWABRT
GWRBLK: GATE    WRBLK
GRDBLK: GATE    RDBLKV
GHDRTX: GATE    HDRTXT
GPARSE: GATE    PARSE
GDOCMD: GATE    DOCMD
GERRNM: GATE    ERRNUM
GFATPT: GATE    FATPTR
GALLOC: GATE    ALLOC
GSECLB: GATE    SECLBA
GSDRD:  GATE    SDREAD
GSDGET: GATE    SDGET
GSDWR:  GATE    SDWRIT
GSYNCF: GATE    SYNCF
GDIRLD: GATE    DIRLD
GFSUPD: GATE    FSUPD

; Bank 0 calls a routine of bank 1
        .macro  GATE1   number
        SPU
        SJP     B1TAB+3*number
        RPU
        RTN
        .endm
XCLSAL: GATE1   10
XISOPN: GATE1   11
XFLUSH: GATE1   12

; End of THROW: back to the bank that called ENTER
XTHROW: BII     #(VBNK),#1
        BZS     1$
        SPU
1$:     LDA     #(VERR)
        SEC
        RTN

; Expression to AR-X. A function in it can change the bank. C = 1: error UH
        .macro  VEXPR   where
        .db     0xDE
        .db     where-.-1
        .endm
XEXPR0: VEXPR   1$
        REC
        BCH     2$
1$:     SEC
2$:     RPU
        RTN
XEXPR1: SJP     XEXPR0
        SPU
        RTN

; Variable at Y for the kind in D461H: U = address, A. C = 1: error UH
XVAR58: .db     0xCE,0x58,1$-.-1
        REC
        BCH     2$
1$:     SEC
2$:     SPU
        RTN
XVARF1: .db     0xCE,0xF1,1$-.-1
        REC
        BCH     2$
1$:     SEC
2$:     SPU
        RTN
TABEND:
