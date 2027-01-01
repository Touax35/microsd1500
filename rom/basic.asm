; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; =============================================================
; BASIC commands of the microSD ROM. Needs sdfat.asm and sdwrite.asm.
;
; The command names and their arguments follow the floppy interface of
; TRAMsoft. See the specification.
;
; A command gets Y = the program text after its name, and ends with NEXTST.
; A function gets its argument in AR-X, returns its value there with UH = 0,
; or an error number in UH.
;
; System ROM routines used (the same addresses in revisions A01, A03, A04):
;   (C2) c,d  next character is c, else branch   (C4) c,d  same, U already read
;   (C6)      Y back to the character in U       (C8) d    end of the statement
;   (D0) r,d  AR-X to U                          (D8)      Z = 1: typed command
;   (DE) d    calculate an expression to AR-X    (DC)      text in AR-X: X, UL
;   (E0) ERROR UH   (E2) next statement   (E4) ERROR 1   (EC) AR-X = 0
;   (E8) normalise AR-X   (F2) clear the display   (CC) X = word at 78xx
;   (F6) word at an address = U
; =============================================================

ENAME   = 0x19          ; bad file name
ECMDU   = 0x1A          ; unknown DCMD command
EMEM    = 0x1B          ; not enough memory
EVERFY  = 0x1C          ; difference found by DVERIFY
ETYPE   = 0x1D          ; not a file of this type, or damaged

VSTAT   = VARS+196      ; 1  result of the last command, for DSTAT$
VSTX    = VARS+197      ; 1  files deleted
VOP     = VARS+198      ; 1  1 = the command writes
VTYP    = VARS+199      ; 1  0 program, 1 M (ME0), 2 I (ME1)
VBEG    = VARS+200      ; 1  1 = load address given
VMODE   = VARS+201      ; 1  0 load, 1 verify, 2 chain
VPTR    = VARS+202      ; 2  memory address
VCN     = VARS+204      ; 2  bytes left - 1
VWLD    = VARS+206      ; 1  1 = * and ? allowed in the name
VPART2  = VARS+207      ; 1  parser: bit 0 = after the dot, bit 1 = * seen
VNUM    = VARS+208      ; 4
VHDR    = VARS+212      ; 27 file header
VBCD    = VARS+240      ; 5
VSTA    = VARS+246      ; 2  start of the program
VMEM    = VARS+245      ; 1  1 = WRBLK and RDBLK use ME1
LINE    = VARS+256      ; 32 text line
NUMT    = VARS+288      ; 10 a number as text
VSWAP   = VARS+304      ; 14 the state of the other file of a copy
CBUF    = VARS+0x200    ; 512 bytes: the sector of a copy
OLINE   = 0x7B60        ; output buffer of the system ROM, ME0

HDRLEN  = 27
STATUS  = 0x764F        ; b4 RESERVE mode
ERRB    = 0x7885

        .macro  NEXTCH  c, where        ; next character c, else branch
        .db     0xC2
        .db     c
        .db     where-.-1
        .endm
        .macro  THISCH  c, where        ; character already read is c, else branch
        .db     0xC4
        .db     c
        .db     where-.-1
        .endm
        .macro  EXPR    where           ; expression to AR-X, error in UH: branch
        .db     0xDE
        .db     where-.-1
        .endm
        .macro  TOU     range, where    ; AR-X to U
        .db     0xD0
        .db     range
        .db     where-.-1
        .endm
        .macro  ENDST   where           ; end of the statement, else branch
        .db     0xC8
        .db     where-.-1
        .endm
        .macro  VMJ1    n
        .db     0xCD
        .db     n
        .endm
        .macro  NEXTST                  ; next statement, Y after its end
        DEC     Y
        .db     0xE2
        .endm

; Power-on: UH = 2, the search counter of the system ROM (PV = 0)
PWRON:  SJP     FINIT
        STA     #(VSTAT)
        STA     #(VSTX)
        LDI     UH,#2
        RTN

; =============================================================
; DSAVE "name"   DSAVE M "name";begin,end[,start]   DSAVE I "name";begin,end
; =============================================================
CDSAVE: LDI     A,#1
        SJP     BEGIN
        SJP     GETM
        SJP     GETNAM
        LDA     #(VTYP)
        BZR     3$
        ENDST   SYNT1
        BII     (STATUS),#0x10
        BZR     1$
        VMJ1    0x14                    ; X = start, U = length - 1
        BCS     2$
        NEXTST                          ; no program: nothing to save
1$:     VMJ1    0x38                    ; reserve memory
        BCR     ERRU1
        LDI     UH,#0
        LDI     UL,#187
        LDI     A,#0x41
        BCH     4$
