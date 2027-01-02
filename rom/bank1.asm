; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; =============================================================
; ROM of the microSD interface, bank 1 (PU = 1): data files (OPEN, CLOSE,
; PRINT #-15, INPUT #-15, DRECPOS, DSHOW$), variables (DSAVE V, DLOAD V) and
; DSTAT$. tools/mkrom.py adds the entry points and the page of the keyword
; table, which are the same in both banks.
;
; The card and FAT32 routines are in bank 0. The G... routines of header.asm
; call them. common.inc, which tools/mkrom.py makes, has their addresses.
;
; FTAB holds ten open files. A statement copies its file to FCTX, works there
; and copies it back. BUF holds one sector of data for all files. It goes to
; the card when another sector is needed, at CLOSE, and before a command of
; bank 0 (MOUNTF). The FAT is written at the end of each statement. CLOSE
; writes the size and the first cluster to the folder entry.
; =============================================================
        .lh5801
        .include "config.inc"
        .include "limits.inc"
        .include "vars.inc"
        .include "common.inc"
        .area   CODE (ABS)
        .org    B1TAB
        JMP     PWRON1                  ; 0
        JMP     CCLOSE                  ; 1
        JMP     COPEN                   ; 2
        JMP     CRECP                   ; 3
        JMP     FSHOW                   ; 4
        JMP     CINPUT                  ; 5
        JMP     CPRINT                  ; 6
        JMP     FDSTAT                  ; 7
        JMP     CDSAVV                  ; 8
        JMP     CDLDV                   ; 9
        JMP     CLSALL                  ; 10
        JMP     ISOPEN                  ; 11
        JMP     FLUSH1                  ; 12

        .macro  EXPR    where           ; expression to AR-X, error in UH: branch
        SJP     XEXPR1
        BCS     where
        .endm
        .macro  SYSNOT                  ; Y back to the character in U
        .db     0xC6
        .endm

; Power-on. If the interface kept its RAM, the open files are closed first, so
; that the automatic power-off loses no data. Keeps X, where the system ROM
; searches for tables.
PWRON1: PSH     X
        XP      VMAG
        YP      TMAG
        LDI     UL,#3
1$:     LIN     Y
        CPA     #(X)
        BZR     2$
        INC     X
        LOP     .+2-1$
        LDA     #(IODDB)                ; the port was not reset
        CPI     A,#0xFF
        BZR     2$
        LDA     #(NOPN)
        BZS     2$
        SJP     CLSALL
2$:     XP      FTAB
        LDI     UL,#0xFF
        LDI     A,#0
3$:     SINM    X
        LOP     .+2-3$
4$:     SINM    X
        LOP     .+2-4$
        STA     #(NOPN)
        STA     #(VBNK)
        STA     #(VGEN)
        XP      VMAG
        YP      TMAG
        LDI     UL,#3
5$:     LIN     Y
        SINM    X
        LOP     .+2-5$
        POP     X
        JMP     GPWRON
TMAG:   .db     0x31,0x35,0xA9,0xC6

; =============================================================
; 32-bit values, as in sdfat.asm. X and Y point to the low (last) bytes.
; =============================================================
MOVE4:  LDI     UL,#3                   ; (X) = (Y)
1$:     LDEM    Y
        SDEM    X
        LOP     .+2-1$
        RTN
ZERO4:  LDI     UL,#3                   ; (X) = 0, A = 0
        LDI     A,#0
1$:     SDEM    X
        LOP     .+2-1$
        RTN
ADDA4:  REC                             ; (X) = (X) + A
        LDI     UL,#3
1$:     ADC     #(X)
        SDEM    X
        LDI     A,#0
        LOP     .+2-1$
        RTN
CMP4:   SEC                             ; C = 1 if (X) >= (Y)
        LDI     UL,#3
1$:     LDEM    X
        SBC     #(Y)
        DEC     Y
        LOP     .+2-1$
        RTN
SHL4:   REC                             ; (X) = 2 * (X)
        LDI     UL,#3
1$:     LDA     #(X)
        ROL
        SDEM    X
        LOP     .+2-1$
        RTN
SHR4:   REC                             ; (X) = (X) / 2, X = the high byte
        LDI     UL,#3
1$:     LDA     #(X)
        ROR
        SINM    X
        LOP     .+2-1$
        RTN
ISZ4:   LDEM    X                       ; Z = 1 if (X) = 0
        ORA     #(X)
        DEC     X
        ORA     #(X)
        DEC     X
        ORA     #(X)
        RTN
; Copy UL + 1 bytes from X to Y, both in ME1
COPYUP: LDA     #(X)
        STA     #(Y)
        INC     X
        INC     Y
        LOP     .+2-COPYUP
        RTN
CLRLN1: XP      LINE
        LDI     UL,#31
        LDI     A,#0x20
1$:     SINM    X
        LOP     .+2-1$
        RTN

; =============================================================
; Errors: as ENTER in sdfat.asm. An error in a routine of bank 0 comes back to
; the caller of the routine that called ENTER1, with C = 1 and the code in A.
; =============================================================
ENTER1: LDX     S
        INC     X
        INC     X
        LDA     XH
        STA     #(VSP)
        LDA     XL
        STA     #(VSP+1)
        LDI     A,#1
        STA     #(VBNK)
        RTN

; Damaged chain: the end of THROW, without closing anything
BADCHN: LDI     A,#ECHAIN
RAISE:  STA     #(VERR)
        LDA     #(VSP)
        STA     XH
        LDA     #(VSP+1)
        STA     XL
        STX     S
        LDA     #(VERR)
        SEC
        RTN

; =============================================================
; The table of open files
; =============================================================

; X = the entry of file VFNO
FADDR:  LDA     #(VFNO)
FADDRA: STA     UL
        SHL
        REC
        ADC     UL                      ; 48 * n = 16 * 3n
        AEX
        PSH     A
        ANI     A,#0xF0
        STA     XL
        POP     A
        ANI     A,#0x0F
        ORI     A,#>(FTAB)
        STA     XH
        RTN

LDCTX:  SJP     FADDR
        YP      FCTX
        LDI     A,#0
        STA     #(BRDY)
        BCH     CTXCPY
STCTX:  SJP     FADDR
        STX     Y
        XP      FCTX
CTXCPY: LDI     UL,#47
        BCH     COPYUP

; Start of a statement, A = 1 if it writes
BEGIN1: STA     #(VOP)
        LDA     #(VSTAT)
        STA     #(VSTO)
        LDI     A,#0
        STA     #(VSTAT)
        STA     #(VTCH)
        RTN

; File number at Y to VFNO
GETFNO: EXPR    ERRU1
        TOU     0x08, ERRU1
        CPI     UL,#FNUM
        BCS     RANGE1
        LDA     UL
        STA     #(VFNO)
        RTN
RANGE1: LDI     UH,#19
ERRU1:  .db     0xE0
SYNT1:  .db     0xE4

; The same, and the file to FCTX. ERROR 6 if it is not open. A = FFLG
GETF:   SJP     GETFNO
        PSH     Y
        SJP     LDCTX
        POP     Y
        LDI     UH,#6
        LDA     #(FFLG)
        BZS     ERRU1
        RTN

; May the statement use the file? C = 1: no, code in A
CHKFIL: LDA     #(FFLG)
        ANI     A,#0x40
        BZR     8$
        LDA     #(FGEN)
        CPA     #(VGEN)
        BZR     7$                      ; the card was started again
        LDA     #(VMNT)
        BZS     7$
        LDA     #(VOP)
        BZR     1$
        LDA     #(FFLG)                 ; read
        ANI     A,#0x05
        BZS     8$
        REC
        RTN
1$:     LDA     #(FFLG)
        ANI     A,#0x06
        BZS     8$
        LDA     #(FFLG)
        ANI     A,#0x20
        BZR     6$
        REC
        RTN
6$:     LDI     A,#EROFS
        SEC
        RTN
7$:     LDI     A,#ENOMNT
        SEC
        RTN
8$:     LDI     A,#ENOTOP
        SEC
        RTN

; Find a file whose folder entry is at VPOS in sector VLBA and that has one of
; the flags VMSK. C = 1: found
ISOPEN: LDI     A,#0x07
FINDOP: STA     #(VMSK)
        LDI     UH,#FNUM-1
1$:     LDA     UH
        SJP     FADDRA
        LDA     #(X)
        AND     #(VMSK)
        BZS     3$
        LDI     A,#FDOF-FCTX
        ADR     X
        YP      VPOS
        LDI     UL,#1
        SJP     4$
        BZR     3$
        YP      VLBA
        LDI     UL,#3
        SJP     4$
        BZR     3$
        SEC
        RTN
3$:     DEC     UH
        BCS     1$
        REC
        RTN
4$:     LINM    X
        CPA     #(Y)
        BZR     5$
        INC     Y
        LOP     .+2-4$
        LDI     A,#0
5$:     RTN

; =============================================================
; Bytes of the file in FCTX. ENTER1 must come first.
; =============================================================

; Write BUF if it is changed
FLBUF:  LDA     #(BFD)
        BZS     1$
        LDI     A,#0
        STA     #(BFD)
        STA     #(BFV)                  ; after an error BUF is not used again
        XP      VLBA+3
        YP      BLBA+3
        SJP     MOVE4
        LDI     A,#>(BUF)
        SJP     GSDWR
        LDI     A,#1
        STA     #(BFV)
1$:     RTN

FLUSH1: SJP     ENTER1
        SJP     FLBUF
        REC
        RTN

; Read the sector of FPOS to BUF. With VWR = 1 the chain can grow.
GETSEC: SJP     FLBUF
        XP      VCIX+3                  ; VCIX = FPOS / 512
        LDA     #(FPOS+2)
        SDEM    X
        LDA     #(FPOS+1)
        SDEM    X
        LDA     #(FPOS)
        SDEM    X
        LDI     A,#0
        STA     #(X)
        SJP     SHR4
        LDA     #(VSPC)
        DEC     A
        AND     #(VCIX+3)
        STA     #(VSECN)
        LDA     #(VSPC)
        STA     UH
1$:     LDA     UH
        SHR
        BZS     2$
        STA     UH
        XP      VCIX
        SJP     SHR4
        BCH     1$
2$:     XP      FCL1+3
        SJP     ISZ4
        BZR     3$
        XP      FCLC+3                  ; the first cluster of the file
        SJP     ZERO4
        SJP     NEWCL
        XP      FCL1+3
        YP      FCLC+3
        SJP     MOVE4
        BCH     4$
3$:     XP      FCLC+3
        SJP     ISZ4
        BZS     4$
        XP      VCIX+3
        YP      FCLI+3
        SJP     CMP4
        BCS     5$
4$:     XP      FCLC+3                  ; from the start of the chain
        YP      FCL1+3
        SJP     MOVE4
        XP      FCLI+3
        SJP     ZERO4
5$:     XP      FCLI+3
        YP      VCIX+3
        SJP     CMP4
        BCS     9$
        SJP     NXTCL1
        XP      FCLI+3
        LDI     A,#1
        SJP     ADDA4
        BCH     5$
9$:     XP      VCLUS+3
        YP      FCLC+3
        SJP     MOVE4
        SJP     GSECLB
        LDA     #(BFV)                  ; is it there?
        BZS     10$
        XP      BLBA
        YP      VLBA
        LDI     UL,#3
6$:     LINM    X
        CPA     #(Y)
        BZR     10$
        INC     Y
        LOP     .+2-6$
        BCH     14$
10$:    LDI     A,#0
        STA     #(BFV)
        XP      VT1+3                   ; VT1 = place of the sector in the file
        YP      FPOS+3
        SJP     MOVE4
        LDI     A,#0
        STA     #(VT1+3)
        ANI     #(VT1+2),#0xFE
        XP      VT1+3
        YP      FSIZ+3
        SJP     CMP4
        BCR     11$
        SJP     CLRBF1                  ; after the end: no data yet
        BCH     13$
11$:    SJP     GSDRD
        XP      BUF
        LDI     UL,#0xFF
12$:    SJP     GSDGET
        SINM    X
        LOP     .+2-12$
15$:    SJP     GSDGET
        SINM    X
        LOP     .+2-15$
13$:    XP      BLBA+3
        YP      VLBA+3
        SJP     MOVE4
        LDI     A,#1
        STA     #(BFV)
14$:    LDI     A,#1
        STA     #(BRDY)
        RTN

CLRBF1: XP      BUF
        LDI     UL,#0xFF
        LDI     A,#0
1$:     SINM    X
        LOP     .+2-1$
2$:     SINM    X
        LOP     .+2-2$
        RTN

; FCLC = the cluster after FCLC, or a new one at the end of the chain
NXTCL1: YP      FCLC+3
        SJP     GFATPT
        YP      VT1+3
        LDI     UL,#3
1$:     LINM    X
        SDEM    Y
        LOP     .+2-1$
        ANI     #(VT1),#0x0F
        LDA     #(VT1)
        CPI     A,#0x0F
        BZR     2$
        LDA     #(VT1+1)
        AND     #(VT1+2)
        CPI     A,#0xFF
        BZR     2$
        LDA     #(VT1+3)
        CPI     A,#0xF8
        BCS     NEWCL
2$:     XP      FCLC+3
        YP      VT1+3
        JMP     MOVE4

; A new cluster after FCLC (0: the first one)
NEWCL:  LDA     #(VWR)
        BZS     1$
        XP      VPRV+3
        YP      FCLC+3
        SJP     MOVE4
        SJP     GALLOC
        XP      FCLC+3
        YP      VCLUS+3
        SJP     MOVE4
        LDI     A,#1
        STA     #(FMDF)
        RTN
1$:     JMP     BADCHN

; X = the byte of BUF at FPOS
BUFPTR: LDA     #(FPOS+3)
        STA     XL
        LDA     #(FPOS+2)
        ANI     A,#1
        ORI     A,#>(BUF)
        STA     XH
        RTN

; FPOS = FPOS + 1
ADVPOS: XP      FPOS+3
        LDI     A,#1
        SJP     ADDA4
        LDA     #(FPOS+3)
        BZR     1$
        LDA     #(FPOS+2)
        SHR
        BCS     1$
        LDI     A,#0                    ; the next sector
        STA     #(BRDY)
1$:     RTN

; Next byte to A. C = 1: end of the file
GETCH:  XP      FPOS+3
        YP      FSIZ+3
        SJP     CMP4
        BCS     2$
        LDA     #(BRDY)
        BZR     1$
        STA     #(VWR)
        SJP     GETSEC
1$:     SJP     BUFPTR
        LDA     #(X)
        PSH     A
        SJP     ADVPOS
        POP     A
        REC
2$:     RTN

; Write byte A at FPOS
PUTRAW: STA     #(VCH)
        LDA     #(BRDY)
        BZR     1$
        LDI     A,#1
        STA     #(VWR)
        SJP     GETSEC
1$:     SJP     BUFPTR
        LDA     #(VCH)
        STA     #(X)
        LDI     A,#1
        STA     #(BFD)
        SJP     ADVPOS
        XP      FSIZ+3
        YP      FPOS+3
        SJP     CMP4
        BCS     2$
        XP      FSIZ+3
        YP      FPOS+3
        SJP     MOVE4
        LDI     A,#1
        STA     #(FMDF)
2$:     RTN

; Z = 1 if FPOS is at the end of the record
ATEND:  LDA     #(FPOS+3)
        CPA     #(FREN+3)
        BZR     1$
        LDA     #(FPOS+2)
        CPA     #(FREN+2)
1$:     RTN

; Write byte A, in a relative file only up to the end of the record
PUTCH:  STA     #(VCH)
        LDA     #(FREC)
        BZS     1$
        SJP     ATEND
        BZS     2$
1$:     LDA     #(VCH)
        BCH     PUTRAW
2$:     LDI     A,#EOVFL
        STA     #(VSTAT)
        RTN

; The next record
NXTREC: XP      FPOS+3
        YP      FREN+3
        SJP     MOVE4
        XP      FREN+3
        LDA     #(FREC)
        SJP     ADDA4
        LDI     A,#0
        STA     #(BRDY)
        RTN

; Before the first byte of a statement in a relative file: fill with 00H from
; the end of the file to the position
GAPFIL: LDA     #(FREC)
        BZS     9$
        LDA     #(VTCH)
        BZR     9$
        LDI     A,#1
        STA     #(VTCH)
        XP      FSIZ+3
        YP      FPOS+3
        SJP     CMP4
        BCS     9$
        XP      VREC4+3
        YP      FPOS+3
        SJP     MOVE4
        XP      FPOS+3
        YP      FSIZ+3
        SJP     MOVE4
        LDI     A,#0
        STA     #(BRDY)
1$:     XP      FPOS+3
        YP      VREC4+3
        SJP     CMP4
        BCS     9$
        LDI     A,#0
        SJP     PUTRAW
        BCH     1$
9$:     RTN

; Write the UL characters at X (ME0). C = 1: error, code in A
PUTSTR: LDA     UL
        STA     #(VLEN)
        LDA     XH
        STA     #(VPTR)
        LDA     XL
        STA     #(VPTR+1)
        SJP     ENTER1
        SJP     GAPFIL
1$:     LDA     #(VLEN)
        BZS     2$
        DEC     A
        STA     #(VLEN)
        LDA     #(VPTR)
        STA     XH
        LDA     #(VPTR+1)
        STA     XL
        ADI     #(VPTR+1),#1
        BCR     3$
        ADI     #(VPTR),#1
3$:     LDA     (X)
        SJP     PUTCH
        BCH     1$
2$:     REC
        RTN
PUTCR:  SJP     ENTER1
        SJP     GAPFIL
        LDI     A,#0x0D
        SJP     PUTCH
        REC
        RTN

; End of a statement that writes: the rest of the record, and the FAT to the
; card. C = 1: error
ENDWR:  SJP     1$
        BCS     2$
        SJP     STCTX
        REC
2$:     RTN
1$:     SJP     ENTER1
        LDA     #(VTCH)
        BZS     5$
3$:     SJP     ATEND
        BZS     4$
        LDI     A,#0
        SJP     PUTRAW
        BCH     3$
4$:     SJP     NXTREC
5$:     SJP     GSYNCF
        REC
        RTN

; =============================================================
; CLOSE file
; =============================================================
CCLOSE: LDI     A,#1
        SJP     BEGIN1
        SJP     GETF
        ENDST   SYNT2
        PSH     Y
        SJP     DOCLS
        BCS     FAIL1
DONE1:  POP     Y
        NEXTST
SYNT2:  .db     0xE4

; End a statement with code A. Y is on the stack.
FAIL1:  SJP     GERRNM
        POP     Y
        .db     0xE0

; Close the file in FCTX. C = 1: error, code in A
DOCLS:  SJP     FADDR
        LDI     A,#0
        STA     #(X)
        LDA     #(FFLG)
        ANI     A,#0x10
        BZR     1$
        ADI     #(NOPN),#0xFF
        SJP     FLUSH1
        BCS     2$
        LDA     #(FMDF)
        BZS     1$
        SJP     CHKFIL
        BCS     2$
        SJP     ENTER1
        XP      VLBA+3
        YP      FDLB+3
        SJP     MOVE4
        LDA     #(FDOF)
        STA     #(VPOS)
        LDA     #(FDOF+1)
        STA     #(VPOS+1)
        SJP     GDIRLD                  ; X = the folder entry
        LDI     A,#20
        ADR     X
        LDA     #(FCL1+1)
        SINM    X
        LDA     #(FCL1)
        SINM    X
        LDI     A,#4
        ADR     X
        LDA     #(FCL1+3)
        SINM    X
        LDA     #(FCL1+2)
        SINM    X
        YP      FSIZ+3
        LDI     UL,#3
3$:     LDEM    Y
        SINM    X
        LOP     .+2-3$
        LDI     A,#>(FBUF)
        SJP     GSDWR
        SJP     GFSUPD
1$:     REC
2$:     RTN

; Close all files. Errors do not stop it. The command channel stays.
CLSALL: LDI     A,#FNUM-1
        STA     #(VFNO)
1$:     SJP     LDCTX
        LDA     #(FFLG)
        BZS     2$
        ANI     A,#0x10
        BZR     2$
        LDI     A,#1
        STA     #(VOP)
        SJP     DOCLS
2$:     ADI     #(VFNO),#0xFF
        BCS     1$
        LDI     A,#0
        STA     #(NOPN)
        RTN

; =============================================================
; OPEN file,channel[,"name,type,mode" | ,"name,L,length"]
; A fault of the card command gives no ERROR: it is the result that DSTAT$
; reads, and the file number is in use until CLOSE.
; =============================================================
COPEN:  LDI     A,#1
        SJP     BEGIN1
        SJP     GETFNO
        SJP     FADDR
        LDI     UH,#5
        LDA     #(X)
        BZR     ERRU3
        NEXTCH  0x2C, SYNT3
        XP      FCTX
        LDI     UL,#47
        LDI     A,#0
1$:     SINM    X
        LOP     .+2-1$
        EXPR    ERRU3
        TOU     0x08, ERRU3
        CPI     UL,#16
        BCS     RANGE3
        LDA     UL
        STA     #(FCHN)
        ENDST   2$
        LDA     #(FCHN)                 ; no descriptor: only the command channel
        CPI     A,#15
        BZR     SYNT3
        PSH     Y
        LDI     A,#0x90
        STA     #(FFLG)
        SJP     STCTX
        JMP     DONE1
2$:     THISCH  0x2C, SYNT3
        SJP     GETTX1                  ; X = text, UL = length
        LDA     #(FCHN)
        CPI     A,#15
        BZR     OPEN4 
        LDI     A,#0                    ; a command
        STA     #(VLEN)
        SJP     ADDCMD
        ENDST   SYNT3
        PSH     Y
        LDI     A,#0x90
        STA     #(FFLG)
        SJP     STCTX
        SJP     RUNCMD
        JMP     DONE1
RANGE3: LDI     UH,#19
ERRU3:  .db     0xE0
SYNT3:  .db     0xE4
OPEN4:  SJP     GETDSC
        ENDST   SYNT3
        PSH     Y
        LDA     #(VSTAT)                ; a bad descriptor?
        BZR     5$
        SJP     DOOPEN
        BCR     OPEN9
5$:     STA     #(VSTAT)
        SJP     GERRNM
        CPI     UH,#132                 ; no card: ERROR, as the floppy interface
        BZR     6$
        POP     Y
        .db     0xE0
6$:     LDI     A,#0xC0
        STA     #(FFLG)
OPEN9:  ADI     #(NOPN),#1
        SJP     STCTX
        JMP     DONE1

; Text expression: X = address, UL = length
GETTX1: EXPR    1$
        LDI     UH,#17
        LDA     (0x7A04)
        CPI     A,#0xC1
        BCR     1$
        .db     0xDC
        RTN
1$:     .db     0xE0

; The descriptor of UL characters at X to VNAME, FTYP, FMOD and FREC. VSTAT =
; code of an error.
GETDSC: PSH     Y
        LDA     UL
        STA     #(VLEN)
        LDA     XH                      ; the name ends at the first comma
        STA     #(VPTR)
        LDA     XL
        STA     #(VPTR+1)
        LDI     UH,#0
1$:     SJP     DSCCH
        BCS     2$
        CPI     A,#0x2C
        BZS     3$
        INC     UH
        BCH     1$
2$:     LDA     UH
        STA     UL
        BCH     9$
3$:     LDA     UH
        PSH     A
        SJP     DSCCH                   ; the type: its first letter
        BCS     8$
        ANI     A,#0xDF
        STA     #(FTYP)
        CPI     A,#0x4C                 ; L
        BZS     5$
        CPI     A,#0x50                 ; P
        BZS     4$
        CPI     A,#0x53                 ; S
        BZS     4$
        CPI     A,#0x55                 ; U
        BZR     8$
4$:     LDI     A,#0x52                 ; no mode: R
        STA     #(FMOD)
        SJP     DSCCOM
        BCS     7$
        SJP     DSCCH
        BCS     8$
        ANI     A,#0xDF
        STA     #(FMOD)
        CPI     A,#0x52
        BZS     7$
        CPI     A,#0x57
        BZS     7$
        CPI     A,#0x41
        BZS     7$
8$:     POP     A
        LDI     A,#ECMDU
        STA     #(VSTAT)
        POP     Y
        RTN
5$:     SJP     DSCCOM                  ; the record length
        BCS     7$
        LDI     UH,#0
6$:     SJP     DSCCH
        BCS     10$
        CPI     A,#0x20
        BZS     6$
        CPI     A,#0x3A
        BCS     8$
        SBI     A,#0x2F
        BCR     8$                      ; A = digit + 1 - 1 (C = 0 before)
        PSH     A
        LDA     UH
        CPI     A,#26
        BCS     11$
        SHL                             ; 10 * UH
        STA     UH
        SHL
        SHL
        REC
        ADC     UH
        STA     UH
        POP     A
        REC
        ADC     UH
        BCS     8$
        STA     UH
        BCH     6$
11$:    POP     A
        BCH     8$
10$:    LDA     UH                      ; 1 to 254
        BZS     8$
        CPI     A,#255
        BZS     8$
        STA     #(FREC)
7$:     POP     A
        STA     UL
9$:     LDA     #(FMOD)                 ; * and ? only to read
        EAI     #0x52
        BZS     12$
        LDI     A,#0xFF
12$:    INC     A
        STA     #(VWLD)
        YP      VNAME
        SJP     GPARSE
        BCR     13$
        STA     #(VSTAT)
13$:    POP     Y
        RTN

; Next character of the descriptor to A, C = 1: none. Keeps X, which is the
; start of the name, and UH.
DSCCH:  LDA     #(VLEN)
        BZS     1$
        DEC     A
        STA     #(VLEN)
        LDA     #(VPTR)
        STA     YH
        LDA     #(VPTR+1)
        STA     YL
        ADI     #(VPTR+1),#1
        BCR     2$
        ADI     #(VPTR),#1
2$:     LDA     (Y)
        REC
        RTN
1$:     SEC
        RTN
; Skip to the character after the next comma
DSCCOM: SJP     DSCCH
        BCS     1$
        CPI     A,#0x2C
        BZR     DSCCOM
        REC
1$:     RTN

; Open VNAME as FTYP, FMOD and FREC say. C = 1: error, code in A
DOOPEN: XP      VNAME
        YP      FNAM
        LDI     UL,#10
        SJP     COPYUP
        SJP     GMOUNT
        BCS     9$
        LDA     #(VGEN)
        STA     #(FGEN)
        LDA     #(FMOD)
        CPI     A,#0x57
        BZR     1$
        SJP     GFNEW                   ; W: the folder gets its entry now
        BCS     9$
        SJP     GFWCLO
        BCS     9$
        SJP     SETNEW
        LDI     A,#0x82
        STA     #(FFLG)
        REC
9$:     RTN
1$:     SJP     GFOPEN
        BCR     4$
        CPI     A,#ENOFIL
        SEC
        BZR     9$
        PSH     A
        LDA     #(FREC)                 ; a new relative file
        BZS     2$
        POP     A
        SJP     GFNEW
        BCS     9$
        SJP     RELHDR
        BCS     3$
        SJP     GFWCLO
        BCS     3$
        SJP     SETNEW
        BCH     8$
2$:     POP     A
        SEC
        RTN
3$:     STA     #(VSTAT)
        SJP     GFWABR
        LDA     #(VSTAT)
        SEC
        RTN
4$:     XP      VENT                    ; the file exists
        YP      FNAM
        LDI     UL,#10
        SJP     COPYUP
        XP      FDLB+3
        YP      VLBA+3
        SJP     MOVE4
        LDA     #(VPOS)
        STA     #(FDOF)
        LDA     #(VPOS+1)
        STA     #(FDOF+1)
        XP      FCL1+3
        YP      VCLUS+3
        SJP     MOVE4
        XP      FSIZ+3
        YP      VSIZE+3
        SJP     MOVE4
        LDA     #(FMOD)                 ; only one may write, without readers
        EAI     #0x52
        BZS     5$
        LDI     A,#1
5$:     ORI     A,#6
        SJP     FINDOP
        LDI     A,#EWOPEN
        BCS     13$
        LDA     #(FMOD)
        BZS     6$
        PSH     A
        SJP     GFCLOS
        POP     A
        CPI     A,#0x52
        BZR     14$
        LDI     A,#0x81
        BCH     7$
15$:    LDI     A,#EROFS
        BCH     13$
14$:    LDA     #(VENT+11)              ; A
        ANI     A,#1
        BZR     15$
        XP      FPOS+3
        YP      FSIZ+3
        SJP     MOVE4
        LDI     A,#0x82
7$:     STA     #(FFLG)
        REC
        RTN
6$:     LDA     #(FREC)                 ; L: the header has the record length
        PSH     A
        SJP     RDHDR
        POP     A
        BCS     12$
        PSH     A
        LDI     A,#0x45
        SJP     CHKHDR
        POP     A
        BCS     12$
        CPI     A,#0
        BZS     10$
        CPA     #(VHDR+24)
        BZR     12$
10$:    LDA     #(VHDR+23)
        BZR     12$
        LDA     #(VHDR+24)
        BZS     12$
        CPI     A,#255
        BZS     12$
        STA     #(FREC)
        LDI     A,#0x4C
        STA     #(FTYP)
8$:     XP      FREN+3                  ; at the first record
        SJP     ZERO4
        LDI     A,#HDRLEN
        STA     #(FREN+3)
        SJP     NXTREC
        LDA     #(VENT+11)
        ANI     A,#1
        BZS     11$
        LDI     A,#0x20
11$:    ORI     A,#0x84
        STA     #(FFLG)
        REC
        RTN
12$:    SJP     GFCLOS
        LDI     A,#ETYPE
13$:    SEC
        RTN

; The entry of a file that was just made
SETNEW: XP      FDLB+3
        YP      VSLBA+3
        SJP     MOVE4
        LDA     #(VSOFF)
        STA     #(FDOF)
        LDA     #(VSOFF+1)
        STA     #(FDOF+1)
        XP      FCL1+3
        YP      VWCL+3
        SJP     MOVE4
        LDI     A,#0
        STA     #(VENT+11)
        XP      FSIZ+3
        YP      VSIZE+3
        JMP     MOVE4

; Write the header of a relative file
RELHDR: LDI     A,#0x45
        STA     #(VHDR+1)
        LDI     A,#0
        STA     #(VHDR+21)
        STA     #(VHDR+22)
        STA     #(VHDR+23)
        LDA     #(FREC)
        STA     #(VHDR+24)
; Write the header. VHDR+1 and VHDR+21 to 24 are set
WRHDR:  LDI     A,#0xFF
        STA     #(VHDR+25)
        STA     #(VHDR+26)
        SJP     GHDRTX
        XP      VHDR
        LDI     UL,#HDRLEN-1
; Write UL + 1 bytes from X in ME1
WRME1:  LDI     UH,#0
        LDI     A,#1
        STA     #(VMEM)
        JMP     GWRBLK

; Read the header, or UL + 1 bytes to X in ME1
RDHDR:  XP      VHDR
        LDI     UL,#HDRLEN-1
RDME1:  LDA     #(VMODE)
        PSH     A
        LDI     A,#0
        STA     #(VMODE)
        LDI     UH,#0
        LDI     A,#1
        STA     #(VMEM)
        SJP     GRDBLK
        BCS     1$
        POP     A
        STA     #(VMODE)
        REC
        RTN
1$:     STA     UH
        POP     A
        STA     #(VMODE)
        LDA     UH
        SEC
        RTN

; C = 1 if VHDR is not a header of type A
CHKHDR: CPA     #(VHDR+1)
        BZR     1$
        LDA     #(VHDR)
        CPI     A,#0x01
        BZR     1$
        LDA     #(VHDR+2)
        CPI     A,#0x43
        BZR     1$
        LDA     #(VHDR+3)
        CPI     A,#0x4F
        BZR     1$
        LDA     #(VHDR+4)
        CPI     A,#0x4D
        BZR     1$
        REC
        RTN
1$:     SEC
        RTN

; =============================================================
; PRINT #-15,file,item[,|;item ...][;]
; The system ROM has read "-15,".
; =============================================================
CPRINT: LDI     A,#1
        SJP     BEGIN1
        SJP     GETF
        ANI     A,#0x10
        BZR     PRCMD
        NEXTCH  0x2C, SYNT4
        PSH     Y
        SJP     CHKFIL
        BCS     FAIL2
        POP     Y
1$:     EXPR    PRERR
        SJP     TOTEXT
        PSH     Y
        SJP     PUTSTR
        BCS     FAIL2
        POP     Y
        NEXTCH  0x3B, 2$
        ENDST   3$
        BCH     PREND                   ; ends with a semicolon
3$:     SYSNOT
        BCH     1$
2$:     THISCH  0x2C, 4$
        PSH     Y
        SJP     PUTCR
        BCS     FAIL2
        POP     Y
        BCH     1$
4$:     SYSNOT
        ENDST   SYNT4S
        PSH     Y
        SJP     PUTCR
        BCS     FAIL2
        POP     Y
PREND:  PSH     Y
        SJP     ENDWR
        BCS     FAIL2
        JMP     DONE1
FAIL2:  JMP     FAIL1
SYNT4:  .db     0xE4
SYNT4S: LDI     UH,#1
; An error in a later item: what came before is in the file
PRERR:  PSH     Y
        PSH     U
        SJP     ENDWR
        POP     U
        POP     Y
        .db     0xE0

; AR-X as text: X = address, UL = length
TOTEXT: LDA     (0x7A04)
        CPI     A,#0xC1
        BCS     1$
        PSH     Y
        SJP     0xD9CE                  ; STR$
        POP     Y
1$:     .db     0xDC
        RTN

; The command channel: the text is a command of DCMD
PRCMD:  LDI     A,#0
        STA     #(VLEN)
        NEXTCH  0x2C, SYNT4
1$:     EXPR    5$
        SJP     TOTEXT
        SJP     ADDCMD
        ENDST   2$
        BCH     4$
2$:     THISCH  0x2C, 3$
        BCH     1$
3$:     THISCH  0x3B, SYNT4
        ENDST   6$
        BCH     4$
6$:     SYSNOT
        BCH     1$
4$:     PSH     Y
        SJP     RUNCMD
        JMP     DONE1
5$:     .db     0xE0

; Add the UL characters at X to CMDB, 41 at most (one more than a command)
ADDCMD: PSH     Y
        YP      CMDB
        LDA     #(VLEN)
        ADR     Y
1$:     DEC     UL
        BCR     2$
        LDA     #(VLEN)
        CPI     A,#41
        BCS     2$
        INC     A
        STA     #(VLEN)
        LIN     X
        SINM    Y
        BCH     1$
2$:     POP     Y
        RTN
RUNCMD: XP      CMDB
        YP      OLINE
        LDI     UL,#40
1$:     LINM    X
        SIN     Y
        LOP     .+2-1$
        LDI     A,#>(OLINE)
        STA     #(VPTR)
        LDI     A,#<(OLINE)
        STA     #(VPTR+1)
        LDA     #(VLEN)
        STA     #(VCN+1)
        JMP     GDOCMD

; =============================================================
; INPUT #-15,file,variable[,variable ...]
; =============================================================
CINPUT: LDI     A,#0
        SJP     BEGIN1
        SJP     GETF
        NEXTCH  0x2C, SYNT5
        LDA     #(FFLG)
        ANI     A,#0x10
        BZR     1$
        PSH     Y
        SJP     CHKFIL
        BCS     FAIL2
        POP     Y
1$:     SJP     XVAR58
        BCS     ERRU5
        .db     0xDA                    ; the variable for VMJ 08
        PSH     Y
        LDA     #(FFLG)
        ANI     A,#0x10
        BZR     4$
        SJP     GETLIN
        BCS     INPEOF
        SJP     STCTX
2$:     LDI     XH,#0x7B
        LDI     XL,#0x10
        LDA     #(VLEN)
        VMJ1    0x24                    ; AR-X = the text
        BII     (ERRB),#0x80
        BZS     3$
        SJP     0xD9D7                  ; VAL
3$:     POP     Y
        .db     0xCD,0x08,ERRU5-.-1
        NEXTCH  0x2C, 5$
        BCH     1$
5$:     SYSNOT
        ENDST   SYNT5
        NEXTST
4$:     SJP     GETSTA
        BCH     2$
ERRU5:  .db     0xE0
SYNT5:  .db     0xE4
INPEOF: CPI     A,#EEOF
        BZS     7$
        JMP     FAIL1
7$:     LDI     A,#0                    ; no more data
        STA     #(VSTAT)
        LDA     #(FREC)
        BZS     8$
        LDI     A,#EREC
        STA     #(VSTAT)
8$:     POP     Y
        LDI     UH,#130
        BCH     ERRU5

; The text up to the next 0DH to 7B10H, 80 characters at most, VLEN = length.
; In a relative file it also ends at a 00H and at the end of the record. Then,
; and if the rest of the record is empty, the next record follows.
; C = 1: error, code in A
GETLIN: SJP     ENTER1
        LDI     A,#0
        STA     #(VLEN)
        SJP     GETCH
        BCR     2$
        LDI     A,#EEOF
        SEC
        RTN
1$:     SJP     GETCH
        BCS     8$
2$:     CPI     A,#0x0D
        BZS     5$
        STA     UH
        LDA     #(FREC)
        BZS     3$
        LDA     UH
        BZS     7$                      ; 00H
3$:     LDA     #(VLEN)
        CPI     A,#80
        BCS     4$
        INC     A
        STA     #(VLEN)
        LDI     XH,#0x7B
        ADI     A,#0x0F
        STA     XL
        LDA     UH
        STA     (X)
4$:     LDA     #(FREC)
        BZS     1$
        SJP     ATEND
        BZR     1$
        BCH     7$
5$:     LDA     #(FREC)
        BZS     8$
        SJP     ATEND
        BZS     7$
        SJP     GETCH
        BCS     7$
        CPI     A,#0
        BZS     7$
        XP      FPOS+3                  ; back to that character
        LDI     UL,#3
        REC
6$:     LDA     #(X)
        SBI     A,#0
        SDEM    X
        LOP     .+2-6$
        LDI     A,#0
        STA     #(BRDY)
        REC
        RTN
7$:     SJP     NXTREC
8$:     REC
        RTN

; INPUT # of the command channel: the result of the last command
GETSTA: LDA     #(VSTO)
        STA     #(VSTAT)
        SJP     STLINE
        STA     #(VLEN)
        YP      0x7B10
        LDI     UL,#31
1$:     LINM    X
        SIN     Y
        LOP     .+2-1$
        LDI     A,#0
        STA     #(VSTAT)
        STA     #(VSTO)
        RTN

; =============================================================
; DRECPOS file,record,byte
; =============================================================
CRECP:  LDI     A,#0
        SJP     BEGIN1
        SJP     GETF
        NEXTCH  0x2C, SYNT5
        EXPR    ERRU6
        TOU     0x01, ERRU6             ; 1 to 65535
        LDA     UH
        STA     #(VREC)
        LDA     UL
        STA     #(VREC+1)
        NEXTCH  0x2C, SYNT6
        EXPR    ERRU6
        TOU     0x09, ERRU6             ; 1 to 255
        LDA     UL
        CPI     A,#255
        BZS     RANGE6
        STA     #(VCH)
        ENDST   SYNT6
        PSH     Y
        SJP     CHKFIL
        BCS     7$
        LDA     #(FREC)
        BZR     1$
        LDI     A,#ETYPE
7$:     JMP     FAIL1
1$:     LDA     #(FREC)
        CPA     #(VCH)
        BCS     2$
        LDI     A,#EOVFL                ; no such byte in a record
        BCH     8$
2$:     XP      FREN+3                  ; FREN = record * length + header
        SJP     ZERO4
        LDI     UH,#8
        LDA     #(FREC)
        STA     #(VT1)
3$:     XP      FREN+3
        SJP     SHL4
        LDA     #(VT1)
        SHL
        STA     #(VT1)
        BCR     4$
        REC
        LDA     #(FREN+3)
        ADC     #(VREC+1)
        STA     #(FREN+3)
        LDA     #(FREN+2)
        ADC     #(VREC)
        STA     #(FREN+2)
        LDA     #(FREN+1)
        ADI     A,#0
        STA     #(FREN+1)
4$:     DEC     UH
        BZR     3$
        XP      FREN+3
        LDI     A,#HDRLEN
        SJP     ADDA4
        XP      FPOS+3                  ; the start of the record
        YP      FREN+3
        SJP     MOVE4
        SEC
        LDA     #(FPOS+3)
        SBC     #(FREC)
        STA     #(FPOS+3)
        LDI     UL,#2
        XP      FPOS+2
5$:     LDA     #(X)
        SBI     A,#0
        SDEM    X
        LOP     .+2-5$
        XP      FPOS+3
        YP      FSIZ+3
        SJP     CMP4
        BCR     6$
        LDI     A,#EREC                 ; the record is not there yet
        STA     #(VSTAT)
6$:     LDA     #(VCH)
        DEC     A
        XP      FPOS+3
        SJP     ADDA4
        SJP     STCTX
        JMP     DONE1
8$:     STA     #(VSTAT)
        JMP     DONE1
RANGE6: LDI     UH,#19
ERRU6:  .db     0xE0
SYNT6:  .db     0xE4

; =============================================================
; DSHOW$ file: "ccc,name        ,t,m,lll", "" if the file is not open
; =============================================================
FSHOW:  TOU     0x08, 9$
        LDI     UH,#19
        CPI     UL,#FNUM
        BCS     9$
        LDA     UL
        SJP     FADDRA
        LDA     #(X)
        BZS     8$
        PSH     Y
        PSH     X
        SJP     CLRLN1
        POP     X
        PSH     X
        INC     X
        LINM    X                       ; channel
        YP      LINE
        SJP     PUT3
        LDI     A,#0x2C
        SINM    Y
        LINM    X                       ; type
        STA     UH
        LDA     #(X)                    ; mode
        YP      LINE+19
        CPI     A,#0
        BZS     1$
        STA     #(Y)
1$:     YP      LINE+17
        LDA     UH
        BZS     2$
        STA     #(Y)
2$:     LDI     A,#0x2C
        STA     #(LINE+16)
        STA     #(LINE+18)
        STA     #(LINE+20)
        LDA     UH
        BZS     3$
        INC     X
        LDA     #(X)                    ; record length
        YP      LINE+21
        SJP     PUT3
3$:     POP     X
        LDI     A,#FNAM-FCTX
        ADR     X
        LDA     #(X)
        BZS     7$
        YP      LINE+4
        LDI     UH,#11
4$:     LINM    X
        CPI     UH,#3
        BZR     5$
        CPI     A,#0x20
        BZS     7$
        PSH     A
        LDI     A,#0x2E
        SINM    Y
        POP     A
5$:     CPI     A,#0x20
        BZS     6$
        SINM    Y
6$:     DEC     UH
        BZR     4$
7$:     XP      LINE
        LDI     A,#24
        POP     Y
        JMP     GRETST
8$:     XP      LINE
        LDI     A,#0
        JMP     GRETST
9$:     JMP     GRTN

; A as 3 characters to (Y), without leading zeros. Keeps X and UH.
PUT3:   PSH     X
        LDI     XL,#0x20                ; what a zero becomes
        LDI     XH,#100
        SJP     1$
        LDI     XH,#10
        SJP     1$
        POP     X
        ORI     A,#0x30
        SINM    Y
        RTN
1$:     LDI     UL,#0xFF
2$:     INC     UL
        STA     #(VCH)
        SEC
        SBC     XH
        BCS     2$
        LDA     UL
        BZS     3$
        LDI     XL,#0x30
        ORI     A,#0x30
        BCH     4$
3$:     LDA     XL
4$:     SINM    Y
        LDA     #(VCH)
        RTN

        .org    CODE2

; =============================================================
; DSAVE V "name";variable[,variable ...]   and DLOAD V, DVERIFY V
; The file has the header of type 44H, then for each variable: its kind, the
; 5 bytes that stand before the data of a variable in memory (length + 3, two
; dimensions, type), and the data. The name of the file is in VNAME.
; =============================================================
CDSAVV: NEXTCH  0x3B, SYNT7
        PSH     Y
        LDI     A,#0                    ; first pass: the length of the file
        STA     #(VTOT)
        STA     #(VTOT+1)
1$:     SJP     GETVAR
        REC
        LDA     #(VTOT+1)
        ADC     #(VVN+1)
        STA     #(VTOT+1)
        LDA     #(VTOT)
        ADC     #(VVN)
        STA     #(VTOT)
        ADI     #(VTOT+1),#6
        BCR     2$
        ADI     #(VTOT),#1
2$:     NEXTCH  0x2C, 3$
        BCH     1$
3$:     SYSNOT
        ENDST   SYNT7
        SEC
        LDA     #(VTOT+1)
        SBI     A,#1
        STA     #(VHDR+24)
        LDA     #(VTOT)
        SBI     A,#0
        STA     #(VHDR+23)
        LDI     A,#0
        STA     #(VHDR+21)
        STA     #(VHDR+22)
        LDI     A,#0x44
        STA     #(VHDR+1)
        SJP     GMOUNT
        BCS     8$
        SJP     GFNEW
        BCS     8$
        SJP     WRHDR
        BCS     7$
        POP     Y
4$:     SJP     GETVAR                  ; second pass: the data
        PSH     Y
        XP      VCOD
        LDI     UL,#5
        SJP     WRME1
        BCS     7$
        LDI     A,#0
        STA     #(VMEM)
5$:     SJP     VARSEG
        BCR     6$
        SJP     GWRBLK
        BCS     7$
        BCH     5$
6$:     POP     Y
        NEXTCH  0x2C, 9$
        BCH     4$
9$:     PSH     Y
        SJP     GFWCLO
        BCS     7$
        JMP     DONE1
7$:     STA     #(VSTAT)
        SJP     GFWABR
        LDA     #(VSTAT)
8$:     JMP     FAIL1
SYNT7:  .db     0xE4

CDLDV:  NEXTCH  0x3B, SYNT7
        PSH     Y
1$:     SJP     GETVAR                  ; first pass: is the list right?
        NEXTCH  0x2C, 2$
        BCH     1$
2$:     SYSNOT
        ENDST   SYNT7
        SJP     GMOUNT
        BCS     8$
        SJP     GFOPEN
        BCS     8$
        SJP     RDHDR
        BCR     3$
        CPI     A,#EEOF
        BZS     7$
        BCH     8$
3$:     LDI     A,#0x44
        SJP     CHKHDR
        BCS     7$
        POP     Y
4$:     SJP     GETVAR
        PSH     Y
        XP      VVF
        LDI     UL,#5
        SJP     RDME1
        BCS     8$
        SJP     CMPVAR
        BZR     7$
        LDI     A,#0
        STA     #(VMEM)
5$:     SJP     VARSEG
        BCR     6$
        SJP     GRDBLK
        BCS     8$
        BCH     5$
6$:     POP     Y
        NEXTCH  0x2C, 9$
        BCH     4$
9$:     PSH     Y
        SJP     GFCLOS
        JMP     DONE1
7$:     LDI     A,#ETYPE
8$:     JMP     FAIL1

; Z = 1 if the variable in the file fits the one in memory: the same 5 bytes
; and kind. Text of A$ to Z$ does not fit a two-character variable.
CMPVAR: LDA     #(VVF)
        EOR     #(VCOD)
        BZS     1$
        CPI     A,#1
        BZR     3$
        LDA     #(VCOD)
        CPI     A,#0x09
        BZR     1$
        LDI     A,#1                    ; not equal
        RTN
1$:     XP      VVH
        YP      VVF+1
        LDI     UL,#4
2$:     LINM    X
        CPA     #(Y)
        BZR     3$
        INC     Y
        LOP     .+2-2$
        LDI     A,#0
3$:     RTN

; The variable at Y to VCOD, VVH, VVA and VVN. It is made if it does not exist.
; Kind: bit 0 = name of two characters, bit 3 = text, bit 4 = all of @ or @$,
; bit 5 = array (*).
GETVAR: LDI     A,#0x84
        STA     (CASFLG)
        LDI     A,#0
        STA     #(VSEG)
        PSH     Y                       ; twice: the address of a variable that
        SJP     XVARF1                  ; was just made differs between the
        BCS     9$                      ; versions of the system ROM
        POP     Y
        SJP     XVARF1
        BCS     9$
        STA     #(VCOD)
        LDX     U
        SHR
        BCR     2$
        PSH     Y
        YP      VVH                     ; the 5 bytes are there
        LDI     UL,#4
1$:     LIN     X
        SINM    Y
        LOP     .+2-1$
        POP     Y
        BCH     4$
2$:     PSH     X
        XP      VVH+4
        LDI     UL,#4
        LDI     A,#0
3$:     SDEM    X
        LOP     .+2-3$
        POP     X
        LDA     #(VCOD)
        LDI     UH,#0x88
        LDI     UL,#8+3
        CPI     A,#0
        BZS     5$
        LDI     UH,#0x10
        LDI     UL,#16+3
        CPI     A,#0x08
        BZS     5$
        LDI     UH,#0x88
        LDI     UL,#208+3
        CPI     A,#0x10
        BZS     5$
        LDI     UH,#0x10
        LDI     UL,#416+3-256
        LDI     A,#1
        STA     #(VVH)
5$:     LDA     UH
        STA     #(VVH+4)
        LDA     UL
        STA     #(VVH+1)
4$:     LDA     XH
        STA     #(VVA)
        LDA     XL
        STA     #(VVA+1)
        SEC
        LDA     #(VVH+1)
        SBI     A,#3
        STA     #(VVN+1)
        LDA     #(VVH)
        SBI     A,#0
        STA     #(VVN)
        RTN
9$:     .db     0xE0

; The next part of the data: X = address, U = length - 1. C = 0: no more.
; @$ is in three places, every other variable in one.
VARSEG: LDA     #(VSEG)
        ADI     #(VSEG),#1
        STA     UL
        LDA     #(VCOD)
        CPI     A,#0x18
        BZS     2$
        LDA     UL
        BZR     9$
        LDA     #(VVA)
        STA     XH
        LDA     #(VVA+1)
        STA     XL
        LDA     #(VVN)
        STA     UH
        LDA     #(VVN+1)
        STA     UL
        DEC     U
        SEC
        RTN
2$:     LDI     UH,#0
        LDA     UL
        CPI     A,#1
        BCS     3$
        LDI     UL,#63
        XP      0x78C0
        SEC
        RTN
3$:     BZR     4$
        XP      0x7650
        LDI     UL,#175
        SEC
        RTN
4$:     CPI     A,#3
        BCS     9$
        XP      0x7750
        LDI     UL,#175
        SEC
        RTN
9$:     REC
        RTN

; =============================================================
; DSTAT$: result of the last command, "nn,text,xx,00". xx = the number of
; files deleted, else 00
; =============================================================
FDSTAT: SJP     STLINE
        JMP     GRETST

; VSTAT as text in LINE: X = LINE, A = length
STLINE: SJP     CLRLN1
        YP      LINE
        XP      STABLE
1$:     LIN     X                       ; first entry with a limit above the code
        STA     UL
        LDA     #(VSTAT)
        CPA     (X)
        BCS     2$
2$:     LDA     UL
        CPA     #(VSTAT)
        BCS     3$                      ; UL >= code
        INC     X                       ; skip number and text
4$:     LIN     X
        BZR     4$
        BCH     1$
3$:     LIN     X
        SJP     PUT2D
5$:     LIN     X
        BZS     6$
        SINM    Y
        BCH     5$
6$:     LDA     #(VSTAT)
        CPI     A,#0xFF
        BZS     8$
        LDI     A,#0
        BCH     7$
8$:     LDA     #(VSTX)
7$:     SJP     PUT2D
        LDI     A,#0x2C
        SINM    Y
        LDI     A,#0x30
        SINM    Y
        SINM    Y
        LDA     YL
        SEC
        SBI     A,#<(LINE)
        XP      LINE
        RTN

; A (0 to 99) as two digits to (Y). Uses UH.
PUT2D:  LDI     UH,#0x2F
1$:     INC     UH
        SEC
        SBI     A,#10
        BCS     1$
        REC
        ADI     A,#10+0x30
        PSH     A
        LDA     UH
        SINM    Y
        POP     A
        SINM    Y
        RTN

; Highest code, number, text, 0. The numbers are those that the floppy
; drives used.
STABLE: .db     0x00,0
        .asciz  ", OK,"
        .db     ECMD,74
        .asciz  ",DRIVE NOT READY,"
        .db     ECRC,20
        .asciz  ",READ ERROR,"
        .db     EWRITE,25
        .asciz  ",WRITE ERROR,"
        .db     ENOMNT,74
        .asciz  ",DRIVE NOT READY,"
        .db     ENOFIL,62
        .asciz  ",FILE NOT FOUND,"
        .db     ENOTOP,61
        .asciz  ",FILE NOT OPEN,"
        .db     EEOF,64
        .asciz  ",FILE TYPE MISMATCH,"
        .db     ECHAIN,71
        .asciz  ",DIR ERROR,"
        .db     EEXIST,63
        .asciz  ",FILE EXISTS,"
        .db     EFULL,72
        .asciz  ",DISK FULL,"
        .db     EROFS,26
        .asciz  ",WRITE PROTECT ON,"
        .db     ECMDU,33
        .asciz  ",SYNTAX ERROR,"
        .db     EMEM,0
        .asciz  ", OK,"
        .db     EVERFY,28
        .asciz  ",VERIFY ERROR,"
        .db     ETYPE,64
        .asciz  ",FILE TYPE MISMATCH,"
        .db     EREC,50
        .asciz  ",RECORD NOT PRESENT,"
        .db     EOVFL,51
        .asciz  ",OVERFLOW IN RECORD,"
        .db     EWOPEN,60
        .asciz  ",WRITE FILE OPEN,"
        .db     0xFF,1
        .asciz  ",FILES SCRATCHED,"
B1END:
