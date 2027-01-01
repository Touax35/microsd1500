; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; Test program for pc1500/devices/microsd1500/tb/tb_rom.vhd. It runs at C000H and
; calls the entry points of the ROM (rom/microsd1500.asm) for each command that
; the testbench puts in MCMD, then clears MCMD.
        .lh5801
        .include "config.inc"
MCMD    = 0x7100        ; 1 mount, 2 open, 3 read, 4 close, 5 list, 6 next, 7 new,
                        ; 8 write, 9 end of the new file, 10 abort, 11 delete, 12 rename
MERR    = 0x7101
MCNT    = 0x7102        ; 2 bytes: how often to read, write or list, negated
MSIZE   = 0x7104        ; 4 bytes
MNAME   = 0x7108        ; 11 bytes
MNAM2   = 0x7120        ; 11 bytes
MPTR    = 0x712C        ; 2 bytes
MDATA   = 0x7200        ; the bytes to write
OUTPRT  = 0xD000        ; ME1: bytes written here are the output
; Entry points
FMOUNT  = ROMORG+0x00
FOPEN   = ROMORG+0x04
FREAD   = ROMORG+0x08
FCLOSE  = ROMORG+0x0C
FLIST   = ROMORG+0x10
FNEXT   = ROMORG+0x14
FNEW    = ROMORG+0x18
FWRITE  = ROMORG+0x1C
FWCLOS  = ROMORG+0x20
FWABRT  = ROMORG+0x24
FDEL    = ROMORG+0x28
FRENAM  = ROMORG+0x2C
; Variables of the ROM (ME1), as in rom/sdfat.asm and rom/sdwrite.asm
VSIZE   = VARS+32
VREM    = VARS+44
VMNT    = VARS+57
VFST    = VARS+58
VLST    = VARS+59
FBV     = VARS+144
FBD     = VARS+145
VDEL    = VARS+181
        .area   CODE (ABS)
        .org    0xC000

MAIN:   LDI     S,#0x77FF
        LDI     A,#0                    ; what the ROM does at power-on
        STA     #(VMNT)
        STA     #(VFST)
        STA     #(VLST)
        STA     #(VREM)
        STA     #(VREM+1)
        STA     #(FBV)
        STA     #(FBD)
        STA     (MCMD)
MLOOP:  LDA     (MCMD)
        BZS     MLOOP
        CPI     A,#2
        BZS     DO2
        CPI     A,#3
        BZS     DO3
        CPI     A,#4
        BZS     DO4
        CPI     A,#5
        BZS     DO5
        CPI     A,#6
        BZS     DO6
        CPI     A,#7
        BZS     GO7
        CPI     A,#8
        BZS     GO8
        CPI     A,#9
        BZS     GO9
        CPI     A,#10
        BZS     GO10
        CPI     A,#11
        BZS     GO11
        CPI     A,#12
        BZS     GO12
DO1:    SJP     FMOUNT
        BCH     MDONE
GO7:    JMP     DO7
GO8:    JMP     DO8
GO9:    JMP     DO9
GO10:   JMP     DO10
GO11:   JMP     DO11
GO12:   JMP     DO12
DO2:    LDI     XH,#>(MNAME)
        LDI     XL,#<(MNAME)
        SJP     FOPEN
        BCS     MDONE
        LDA     #(VSIZE)
        STA     (MSIZE)
        LDA     #(VSIZE+1)
        STA     (MSIZE+1)
        LDA     #(VSIZE+2)
        STA     (MSIZE+2)
        LDA     #(VSIZE+3)
        STA     (MSIZE+3)
        JMP     MOK
DO3:    SJP     FREAD
        BCS     MDONE
        STA     #(OUTPRT)
        SJP     COUNT
        BCR     DO3
        JMP     MOK
DO4:    SJP     FCLOSE
        BCH     MDONE
DO5:    SJP     FLIST
        BCH     MDONE
DO6:    SJP     FNEXT
        BCS     MDONE
        LDI     UL,#10
1$:     LDA     #(X)
        STA     #(OUTPRT)
        INC     X
        LOP     .+2-1$
        SJP     OUTSIZ
        SJP     COUNT
        BCR     DO6
        JMP     MOK
MDONE:  BCS     MEND
MOK:    LDI     A,#0
MEND:   STA     (MERR)
        LDI     A,#0
        STA     (MCMD)
        JMP     MLOOP

DO7:    LDI     XH,#>(MNAME)
        LDI     XL,#<(MNAME)
        SJP     FNEW
        BCH     MDONE
DO8:    LDI     A,#>(MDATA)
        STA     (MPTR)
        LDI     A,#<(MDATA)
        STA     (MPTR+1)
1$:     LDA     (MPTR)
        STA     XH
        LDA     (MPTR+1)
        STA     XL
        LDA     (X)
        SJP     FWRITE
        BCS     MDONE
        ADI     (MPTR+1),#1
        BCR     2$
        ADI     (MPTR),#1
2$:     SJP     COUNT
        BCR     1$
        JMP     MOK
DO9:    SJP     FWCLOS
        BCH     MDONE
DO10:   SJP     FWABRT
        BCH     MDONE
DO11:   LDI     XH,#>(MNAME)
        LDI     XL,#<(MNAME)
        SJP     FDEL
        BCS     MDONE
        LDA     #(VDEL)
        STA     (MSIZE)
        JMP     MOK
DO12:   LDI     XH,#>(MNAME)
        LDI     XL,#<(MNAME)
        LDI     YH,#>(MNAM2)
        LDI     YL,#<(MNAM2)
        SJP     FRENAM
        JMP     MDONE

COUNT:  ADI     (MCNT+1),#1             ; C = 1 when done
        BCR     1$
        ADI     (MCNT),#1
1$:     RTN

OUTSIZ: LDI     XH,#>(VSIZE)
        LDI     XL,#<(VSIZE)
        LDI     UL,#3
1$:     LDA     #(X)
        STA     #(OUTPRT)
        INC     X
        LOP     .+2-1$
        RTN

        .org    0xFFFE
        .db     >(MAIN),<(MAIN)