2$:     LDI     A,#0x40
4$:     STA     #(VHDR+1)
        SJP     SETSTA
        LDA     UH
        STA     #(VHDR+23)
        LDA     UL
        STA     #(VHDR+24)
        LDI     A,#0xFF
        STA     #(VHDR+25)
        STA     #(VHDR+26)
        BCH     SAVE

3$:     NEXTCH  0x3B, SYNT1
        EXPR    ERRU1
        TOU     0, ERRU1
        LDX     U
        SJP     SETSTA
        NEXTCH  0x2C, SYNT1
        EXPR    ERRU1
        TOU     0, ERRU1
        SEC
        LDA     UL
        SBC     #(VHDR+22)
        STA     #(VHDR+24)
        LDA     UH
        SBC     #(VHDR+21)
        STA     #(VHDR+23)
        LDI     UH,#19                  ; end before begin
        BCR     ERRU1
        LDI     A,#0xFF
        STA     #(VHDR+25)
        STA     #(VHDR+26)
        LDA     #(VTYP)
        REC
        ADI     A,#0x41                 ; 42H ME0, 43H ME1
        STA     #(VHDR+1)
        NEXTCH  0x2C, DSAVE5
        EXPR    ERRU1
        TOU     0, ERRU1
        LDA     UH
        STA     #(VHDR+25)
        LDA     UL
        STA     #(VHDR+26)
        ENDST   SYNT1
        BCH     SAVE
SYNT1:  .db     0xE4
ERRU1:  .db     0xE0
DSAVE5: THISCH  0x3A, 6$
        BCH     SAVE
6$:     THISCH  0x0D, SYNT1

SAVE:   PSH     Y
        SJP     HDRTXT
        LDA     #(VHDR+21)
        STA     #(VSTA)
        LDA     #(VHDR+22)
        STA     #(VSTA+1)
        SJP     FMOUNT
        BCS     2$
        SJP     FNEWV
        BCS     2$
        LDI     A,#1
        STA     #(VMEM)
        XP      VHDR
        LDI     UH,#0
        LDI     UL,#HDRLEN-1
        SJP     WRBLK
        BCS     1$
        SJP     BODMEM
        LDA     #(VHDR+23)
        STA     UH
        LDA     #(VHDR+24)
        STA     UL
        LDA     #(VSTA)
        STA     XH
        LDA     #(VSTA+1)
        STA     XL
        SJP     WRBLK
        BCS     1$
        SJP     FWCLOS
        BCR     DONE
1$:     STA     #(VSTAT)
        SJP     FWABRT
        LDA     #(VSTAT)
2$:     JMP     FAIL
DONE:   POP     Y
        NEXTST

; Header: address X
SETSTA: LDA     XH
        STA     #(VHDR+21)
        LDA     XL
        STA     #(VHDR+22)
        RTN

; Header: mark and file name
HDRTXT: LDI     A,#0x01
        STA     #(VHDR)
        LDI     A,#0x43
        STA     #(VHDR+2)
        LDI     A,#0x4F
        STA     #(VHDR+3)
        LDI     A,#0x4D
        STA     #(VHDR+4)
        YP      VHDR+5
        PSH     Y
        LDI     UL,#15
        LDI     A,#0
1$:     SINM    Y
        LOP     .+2-1$
        POP     Y
        XP      VNAME
        JMP     FMTNAM

; Write U + 1 bytes from X
WRBLK:  SJP     SETBLK
1$:     SJP     NXPTR
        SJP     GETB
        SJP     FWRITE
        BCS     2$
        SJP     COUNT
        BCS     1$
        REC
2$:     RTN

SETBLK: LDA     XH
        STA     #(VPTR)
        LDA     XL
        STA     #(VPTR+1)
        LDA     UH
        STA     #(VCN)
        LDA     UL
        STA     #(VCN+1)
        RTN

; X = VPTR, then VPTR = VPTR + 1
NXPTR:  LDA     #(VPTR)
        STA     XH
        LDA     #(VPTR+1)
        STA     XL
        ADI     #(VPTR+1),#1
        BCR     1$
        ADI     #(VPTR),#1
1$:     RTN

; VCN = VCN - 1, C = 0 after the last byte
COUNT:  ADI     #(VCN+1),#0xFF
        BCS     1$
        ADI     #(VCN),#0xFF
1$:     RTN

; A = byte at X, in ME0 or ME1 by VMEM
GETB:   LDA     #(VMEM)
        BZS     1$
        LDA     #(X)
        RTN
1$:     LDA     (X)
        RTN

; byte A to X
PUTB:   PSH     A
        LDA     #(VMEM)
        BZS     1$
        POP     A
        STA     #(X)
        RTN
1$:     POP     A
        STA     (X)
        RTN

