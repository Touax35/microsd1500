; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; =============================================================
; File names and text lines, part of basic.asm. A file of its own because it
; fits in the space before the command table.
; =============================================================

; Name of UL characters at X to 11 characters at Y. C = 1: bad name, A = code
PARSE:  LDI     A,#0
        STA     #(VPART2)
        LDA     UL
        PSH     A
        PSH     Y
        LDI     UL,#10
        LDI     A,#0x20
1$:     SINM    Y
        LOP     .+2-1$
        POP     Y
        POP     A
        STA     UL
        LDI     UH,#8                   ; room in this part
2$:     DEC     UL
        BCR     8$
        LIN     X
        CPI     A,#0x2E
        BZS     5$
        SJP     CHKCHR
        BCS     9$
        CPI     A,#0x2A
        BZS     4$
        CPI     UH,#0
        BZS     9$
        SINM    Y
        DEC     UH
        BCH     2$
4$:     ORI     #(VPART2),#2
        SJP     FILLQ
        BCH     2$
5$:     LDA     #(VPART2)
        SHR
        BCS     9$
        CPI     UH,#8
        BZS     9$
        ORI     #(VPART2),#1
        LDA     UH
        ADR     Y
        LDI     UH,#3
        BCH     2$
8$:     LDA     #(VPART2)
        SHR
        BCS     10$
        CPI     UH,#8
        BZS     9$
        LDA     #(VPART2)                ; "BA*" means "BA*.*"
        BZS     10$
        LDI     UH,#3
        SJP     FILLQ
10$:    REC
        RTN
9$:     LDI     A,#ENAME
        STA     #(VSTAT)
        SEC
        RTN

; UH times ? to (Y)
FILLQ:  CPI     UH,#0
        BZS     1$
        LDI     A,#0x3F
        SINM    Y
        DEC     UH
        BCH     FILLQ
1$:     RTN

; Character A in upper case, C = 1 if a name cannot have it
CHKCHR: CPI     A,#0x61
        BCR     1$
        CPI     A,#0x7B
        BCS     1$
        ANI     A,#0xDF
1$:     CPI     A,#0x21
        BCR     8$
        CPI     A,#0x7F
        BCS     7$
        CPI     A,#0x2A
        BZS     2$
        CPI     A,#0x3F
        BZR     3$
2$:     PSH     A
        LDA     #(VWLD)
        SHR                             ; C = 1: allowed
        POP     A
        BCR     8$
        REC
        RTN
3$:     PSH     X
        PSH     U
        XP      TBADCH
        LDI     UL,#12
4$:     CPA     (X)
        BZS     5$
        INC     X
        LOP     .+2-4$
        POP     U
        POP     X
        REC
        RTN
5$:     POP     U
        POP     X
7$:     SEC
        RTN
8$:     SEC
        RTN
TBADCH: .db     0x22,0x2B,0x2C,0x2F,0x3A,0x3B,0x3C,0x3D,0x3E,0x5B,0x5C,0x5D,0x7C

; Name of 11 characters at X as NAME.EXT to (Y), both in ME1
FMTNAM: LDI     UL,#7
        SJP     3$
        LDA     #(X)
        CPI     A,#0x20
        BZS     4$
        LDI     A,#0x2E
        SINM    Y
        LDI     UL,#2
3$:     LINM    X
        CPI     A,#0x20
        BZS     5$
        SINM    Y
5$:     LOP     .+2-3$
4$:     RTN

; Copy UL + 1 bytes from X to Y, both in ME1
COPY:   LDA     #(X)
        STA     #(Y)
        INC     X
        INC     Y
        LOP     .+2-COPY
        RTN

; LINE = 32 spaces
CLRLIN: XP      LINE
        LDI     UL,#31
        LDI     A,#0x20
1$:     SINM    X
        LOP     .+2-1$
        RTN

; LINE to OLINE in ME0, where the system ROM can show it
LINOUT: XP      LINE
        YP      OLINE
        LDI     UL,#31
1$:     LINM    X
        SIN     Y
        LOP     .+2-1$
        RTN

; X = LINE, A = its length without the spaces at the end
LINLEN: XP      LINE+31
        LDI     UL,#32
1$:     LDEM    X
        CPI     A,#0x20
        BZR     2$
        DEC     UL
        BZR     1$
2$:     XP      LINE
        LDA     UL
        RTN

; LINE = size in blocks of 256 bytes and name of the file in VENT
ENTLIN: SJP     CLRLIN
        XP      VSIZE
        YP      VNUM
        LDI     UL,#3
        SJP     COPY
        LDI     A,#255                  ; round up
        XP      VNUM+3
        SJP     ADDA32
        XP      VNUM+2                  ; / 256
        YP      VNUM+3
        LDI     UL,#2
1$:     LDA     #(X)
        STA     #(Y)
        DEC     X
        DEC     Y
        LOP     .+2-1$
        LDI     A,#0
        STA     #(VNUM)
        SJP     NUMTXT
        XP      NUMT+5
        YP      LINE
        LDI     UL,#4
        SJP     COPY
        XP      VENT
        YP      LINE+6
        BCH     FMTNAM

; NUMT = VNUM in decimal, 10 characters. VNUM is lost.
NUMTXT: SJP     TOBCD
        YP      NUMT
        BCH     PUTNUM

; VBCD = VNUM in decimal, 10 digits. VNUM is lost.
TOBCD:  XP      VBCD
        LDI     UL,#4
        LDI     A,#0
1$:     SINM    X
        LOP     .+2-1$
        LDI     UH,#32
2$:     XP      VNUM+3
        SJP     SHL32                   ; C = next bit
        XP      VBCD+4
        LDI     UL,#4
3$:     LDA     #(X)
        DCA     #(X)
        SDEM    X
        LOP     .+2-3$
        DEC     UH
        BZR     2$
        RTN

; VBCD to (Y) as 10 characters without leading zeros
PUTNUM: XP      VBCD
        LDI     UL,#4
        LDI     UH,#0x20                ; leading: space
1$:     LDA     #(X)
        AEX
        SJP     3$
        CPI     UL,#0                   ; the last digit always shows
        BZR     2$
        LDI     UH,#0x30
2$:     LINM    X
        SJP     3$
        LOP     .+2-1$
        RTN
3$:     ANI     A,#0x0F
        BZS     4$
        LDI     UH,#0x30
        ORI     A,#0x30
        SINM    Y
        RTN
4$:     LDA     UH
        SINM    Y
        RTN

; X = the folder entry of the volume label
FLABEL: SJP     ENTER
        SJP     DIRINI
        LDI     A,#0
        STA     #(VSKIP)
1$:     SJP     NXTENT
        BCR     2$
        LDI     A,#EEOF
        RTN
2$:     LDA     #(VENT+11)
        ANI     A,#0x3F
        CPI     A,#0x08
        BZR     1$
        SJP     SDEND
        XP      VENT
        REC
        RTN
