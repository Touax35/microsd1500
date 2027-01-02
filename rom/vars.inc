; SPDX-License-Identifier: GPL-3.0-or-later
; Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
; Error codes, registers, variables and macros, for both banks

; Error codes
ENOCRD  = 0x01          ; no card
EBADCD  = 0x02          ; card cannot be used
EINITO  = 0x03          ; card start-up timeout
ECMD    = 0x04          ; read command refused
ETOKTO  = 0x05          ; no data from the card
ETOKEN  = 0x06          ; card reported a read error
ECRC    = 0x07          ; data CRC wrong
ENOVOL  = 0x10          ; no FAT32 volume
ENOMNT  = 0x11          ; not mounted
ENOFIL  = 0x12          ; file not found
ENOTOP  = 0x13          ; no open file, or no listing
EEOF    = 0x14          ; end of file or listing
ECHAIN  = 0x15          ; damaged cluster chain

; LH5810 registers (ME1)
IOPC    = IO+0x08
IOMSK   = IO+0x0A
IODDA   = IO+0x0C
IODDB   = IO+0x0D
IOPA    = IO+0x0E
IOPB    = IO+0x0F

; Variables. 32-bit values have the high byte first.
VARG    = VARS+0        ; 4  command argument
VLBA    = VARS+4        ; 4  sector number
VPART   = VARS+8        ; 4  first sector of the volume
VFAT    = VARS+12       ; 4  first sector of the FAT
VDATA   = VARS+16       ; 4  sector where cluster 0 would be
VROOT   = VARS+20       ; 4  first cluster of the root folder
VMAXCL  = VARS+24       ; 4  last cluster of the volume
VCLUS   = VARS+28       ; 4  current cluster
VSIZE   = VARS+32       ; 4  file size
VLEFT   = VARS+36       ; 4  bytes left in the file, negated
VTMP    = VARS+40       ; 4
VREM    = VARS+44       ; 2  bytes left in the sector, negated; 0 = none open
VTMO    = VARS+46       ; 2  timeout counter
VDCNT   = VARS+48       ; 2  folder sectors left, negated
VSP     = VARS+50       ; 2  S to restore on an error
VSPC    = VARS+52       ; 1  sectors per cluster
VSECN   = VARS+53       ; 1  next sector in the cluster
VCMD    = VARS+54       ; 1
VHC     = VARS+55       ; 1  40 = card addressed in sectors, 00 = in bytes
VV2     = VARS+56       ; 1  40 = version 2 card, 00 = version 1
VMNT    = VARS+57       ; 1  1 = mounted
VFST    = VARS+58       ; 1  0 = no file, 1 = open, 2 = at the end
VLST    = VARS+59       ; 1  1 = listing started
VERR    = VARS+60       ; 1
VFLAG   = VARS+61       ; 1
VOFF    = VARS+62       ; 1
VNAME   = VARS+64       ; 11
VENT    = VARS+80       ; 32 folder entry
VPRV    = VARS+112      ; 4  cluster before VCLUS
VFATSZ  = VARS+116      ; 4  sectors in one FAT
VHINT   = VARS+120      ; 4  where the search for a free cluster starts
VFREE   = VARS+124      ; 4  free clusters, FFFFFFFF = not known
VFSI    = VARS+128      ; 4  FSInfo sector, 0 = none
VSLBA   = VARS+132      ; 4  sector of the first free folder entry
VPOS    = VARS+136      ; 2  place of the entry in VENT in its sector (VLBA)
VSOFF   = VARS+138      ; 2  place of the first free folder entry
VNFAT   = VARS+140      ; 1  number of FATs
VXFLG   = VARS+141      ; 1  bit 7 = the FATs are not copies of each other
VSLF    = VARS+142      ; 1  1 = VSLBA and VSOFF are set
VSKIP   = VARS+143      ; 1  attributes of the entries that NXTENT skips
FBV     = VARS+144      ; 1  1 = FBUF holds sector FBLBA
FBD     = VARS+145      ; 1  1 = FBUF is a changed FAT sector, not yet written

        .macro  XP      where           ; X = address
        LDI     XH,#>(where)
        LDI     XL,#<(where)
        .endm
        .macro  YP      where           ; Y = address
        LDI     YH,#>(where)
        LDI     YL,#<(where)
        .endm

ECMDW   = 0x08          ; write command refused
EWRITE  = 0x09          ; the card did not write, or the data read back differs
EEXIST  = 0x16          ; the name is in use
EFULL   = 0x17          ; no free cluster
EROFS   = 0x18          ; the FATs are not copies of each other