; =============================================================
; DLOAD "name"   DLOAD M "name"[,begin]   DVERIFY the same
; DCHAIN "name"[,line or label]
; =============================================================
CDVER:  LDI     A,#1
        BCH     LOAD0
CDLOAD: LDI     A,#0
LOAD0:  PSH     A
        LDI     A,#0
        SJP     BEGIN
        POP     A
        STA     #(VMODE)
        SJP     GETM
        SJP     GETNAW
        LDA     #(VTYP)
        BZR     LOADM
        ENDST   SYNT2
        LDA     #(VMODE)
        BZR     LOAD
        .db     0xD8                    ; DLOAD of a program: typed only
        BZS     LOAD
SYNT2:  .db     0xE4
LOADM:  NEXTCH  0x3B, 2$
        EXPR    ERRU2
        TOU     0, ERRU2
        LDA     UH
        STA     #(VSTA)
        LDA     UL
        STA     #(VSTA+1)
        LDI     A,#1
        STA     #(VBEG)
        ENDST   SYNT2
        BCH     LOAD
2$:     THISCH  0x0D, 3$
        BCH     LOAD
3$:     THISCH  0x3A, SYNT2
        BCH     LOAD
ERRU2:  .db     0xE0

CDCHN:  LDI     A,#0
        SJP     BEGIN
        LDI     A,#2
        STA     #(VMODE)
        LDI     A,#0
        STA     #(VTYP)
        SJP     GETNAW
        ENDST   1$
        .db     0xEC                    ; from the first line
        BCH     LOAD
1$:     THISCH  0x2C, SYNT2
        EXPR    ERRU2
        TOU     0x83, ERRU2             ; line number or label
        CPI     UH,#0xFF
        BZR     2$
        SJP     0xDF9B                  ; label to the string buffer
        .db     ERRU2-.-1
2$:     ENDST   SYNT2

LOAD:   PSH     Y
        SJP     FMOUNT
        BCS     1$
        SJP     FOPENV
        BCS     1$
        LDI     A,#1
        STA     #(VMEM)
        XP      VHDR
        LDI     UH,#0
        LDI     UL,#HDRLEN-1
        SJP     RDBLK
        BCR     7$
        CPI     A,#EEOF                 ; too short for a header
        BZS     3$
        BCH     1$
7$:     SJP     BODMEM
        LDA     #(VHDR)
        CPI     A,#0x01
        BZR     3$
        LDA     #(VHDR+2)
        CPI     A,#0x43
        BZR     3$
        LDA     #(VHDR+3)
        CPI     A,#0x4F
        BZR     3$
        LDA     #(VHDR+4)
        CPI     A,#0x4D
        BZR     3$
        ; the file must hold all bytes that the header promises
        LDA     #(VSIZE)
        ORA     #(VSIZE+1)
        BZR     4$
        SEC
        LDA     #(VSIZE+3)
        SBI     A,#HDRLEN+1
        STA     XL
        LDA     #(VSIZE+2)
        SBI     A,#0
        STA     XH
        BCR     3$
        LDA     XL                      ; C = 1
        SBC     #(VHDR+24)
        LDA     XH
        SBC     #(VHDR+23)
        BCS     4$
3$:     LDI     A,#ETYPE
1$:     JMP     FAIL
4$:     LDA     #(VHDR+23)
        STA     UH
        LDA     #(VHDR+24)
        STA     UL
        LDA     #(VTYP)
        BZS     LODPRG
        ; machine code or data
        LDA     #(VHDR+1)
        SEC
        SBC     #(VTYP)
        CPI     A,#0x41                 ; the type of this form
        BZR     3$
        LDA     #(VBEG)
        BZR     5$
        LDA     #(VHDR+21)
        STA     #(VSTA)
        LDA     #(VHDR+22)
        STA     #(VSTA+1)
5$:     SJP     LDBODY
        BCS     1$
        LDA     #(VBEG)
        ORA     #(VMODE)
        BZR     6$
        LDA     #(VTYP)                 ; ME1 cannot be run
        CPI     A,#2
        BZS     6$
        LDA     #(VHDR+25)
        AND     #(VHDR+26)
        CPI     A,#0xFF
        BZS     6$
        LDA     #(VHDR+25)
        STA     XH
        LDA     #(VHDR+26)
        STA     XL
        POP     Y
        STX     P                       ; start it, as CLOAD M does
6$:     JMP     DONE

; Load U + 1 bytes to VSTA, or compare them
LDBODY: LDA     #(VSTA)
        STA     XH
        LDA     #(VSTA+1)
        STA     XL
        SJP     RDBLKV
        BCS     1$
        SJP     FCLOSE
        REC
1$:     RTN

