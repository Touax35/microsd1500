#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Lionel Tchernatinsky (lionel@tchernatins.ky)
"""Turn the Intel HEX file of bank 0 into the two 8 KB ROM images and check them.

Usage: mkrom.py microsd1500.hex low.bin high.bin

Bank 1 gets the entry points and the keyword table with its stubs: the system
ROM can call with PU set.
"""
import sys

ORG, SIZE = 0x8000, 0x2000
ENTRIES = (0x0000, 0x0030)          # offsets that bank 1 copies
TABLE = (0x1000, 0x1100)


def main(hexfile, lowfile, highfile):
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
                sys.exit(f"byte outside of the ROM at {addr + i:04X}H")
            if used[pos]:
                sys.exit(f"two bytes for the same address {addr + i:04X}H")
            rom[pos], used[pos] = byte, True
    for page in range(0, SIZE, 0x800):
        if (rom[page] == 0x55) != (page == TABLE[0]):
            sys.exit(f"wrong first byte at {ORG + page:04X}H: {rom[page]:02X}H")
    high = bytearray(b"\xff" * SIZE)
    for a, b in (ENTRIES, TABLE):
        high[a:b] = rom[a:b]
    open(lowfile, "wb").write(rom)
    open(highfile, "wb").write(high)
    print(f"{lowfile}: {sum(used)} bytes used of {SIZE}")


main(*sys.argv[1:])
