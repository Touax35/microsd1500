#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
"""Turn the Intel HEX files of the two banks into two 8 KB ROM images and check them.

Usage: mkrom.py symbols microsd1500.sym common.inc
       mkrom.py microsd1500.hex bank1.hex low.bin high.bin

The system ROM can call with PU at any value. So bank 1 gets the entry points
and the page of the keyword table, with the bank switch routines, from bank 0.
"symbols" writes the addresses of these routines for the source of bank 1.
"""
import re
import sys

ORG, SIZE = 0x8000, 0x2000
ENTRIES = (0x0000, 0x0030)          # offsets that are the same in both banks
TABLE = (0x1000, 0x1240)


def load(hexfile):
    rom = bytearray(b"\xff" * SIZE)
    used = [False] * SIZE
    for line in open(hexfile):
        rec = bytes.fromhex(line.strip()[1:])
        if rec[3] != 0:
            continue
        addr = rec[1] << 8 | rec[2]
        for i, byte in enumerate(rec[4:4 + rec[0]]):
            pos = addr + i - ORG
            if not 0 <= pos < SIZE:
                sys.exit(f"{hexfile}: byte outside of the ROM at {addr + i:04X}H")
            if used[pos]:
                sys.exit(f"{hexfile}: two bytes for the same address {addr + i:04X}H")
            rom[pos], used[pos] = byte, True
    return rom, used


def check(name, rom):
    for page in range(0, SIZE, 0x800):
        if (rom[page] == 0x55) != (page == TABLE[0]):
            sys.exit(f"{name}: wrong first byte at {ORG + page:04X}H: {rom[page]:02X}H")


def symbols(symfile, incfile):
    found = re.findall(r"^\s*(?:\d+ )?(\w+)\s+([0-9A-F]{4}) R",
                       re.sub(r"\|", "\n", open(symfile).read()), re.M)
    common = {n: int(a, 16) for n, a in found if TABLE[0] <= int(a, 16) - ORG < TABLE[1]}
    if "XTHROW" not in common:
        sys.exit(f"{symfile}: no symbols found")
    with open(incfile, "w") as f:
        f.write("; made by tools/mkrom.py: the routines that are in both banks\n")
        f.writelines(f"{n:<8}= 0x{a:04X}\n" for n, a in sorted(common.items(), key=lambda s: s[1]))


def main(hex0, hex1, lowfile, highfile):
    low, used = load(hex0)
    high, used1 = load(hex1)
    for a, b in (ENTRIES, TABLE):
        if any(used1[a:b]):
            sys.exit(f"{hex1}: a byte in the part that both banks share")
        high[a:b] = low[a:b]
    check(hex0, low)
    check(hex1, high)
    open(lowfile, "wb").write(low)
    open(highfile, "wb").write(high)
    print(f"bank 0: {sum(used)} bytes used of {SIZE}")
    print(f"bank 1: {sum(used1) + sum(b - a for a, b in (ENTRIES, TABLE))} bytes used of {SIZE}")


if sys.argv[1] == "symbols":
    symbols(*sys.argv[2:])
else:
    main(*sys.argv[1:])