LODPRG: BII     (STATUS),#0x10
        BZS     2$
        ; reserve memory
        LDA     #(VHDR+1)
        CPI     A,#0x41
        BZR     LDTYP
        LDA     #(VHDR+23)
        BZR     LDTYP
        LDA     #(VHDR+24)
        CPI     A,#190
        BCS     LDTYP
        PSH     U
        VMJ1    0x38
        POP     U
        BCS     1$
        LDI     UH,#0x18                ; protected
        POP     Y
        .db     0xE0
1$:     SJP     SETVST
        SJP     LDBODY
        BCS     LDFAIL
        JMP     DONE
2$:     LDA     #(VHDR+1)
        CPI     A,#0x40
        BZR     LDTYP
        SJP     0xDFD9                  ; X = program start, U = room - 1
        BCR     LDMEM
        SJP     SETVST
        LDA     #(VHDR+24)               ; fits with its end mark?
        SEC
        SBC     UL
        LDA     #(VHDR+23)
        SBC     UH
        BCS     LDMEM
        LDA     #(VHDR+23)
        STA     UH
        LDA     #(VHDR+24)
        STA     UL
        LDA     #(VMODE)
        CPI     A,#1
        BZS     LDVER
        CPI     A,#2
        BZR     3$
        LDI     A,#0                    ; DCHAIN: the old program will be gone
        STA     (0x789C)
        STA     (0x789D)
        POP     Y
        LDI     YH,#0
        PSH     Y
3$:     SJP     LDBODY
        PSH     A
        LDA     #(VPTR)
        STA     UH
        LDA     #(VPTR+1)
        STA     UL
        BCS     LDBAD
        SJP     PRGEND
        POP     A
        LDA     #(VMODE)
        CPI     A,#2
        BZS     CHAIN2
        JMP     DONE
LDVER:  SJP     LDBODY
        BCS     LDFAIL
        SJP     NXPTR                   ; the end mark must follow
        LDA     (X)
        CPI     A,#0xFF
        BZR     1$
        JMP     DONE
1$:     LDI     A,#EVERFY
        BCH     LDFAIL
LDBAD:  SJP     PRGEND                  ; drops overwritten variables
        LDA     #(VSTA)
        STA     UH
        LDA     #(VSTA+1)
        STA     UL
        SJP     PRGEND                  ; no program
        POP     A
LDFAIL: JMP     FAIL
LDTYP:  LDI     A,#ETYPE
        BCH     LDFAIL
LDMEM:  LDI     A,#EMEM
        BCH     LDFAIL

SETVST: LDA     XH
        STA     #(VSTA)
        LDA     XL
        STA     #(VSTA+1)
        RTN

; The program is at VSTA and its end mark goes to U
PRGEND: LDI     A,#0xFF
        STA     (U)
        .db     0xF6
        .db     0x78,0x67
        LDA     #(VSTA)
        STA     UH
        LDA     #(VSTA+1)
        STA     UL
        .db     0xF6
        .db     0x78,0x69
        JMP     0xD09C

; Run the chained program, as CHAIN of the CE-150 does
CHAIN2: POP     Y
        SJP     0xCC9C                  ; line or label in AR-X
        .db     9$-.-1
        LDA     UL
        BZR     1$
        .db     0xCC,0x65
        SJP     0xD0B4                  ; the first line
1$:     LDA     (0x7B0E)
        PSH     A
        SJP     0xD00D
        POP     A
        STA     (0x7B0E)
        JMP     0xC8C1
9$:     .db     0xE0

; Read U + 1 bytes to X. RDBLKV compares them if VMODE = 1.
RDBLK:  SJP     SETBLK
1$:     SJP     FREAD
        BCS     2$
        PSH     A
        SJP     NXPTR
        POP     A
        SJP     PUTB
        SJP     COUNT
        BCS     1$
        REC
2$:     RTN
CMPB:   PSH     A
        LDA     #(VMEM)
        BZS     1$
        POP     A
        CPA     #(X)
        RTN
1$:     POP     A
        CPA     (X)
        RTN
RDBLKV: LDA     #(VMODE)
        CPI     A,#1
        BZR     RDBLK
        SJP     SETBLK
1$:     SJP     FREAD
        BCS     2$
        PSH     A
        SJP     NXPTR
        POP     A
        SJP     CMPB
        BZR     3$
        SJP     COUNT
        BCS     1$
        REC
2$:     RTN
3$:     LDI     A,#EVERFY
        SEC
        RTN

; =============================================================
; DIR: the volume label, one file for each ENTER or cursor down, the free
; blocks. With no program in memory, these lines become a program.
; =============================================================
CDIR:   LDI     A,#0
        SJP     BEGIN
        ENDST   SYNT3
        PSH     Y
        SJP     FMOUNT
        BCS     4$
        VMJ1    0x14                    ; C = 0: no program
        BCS     5$
        JMP     DIRPRG