VNEW    = VARS+146      ; 4  cluster
VVAL    = VARS+150      ; 4  value of a FAT entry
VCNT    = VARS+154      ; 4
FBLBA   = VARS+158      ; 4  sector in FBUF
VSAV    = VARS+162      ; 4
VWCL    = VARS+166      ; 4  first cluster of the file
VHINT0  = VARS+170      ; 4  VHINT and VFREE before the file
VFREE0  = VARS+174      ; 4
VWPOS   = VARS+178      ; 2  bytes in BUF
VBP     = VARS+180      ; 1  page of the buffer to write
VDEL    = VARS+181      ; 1
VBYT    = VARS+182      ; 1
VOPOS   = VARS+183      ; 2
VNAM2   = VARS+185      ; 11

ENAME   = 0x19          ; bad file name
ECMDU   = 0x1A          ; unknown DCMD command
EMEM    = 0x1B          ; not enough memory
EVERFY  = 0x1C          ; difference found by DVERIFY
ETYPE   = 0x1D          ; not a file of this type, or damaged
EREC    = 0x1E          ; record not present
EOVFL   = 0x1F          ; text longer than the rest of the record
EWOPEN  = 0x20          ; the file is open for writing

VSTAT   = VARS+196      ; 1  result of the last command, for DSTAT$
VSTX    = VARS+197      ; 1  files deleted
VOP     = VARS+198      ; 1  1 = the command writes
VTYP    = VARS+199      ; 1  0 program, 1 M (ME0), 2 I (ME1), 3 P, 4 V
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
CBUF    = BUF           ; the sector of a copy: FWRITE puts each byte where it is
; Data files (bank 1)
VBNK    = VARS+318      ; 1  1 = THROW returns to bank 1
VGEN    = VARS+319      ; 1  counts the mounts
NOPN    = VARS+320      ; 1  number of entries of FTAB in use
BFV     = VARS+321      ; 1  1 = BUF holds sector BLBA
BFD     = VARS+322      ; 1  1 = BUF is changed, not yet written
BRDY    = VARS+323      ; 1  1 = BUF holds the sector of FPOS
BLBA    = VARS+324      ; 4
VFNO    = VARS+328      ; 1  file number
VWR     = VARS+329      ; 1  1 = GETSEC may add clusters
VTCH    = VARS+330      ; 1  1 = the statement wrote to the record
VCH     = VARS+331      ; 1
VT1     = VARS+332      ; 4
VCIX    = VARS+336      ; 4  number of the cluster in the chain
VMSK    = VARS+340      ; 1
VSTO    = VARS+341      ; 1  VSTAT before the statement
VLEN    = VARS+342      ; 1
VREC    = VARS+343      ; 2
CMDB    = VARS+345      ; 41 text for the command channel
; The open file of the statement, and FTAB: 10 files of 48 bytes
FCTX    = VARS+388
FFLG    = FCTX+0        ; 1  80 in use, 40 failed, 20 read-only, 10 command channel,
                        ;    1 read, 2 write, 4 relative
FCHN    = FCTX+1        ; 1  channel
FTYP    = FCTX+2        ; 1  letter of the type
FMOD    = FCTX+3        ; 1  letter of the mode
FREC    = FCTX+4        ; 1  record length
FGEN    = FCTX+5        ; 1  VGEN when it was opened
FDOF    = FCTX+6        ; 2  place of the folder entry in its sector
FDLB    = FCTX+8        ; 4  sector of the folder entry
FCL1    = FCTX+12       ; 4  first cluster, 0 = none
FSIZ    = FCTX+16       ; 4  size
FPOS    = FCTX+20       ; 4  position
FCLC    = FCTX+24       ; 4  a cluster of the chain, 0 = none
FCLI    = FCTX+28       ; 4  its number in the chain
FNAM    = FCTX+32       ; 11
FMDF    = FCTX+43       ; 1  1 = the folder entry is out of date
FREN    = FCTX+44       ; 4  end of the record
FTAB    = VARS+0x200
FNUM    = 10
; DSAVE V and DLOAD V
VCOD    = VARS+436      ; 1  kind of variable, then the 5 bytes before its data
VVH     = VARS+437      ; 5
VVA     = VARS+442      ; 2  address of the data
VVN     = VARS+444      ; 2  number of bytes
VVF     = VARS+446      ; 6  the same 6 bytes from the file
VTOT    = VARS+452      ; 2
VSEG    = VARS+454      ; 1
VREC4   = VARS+456      ; 4  target of GAPFIL
VMAG    = VARS+460      ; 4  TMAG: the RAM was kept
CASFLG  = 0x7879        ; b7: a variable that does not exist is made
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
