# ROM of the microSD interface for the PC-1500

The LH5801 program of the interface: the card protocol, FAT32 and the BASIC commands. The hardware, the specification and the RTL are in [pc1500/devices/microsd1500](../pc1500/devices/microsd1500/README.md). The Sail model is `sail5801 --microsd`.

## Build

```sh
make
```

It assembles `rom/microsd1500.asm` with `as5801` and writes the two 8 KB banks to `../lhconf/rom/microsd1500/`. It prints the bytes used in each bank. Bank 0 holds the card protocol, FAT32 and the commands for programs and memory. Bank 1 holds the data files and the variables. The entry points, the keyword table and the bank switch routines are in both banks.

After a change, generate the VHDL package again. See the README of the device.

## Files

| File | Content |
|---|---|
| `rom/microsd1500.asm` | Bank 0: the entry points and the other files |
| `rom/bank1.asm` | Bank 1: data files, `DSAVE V`, `DLOAD V`, `DSTAT$` |
| `rom/vars.inc` | Variables, codes and macros of both banks |
| `rom/header.asm` | Keyword table and bank switch routines, at 9000H |
| `rom/basic.asm`, `text.asm` | The BASIC commands |
| `rom/sdcard.asm`, `sdfat.asm` | Card start-up, mount, list, open, read |
| `rom/sdwrite.asm` | Create, write, delete and rename files |
| `rom/config.inc` | Addresses of the ROM, the LH5810 and the RAM |
| `rom/limits.inc` | Limits of the waiting loops |
| `rom/test_main.asm` | Test program for `tb_rom.vhd` |
| `tools/mkrom.py` | Intel HEX to the two bank images, and the addresses that bank 1 needs |
| `tools/test_fat32.py` | Makes FAT32 volumes, runs `tb_rom`, compares the files |

## Entry points for machine code

Each entry is 4 bytes, from 8000H, in both banks. Call it with `SJP` and PV = 0.

| Address | Name | Use |
|---|---|---|
| 8000H | `FMOUNT` | Start the card and find the volume |
| 8004H | `FOPEN` | X = name of 11 characters: open a file |
| 8008H | `FREAD` | Next byte in A |
| 800CH | `FCLOSE` | Close the file |
| 8010H | `FLIST` | Start a listing of the root folder |
| 8014H | `FNEXT` | Next folder entry, at X in ME1 |
| 8018H | `FNEW` | X = name: create a file |
| 801CH | `FWRITE` | Write the byte in A |
| 8020H | `FWCLOS` | End the new file. Only now it is in the folder |
| 8024H | `FWABRT` | Give the new file up after an error of `FWRITE` or `FWCLOS` |
| 8028H | `FDEL` | X = name, `?` matches any character: delete |
| 802CH | `FRENAM` | X = old name, Y = new name: rename |

C = 0 is success. C = 1 is an error, with the code in A. A, X, Y and U are not preserved. Names are in ME0, upper case, padded with spaces, without a dot.

## Limits

- Root folder, 8.3 names.
- The entry points for machine code have one file open for reading and one new file. They use the sector buffer of the data files: call `CLOSE` in BASIC before.
- `DSAVE` does not replace a file.