5$:     SJP     LABLIN
        BCS     4$
        SJP     SHOW
        BCS     3$
        SJP     FLIST
        BCS     4$
1$:     SJP     FNEXT
        BCS     2$
        SJP     ENTLIN
        SJP     SHOW
        BCS     3$
        BCH     1$
2$:     CPI     A,#EEOF
        BZR     4$
        SJP     FRELIN
        SJP     SHOW
3$:     .db     0xF2
        JMP     DONE
4$:     JMP     FAIL
SYNT3:  .db     0xE4

; The lines as program lines 0, 1, ...: the names and the last words in quotes.
; VHDR: the last address that the end mark can have, then the place of the
; first quote and the length of the line. VCN = line number, VPTR = place.
DIRPRG: SJP     0xDFD9                  ; X = program start, U = room - 1
        BCR     8$
        SJP     SETVST
        LDA     XH
        STA     #(VPTR)
        LDA     XL
        STA     #(VPTR+1)
        REC
        LDA     XL
        ADC     UL
        STA     #(VHDR+1)
        LDA     XH
        ADC     UH
        STA     #(VHDR)
        LDI     A,#0
        STA     #(VCN)
        STA     #(VCN+1)
        SJP     LABLIN
        BCS     9$
        LDI     UH,#0
        SJP     PRGLIN
        BCS     8$
        SJP     FLIST
        BCS     9$
1$:     SJP     FNEXT
        BCS     2$
        SJP     ENTLIN
        LDI     UH,#6
        SJP     PRGLIN
        BCS     8$
        BCH     1$
2$:     CPI     A,#EEOF
        BZR     9$
        SJP     FRELIN
        LDI     UH,#10
        LDA     #(LINE+10)
        CPI     A,#0x42                 ; "BLOCKS FREE", else no number
        BZS     3$
        LDI     UH,#0
3$:     SJP     PRGLIN
        BCS     8$
        LDA     #(VPTR)
        STA     UH
        LDA     #(VPTR+1)
        STA     UL
        SJP     PRGEND
        LDI     A,#1
        STA     (0x79F4)                ; CSIZE 1, for the CE-150
        JMP     DONE
8$:     LDI     A,#EMEM
9$:     PSH     A                       ; no program stays
        LDA     #(VSTA)
        STA     UH
        LDA     #(VSTA+1)
        STA     UL
        SJP     PRGEND
        POP     A
        JMP     FAIL

; LINE as the next program line, with quotes from column UH. C = 1: no room
PRGLIN: LDA     UH
        STA     #(VHDR+2)
        SJP     LINLEN
        STA     #(VHDR+3)
        LDA     #(VPTR+1)               ; X = where the end mark would go
        REC
        ADC     #(VHDR+3)
        STA     XL
        LDA     #(VPTR)
        ADI     A,#0
        STA     XH
        LDI     A,#6                    ; number, length, two quotes, 0D
        ADR     X
        SEC
        LDA     #(VHDR+1)
        SBC     XL
        LDA     #(VHDR)
        SBC     XH
        BCS     1$
        SEC
        RTN
1$:     LDA     #(VPTR)
        STA     XH
        LDA     #(VPTR+1)
        STA     XL
        LDA     #(VCN)
        SIN     X
        LDA     #(VCN+1)
        SIN     X
        LDA     #(VHDR+3)
        REC
        ADI     A,#3
        SIN     X
        YP      LINE
        LDA     #(VHDR+2)               ; what comes before the quote
        SJP     PUTTXT
        LDI     A,#0x22
        SIN     X
        LDA     #(VHDR+3)
        SEC
        SBC     #(VHDR+2)
        SJP     PUTTXT
        LDI     A,#0x22
        SIN     X
        LDI     A,#0x0D
        SIN     X
        LDA     XH
        STA     #(VPTR)
        LDA     XL
        STA     #(VPTR+1)
        ADI     #(VCN+1),#1
        BCR     2$
        ADI     #(VCN),#1
2$:     REC
        RTN

; Copy A characters from Y in ME1 to X in ME0
PUTTXT: CPI     A,#0
        BZS     2$
        DEC     A
        STA     UL
1$:     LDA     #(Y)
        INC     Y
        SIN     X
        LOP     .+2-1$
2$:     RTN

; LINE = volume label. C = 1: error, code in A
LABLIN: SJP     FLABEL
        BCS     1$
        SJP     CLRLIN
        XP      VENT
        YP      LINE
        LDI     UL,#10
        SJP     COPY
        REC
        RTN
1$:     CPI     A,#EEOF
        BZR     3$
        SJP     CLRLIN
        XP      TNONAM
        YP      LINE
        LDI     UL,#6
2$:     LDA     (X)                     ; X in the ROM, Y in ME1
        STA     #(Y)
        INC     X
        INC     Y
        LOP     .+2-2$
        REC
        RTN
3$:     SEC
        RTN
TNONAM: .ascii  "NO NAME"

; Show LINE and wait for a key. C = 0: ENTER or cursor down
SHOW:   SJP     LINOUT
        .db     0xF2
        LDI     UH,#>(OLINE)
        LDI     UL,#<(OLINE)
        LDI     XL,#24
        SJP     0xED3B
        SJP     0xE243
        BCS     1$
        CPI     A,#0x0D
        BZS     2$
        CPI     A,#0x0A
        BZS     2$
        SEC
        RTN
1$:     ANI     #(0xF00B),#0xFD         ; BREAK key: clear its flag
        SEC
        RTN
2$:     REC
        RTN

; =============================================================
; DCMD "S:name"   "R:new=old"   "C:new=old"   "I"
; A fault of the command gives no ERROR: it is the result that DSTAT$ reads.
; The text stays in the string memory of BASIC: VPTR points to it.
; =============================================================
CDCMD:  LDI     A,#1
        SJP     BEGIN
        SJP     GETTXT                  ; X = text, UL = length
        CPI     UL,#0
        BZS     11$
        CPI     UL,#41
        BCS     11$
        LDA     XH
        STA     #(VPTR)
        LDA     XL
        STA     #(VPTR+1)
        LDA     UL
        STA     #(VCN+1)
        ENDST   SYNT3
        PSH     Y
        SJP     FMOUNT
        BCS     10$
        LDA     #(VPTR)
        STA     XH
        LDA     #(VPTR+1)
        STA     XL
        LDA     (X)
        ANI     A,#0xDF
        CPI     A,#0x49                 ; I
        BZS     9$
        PSH     A
        ; skip to the colon
        LDA     #(VCN+1)
        STA     UL
4$:     DEC     UL
        BCR     12$
        LIN     X
        CPI     A,#0x3A
        BZR     4$
        POP     A
        CPI     A,#0x53                 ; S
        BZR     5$
        LDI     A,#1
        STA     #(VWLD)
        YP      VNAME
        SJP     PARSE
        BCS     10$
        SJP     FDELV
        BCS     10$
        LDA     #(VDEL)
        STA     #(VSTX)
        LDI     A,#0xFF                 ; result: files deleted
        STA     #(VSTAT)
        BCH     9$
5$:     STA     #(VTYP)
        CPI     A,#0x43                 ; C
        BZS     14$
        CPI     A,#0x52                 ; R
        BZR     11$
14$:
        PSH     X                       ; length up to the =
        LDI     UH,#0
6$:     DEC     UL
        BCR     13$
        LIN     X
        CPI     A,#0x3D
        BZS     7$
        INC     UH
        BCH     6$
7$:     STX     Y
        POP     X
        PSH     Y                       ; the old name
        LDA     UL
        PSH     A
        LDA     UH
        STA     UL
        LDI     A,#0
        STA     #(VWLD)
        YP      VNAM2
        SJP     PARSE
        POP     A                       ; keeps C
        POP     X
        STA     UL
        LDA     #(VSTAT)                ; A = the code of a bad name
        BCS     10$
        YP      VNAME
        SJP     PARSE
        BCS     10$
        LDA     #(VTYP)
        CPI     A,#0x43
        BZS     15$
        SJP     FRENV
        BCS     10$
9$:     JMP     DONE
15$:    SJP     FCOPY
        BCR     9$
10$:    STA     #(VSTAT)
        BCH     9$
12$:    POP     A
        BCH     11$
13$:    POP     X
11$:    LDI     A,#ECMDU
        BCH     10$

; Copy the file VNAME to the new file VNAM2, a sector at a time. The FAT
; routines hold one open file, so the state of the other one waits in VSWAP.
; C = 1: error, code in A
FCOPY:  SJP     FOPENV
        BCS     9$
        XP      VSIZE                   ; VNUM = bytes left
        YP      VNUM
        LDI     UL,#3
        SJP     COPY
        SJP     SWAP                    ; the old file waits
        XP      VNAM2
        SJP     CPNAME
        SJP     FNEWV
        BCS     9$
        LDI     A,#1
        STA     #(VMEM)
1$:     LDA     #(VNUM)                 ; U = bytes of this pass, at most 512
        ORA     #(VNUM+1)
        BZR     2$
        LDA     #(VNUM+2)
        CPI     A,#2
        BCS     2$
        STA     UH
        ORA     #(VNUM+3)
        BZS     7$
        LDA     #(VNUM+3)
        STA     UL
        BCH     3$
2$:     LDI     UH,#2
        LDI     UL,#0
3$:     SEC
        LDA     #(VNUM+3)
        SBC     UL
        STA     #(VNUM+3)
        LDA     #(VNUM+2)
        SBC     UH
        STA     #(VNUM+2)
        LDA     #(VNUM+1)
        SBI     A,#0
        STA     #(VNUM+1)
        LDA     #(VNUM)
        SBI     A,#0
        STA     #(VNUM)
        DEC     U
        SJP     SWAP                    ; read the old file
        PSH     U
        XP      CBUF
        SJP     RDBLK
        POP     U
        BCS     8$
        SJP     SDENDE                  ; leave no sector open
        BCS     8$
        SJP     SWAP                    ; write the new file
        XP      CBUF
        SJP     WRBLK
        BCS     8$
        BCH     1$
7$:     SJP     FWCLOS
        BCS     8$
9$:     RTN
8$:     STA     #(VSTAT)
        SJP     FWABRT
        LDA     #(VSTAT)
        SEC
        RTN

; Exchange the state of the open file with VSWAP. Keeps U.
SWAP:   PSH     U
        XP      VCLUS                   ; VCLUS, VSIZE and VLEFT follow each other
        YP      VSWAP
        LDI     UL,#11
1$:     SJP     SWAPB
        INC     X
        INC     Y
        LOP     .+2-1$
        XP      VSECN
        SJP     SWAPB
        INC     Y
        XP      VFST
        SJP     SWAPB
        POP     U
        RTN
SWAPB:  LDA     #(X)
        STA     UH
        LDA     #(Y)
        STA     #(X)
        LDA     UH
        STA     #(Y)
        RTN

; =============================================================
; DIR$ n: line n of DIR. 0 = volume label, number of files + 1 = free
; blocks, above that ""
; =============================================================
FDIR:   TOU     0, FERRU
        LDA     UH
        STA     #(VCN)
        LDA     UL
        STA     #(VCN+1)
        SJP     FBEGIN
        SJP     MOUNTN
        BCS     FFAIL
        LDA     #(VCN)
        ORA     #(VCN+1)
        BZR     2$
        SJP     LABLIN
        BCS     FFAIL
        BCH     6$
2$:     SJP     FLIST
        BCS     FFAIL
3$:     SJP     FNEXT
        BCS     4$
        ADI     #(VCN+1),#0xFF
        BCS     5$
        ADI     #(VCN),#0xFF
5$:     LDA     #(VCN)
        ORA     #(VCN+1)
        BZR     3$
        SJP     SDENDE                  ; leave no sector open
        BCS     FFAIL
        SJP     ENTLIN
        BCH     6$
4$:     CPI     A,#EEOF
        BZR     FFAIL
        LDA     #(VCN)                  ; one more than the files?
        BZR     7$
        LDA     #(VCN+1)
        CPI     A,#1
        BZR     7$
        SJP     FRELIN
6$:     SJP     LINLEN
        BCH     RETSTR
7$:     SJP     CLRLIN
        BCH     6$

; Return the text at X in ME1, length A, as the value of a function: copy it
; to the string buffer of BASIC. Uses the two halves of the copy routine of
; the system ROM. Y is the program pointer.
RETSTR: PSH     Y
        SJP     0xDFB4                  ; room for A bytes: Y, UL = A
        BCS     9$                      ; UH = error number
        LDA     UL
        BZS     3$
        PSH     U
        DEC     UL
1$:     LDA     #(X)
        STA     (Y)
        INC     X
        INC     Y
        LOP     .+2-1$
        POP     U
3$:     SJP     0xDFC5                  ; AR-X = that string
        POP     Y
        LDI     UH,#0
        RTN
9$:     POP     Y
FERRU:  RTN

; Function error with FAT code A
FFAIL:  SJP     ERRNUM
        RTN

SDENDE: SJP     ENTER
        SJP     SDEND
        REC
        RTN

; Mount unless it is done
MOUNTN: LDA     #(VMNT)
        BZS     1$
        REC
        RTN
1$:     JMP     FMOUNT

; =============================================================
; DFRE: free blocks of 256 bytes, -1 if the card does not say
; =============================================================
FDFRE:  SJP     FBEGIN
        SJP     MOUNTN
        BCS     FFAIL
        SJP     FREEBL
        PSH     A
        SJP     TOBCD
        .db     0xEC                    ; AR-X = 0
        LDI     YH,#0x7A
        LDI     YL,#0x02
        XP      VBCD
        LDI     UL,#4
1$:     LDA     #(X)                    ; X in ME1, Y in the system RAM
        STA     (Y)
        INC     X
        INC     Y
        LOP     .+2-1$
        LDI     A,#9                    ; 10 digits before the point
        STA     (0x7A00)
        LDI     YH,#0x7A
        LDI     XH,#0x7A
        .db     0xE8
        POP     A
        CPI     A,#0
        BZR     2$
        .db     0xEC                    ; -1
        LDI     A,#0x80
        STA     (0x7A01)
        LDI     A,#0x10
        STA     (0x7A02)
2$:     LDI     UH,#0
        RTN

; VNUM = free blocks, A = 1; A = 0 if the card does not say
FREEBL: LDA     #(VFREE)
        CPI     A,#0xFF
        BZR     1$
        LDI     A,#0
        RTN
1$:     XP      VFREE
        YP      VNUM
        LDI     UL,#3
        SJP     COPY
        LDA     #(VSPC)
        SHL                             ; blocks of one cluster
        STA     UH
2$:     LDA     UH
        SHR
        BZS     3$
        STA     UH
        XP      VNUM+3
        SJP     SHL32
        BCH     2$
3$:     LDI     A,#1
        RTN

; =============================================================
; DSTAT$: result of the last command, "nn,text,xx,00". xx = the number of
; files deleted, else 00
; =============================================================
FDSTAT: SJP     CLRLIN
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
        JMP     RETSTR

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
        .db     0xFF,1
        .asciz  ",FILES SCRATCHED,"

; =============================================================
; Common parts
; =============================================================

; Start of a command, A = 1 if it writes. DSTAT$ becomes "OK".
BEGIN:  STA     #(VOP)
        LDI     A,#0
        STA     #(VSTAT)
        STA     #(VBEG)
        STA     #(VMEM)
        RTN
FBEGIN: LDI     A,#0
        BCH     BEGIN

; End a command with FAT code A: ERROR 128 to 132. Y is on the stack.
FAIL:   SJP     ERRNUM
        POP     Y
        .db     0xE0

; UH = BASIC error number of code A, and VSTAT = A
ERRNUM: STA     #(VSTAT)
        LDI     UH,#132                 ; not ready
        CPI     A,#ECMD+1
        BCR     1$
        CPI     A,#ENOVOL
        BZS     1$
        CPI     A,#ENOMNT
        BZS     1$
        LDI     UH,#129                 ; not enough memory
        CPI     A,#EMEM
        BZS     1$
        LDI     UH,#128                 ; difference, wrong type
        BCS     1$
        LDI     UH,#130                 ; reading
        LDA     #(VOP)
        BZS     1$
        LDI     UH,#131                 ; writing
1$:     RTN

; VTYP = 1 after the letter M, 2 after I (but not the variables M$ and I$)
GETM:   LDI     A,#0
        STA     #(VTYP)
        NEXTCH  0x4D, 1$
        LDI     A,#1
        BCH     2$
1$:     THISCH  0x49, 4$
        LDI     A,#2
2$:     PSH     A
        LDA     (Y)
        CPI     A,#0x24
        BZS     3$
        POP     A
        STA     #(VTYP)
        RTN
3$:     POP     A
        DEC     Y
        RTN
4$:     .db     0xC6
        RTN

; VMEM for the data of the file: ME1 for the I form
BODMEM: LDA     #(VTYP)
        SHR
        STA     #(VMEM)
        RTN

; File name to VNAME. GETNAW allows * and ?.
GETNAW: LDI     A,#1
        BCH     GETNA1
GETNAM: LDI     A,#0
GETNA1: STA     #(VWLD)
        SJP     GETTXT
        PSH     Y
        YP      VNAME
        SJP     PARSE
        POP     Y
        BCS     1$
        RTN
1$:     SJP     ERRNUM
        .db     0xE0

; Text expression: X = address, UL = length
GETTXT: EXPR    2$
        LDI     UH,#17
        LDA     (0x7A04)
        CPI     A,#0xC1
        BCR     2$
        .db     0xDC
        RTN
2$:     .db     0xE0

; LINE = free blocks
FRELIN: SJP     CLRLIN
        SJP     FREEBL
        BZS     1$
        SJP     NUMTXT
        XP      NUMT+1
        YP      LINE
        LDI     UL,#8
        SJP     COPY
        XP      TBFREE
        YP      LINE+9
        LDI     UL,#11
        BCH     2$
1$:     XP      TEND
        YP      LINE
        LDI     UL,#10
2$:     LDA     (X)                     ; X in the ROM, Y in ME1
        STA     #(Y)
        INC     X
        INC     Y
        LOP     .+2-2$
        RTN
TBFREE: .ascii  " BLOCKS FREE"
TEND:   .ascii  "END OF LIST"
