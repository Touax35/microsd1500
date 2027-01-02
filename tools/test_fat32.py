#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests the ROM routines (rom/sdfat.asm, rom/sdwrite.asm) on real FAT32 volumes.

Makes volumes with mkfs.fat and mtools, damages some of them, runs
pc1500/devices/microsd1500/tb/tb_rom on each (the cpu5801 CPU, the interface
and a card model) and compares every byte read with the original file. After
the cases that write, the card must pass fsck.fat and hold the expected files.
The ROM of these runs has short waiting loops (limits.inc), so that time-outs
can be simulated. Needs ghdl, dosfstools and mtools, and the repositories
pc1500, cpu5801 and as5801 next to this one.
Usage: tools/test_fat32.py [case ...]     environment: GHDL
"""
import os, random, shutil, struct, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PC1500 = ROOT.parent / "pc1500"
DEV = PC1500 / "devices/microsd1500"
CPU = ROOT.parent / "cpu5801/src"
SIM = ROOT / "build/sim_rom"
OUT = ROOT / "build/fat32"
GHDL = os.environ.get("GHDL") or shutil.which("ghdl") or "/Users/lionel/ghdl/bin/ghdl"
AS = ROOT.parent / "as5801/asxmak/linux/exe/as5801"
LD = AS.with_name("aslink")
CPU_SOURCES = [CPU / f"{n}.vhd" for n in       # library cpu5801
               ("lh5801_Pack", "lh5801_ISA_pkg", "lh5801_Reg", "lh5801_ALU", "lh5801_MCode", "lh5801")]
SOURCES = [PC1500 / "components/rtl" / f"{n}.vhd" for n in ("LH5810_pkg", "LH5810", "LH5801_core")] + \
          [SIM / "microsd1500_rom_pkg.vhd"] + \
          [DEV / n for n in ("rtl/microsd1500_rom.vhd", "rtl/sd_spi_port.vhd", "rtl/sd_image_port.vhd", "rtl/sd_pkg.vhd",
                             "rtl/microsd1500.vhd", "tb/sd_card_model.vhd", "tb/tb_rom.vhd")]
ENV = dict(os.environ, MTOOLS_SKIP_CHECK="1")


def sh(*args, **kw):
    subprocess.run([str(a) for a in args], check=True, env=ENV, stdout=subprocess.DEVNULL,
                   stderr=subprocess.PIPE, **kw)


def data(name, n):
    return random.Random(name).randbytes(n)


def dir_name(name):
    base, _, ext = name.partition(".")
    return (base.ljust(8) + ext.ljust(3)).replace(" ", "_")


class Volume:
    """A FAT volume in a sparse file."""

    def __init__(self, case, mb=40, spc=1, fat=32, fats=2):
        self.dir = OUT / case
        self.dir.mkdir(parents=True, exist_ok=True)
        self.path = self.dir / "vol.img"
        self.path.unlink(missing_ok=True)
        with open(self.path, "wb") as f:
            f.truncate(mb << 20)
        sh("mkfs.fat", "-F", fat, "-s", spc, "-f", fats, "-n", "PC1500", "-i", "15001500", self.path)
        self.files = {}

    def put(self, name, content):
        src = self.dir / "src.bin"
        src.write_bytes(content)
        sh("mcopy", "-o", "-i", self.path, src, "::" + name)
        self.files[name] = content

    def delete(self, name):
        sh("mdel", "-i", self.path, "::" + name)
        del self.files[name]

    def raw(self):
        return bytearray(self.path.read_bytes())


def geometry(img):
    spc, res, nfat = img[13], struct.unpack_from("<H", img, 14)[0], img[16]
    fatsz = struct.unpack_from("<I", img, 36)[0]
    return spc, res * 512, (res + nfat * fatsz) * 512


def find_entry(img, name):
    """Offset of a file's folder entry (root folder in one run of clusters or not)."""
    key = dir_name(name).replace("_", " ").encode()
    at = img.find(key, geometry(img)[2])
    assert at >= 0
    return at


def first_cluster(img, at):
    return struct.unpack_from("<H", img, at + 20)[0] << 16 | struct.unpack_from("<H", img, at + 26)[0]


def fat_get(img, c):
    return struct.unpack_from("<I", img, geometry(img)[1] + 4 * c)[0] & 0x0FFFFFFF


def fat_set(img, c, v):
    struct.pack_into("<I", img, geometry(img)[1] + 4 * c, v)


def chain(img, c):
    out = []
    while 2 <= c < 0x0FFFFFF8:
        out.append(c)
        c = fat_get(img, c)
    return out


def with_mbr(img, lba, ptype=0x0C, slot=0):
    mbr = bytearray(512)
    struct.pack_into("<B3sB3sII", mbr, 446 + 16 * slot, 0, b"\0\0\0", ptype, b"\0\0\0", lba, len(img) // 512)
    mbr[510:512] = b"\x55\xaa"
    return mbr, lba


def write_image(path, img, mbr=None, lba=0):
    zero, n = bytes(512), 0
    with open(path, "w") as f:
        def line(sector, block):
            nonlocal n
            f.write(f"{sector} {bytes(block).hex()}\n")
            n += 1
        if mbr:
            line(0, mbr)
        for i in range(0, len(img), 512):
            if img[i:i + 512] != zero:
                line(lba + i // 512, img[i:i + 512])
    return n


class Listing:
    """Expected result of a listing: these files, in any order."""

    def __init__(self, files):
        self.want = sorted(dir_name(n).replace("_", " ").encode() + struct.pack(">I", len(c))
                           for n, c in files.items())

    def __len__(self):
        return 15 * len(self.want)

    def __eq__(self, got):
        return sorted(got[i:i + 15] for i in range(0, len(got), 15)) == self.want


def list_all(files):
    return [("L 00", None), (f"N {len(files)} 14", Listing(files))]


def write(name, content, err="00"):
    """A new file, in pieces of at most 512 bytes."""
    s = [(f"F {dir_name(name)} 00", None)]
    s += [(f"W {len(content[i:i + 512])} 00 {content[i:i + 512].hex()}", None) for i in range(0, len(content), 512)]
    return s + [(f"E {err}", None)]


def shown(v):
    return {n: c for n, c in v.files.items() if n != "HIDDEN.TXT"}


SIZES = {"EMPTY.DAT": 0, "ONE.B": 1, "S511.BIN": 511, "S512.BIN": 512, "S513.BIN": 513,
         "PROGRAM1.BAS": 3000, "NOEXT": 700}


def standard(v):
    for name, n in SIZES.items():
        v.put(name, data(name, n))
    v.put("A long file name.text", b"long")     # adds long-name entries
    v.files["ALONGF~1.TEX"] = v.files.pop("A long file name.text")
    v.put("HIDDEN.TXT", b"hidden")
    sh("mattrib", "-i", v.path, "+h", "::HIDDEN.TXT")
    sh("mmd", "-i", v.path, "::FOLDER")


def read_all(files):
    s = []
    for name, content in files.items():
        s.append((f"O {dir_name(name)} 00 {len(content)}", None))
        s.append((f"R {len(content)} 14", content))
    return s


# Each case returns (image, mbr, lba, script, generics)
def c_superfloppy():
    v = Volume("superfloppy"); standard(v)
    s = [("O PROGRAM1BAS 11", None), ("L 11", None), ("N 0 13", b""), ("R 0 13", b""), ("C 13", None),
         ("M 00", None)]
    s += read_all(v.files) + list_all(shown(v)) + [("N 0 13", b""), ("R 0 13", b"")]
    s += [("O S513____BIN 00 513", None), ("R 9 00", v.files["S513.BIN"][:10]), ("L 00", None),
          ("R 0 13", b""), ("O ONE_____B__ 00 1", None), ("N 0 13", b"")]
    s += [("O NOTHERE_BAS 12", None), ("R 0 13", b""), ("O FOLDER_____ 12", None),
          ("O PC1500_____ 12", None), ("O PROGRAM1BAX 12", None), ("O PROGRAM2BAS 12", None),
          ("O S513____BIN 00 513", None), ("C 00", None), ("R 0 13", b""), ("M 00", None)]
    s += read_all({"S513.BIN": v.files["S513.BIN"]})
    return v.raw(), None, 0, s, {}


def c_mbr(case="mbr", slot=0, ptype=0x0C, spc=8, mb=300, kind=0, fats=2):
    v = Volume(case, mb=mb, spc=spc, fats=fats); standard(v)
    v.put("BIG.BIN", data("big", 9000))
    img = v.raw()
    return (img, *with_mbr(img, 2048, ptype, slot), [("M 00", None)] + list_all(shown(v)) + read_all(v.files), {"KIND": kind})


def c_mbr_slot3_0b_sdsc_1fat():
    return c_mbr("mbr_slot3_0b_sdsc_1fat", slot=3, ptype=0x0B, spc=1, mb=40, kind=1, fats=1)


def c_fragmented(spc=1, case="fragmented", mb=40):
    v = Volume(case, spc=spc, mb=mb)
    unit = 512 * spc
    # A root folder over several clusters, then holes that the next files fill
    for i in range(40):
        v.put(f"F{i:02}.TMP", data(f"f{i}", unit))
    for i in range(0, 40, 2):
        v.delete(f"F{i:02}.TMP")
    img = v.raw()
    # mcopy allocates after the last cluster: move it back so the holes are used
    fsinfo = struct.unpack_from("<H", img, 48)[0] * 512
    struct.pack_into("<I", img, fsinfo + 492, 2)
    v.path.write_bytes(img)
    v.put("FRAG.BIN", data("frag", 15 * unit + 100))
    v.put("LAST.TXT", data("last", 1000))
    img = v.raw()
    runs = chain(img, first_cluster(img, find_entry(img, "FRAG.BIN")))
    jumps = sum(b != a + 1 for a, b in zip(runs, runs[1:]))
    assert jumps >= 10, f"file is not fragmented: {runs}"
    root = chain(img, struct.unpack_from("<I", img, 44)[0])
    assert spc > 1 or len(root) >= 3, f"folder is too short: {root}"
    keep = {n: v.files[n] for n in ("FRAG.BIN", "LAST.TXT", "F01.TMP", "F39.TMP")}
    return img, None, 0, [("M 00", None)] + list_all(v.files) + read_all(keep) + list_all(v.files) + [("O F00_____TMP 12", None)], {}


def c_fragmented_spc4():
    return c_fragmented(4, "fragmented_spc4", 140)


def c_high_cluster():
    """A file whose cluster numbers need more than 16 bits."""
    v = Volume("high_cluster", mb=60)
    img = v.raw()
    fsinfo = struct.unpack_from("<H", img, 48)[0] * 512
    struct.pack_into("<I", img, fsinfo + 492, 100000)
    v.path.write_bytes(img)
    v.put("HIGH.BIN", data("high", 2000))
    img = v.raw()
    assert first_cluster(img, find_entry(img, "HIGH.BIN")) > 65535
    return img, None, 0, [("M 00", None)] + read_all(v.files), {}


def damaged(case, change):
    v = Volume(case)
    v.put("BAD.BIN", data("bad", 2000)); v.put("GOOD.BIN", data("good", 600))
    img = v.raw()
    c = chain(img, first_cluster(img, find_entry(img, "BAD.BIN")))
    script = change(img, c, v.files)
    return img, None, 0, [("M 00", None)] + script, {}


def c_chain_too_short():
    def f(img, c, files):
        fat_set(img, c[1], 0x0FFFFFFF)
        return [("O BAD_____BIN 00 2000", None), ("R 1024 15", files["BAD.BIN"][:1024])] + \
            read_all({"GOOD.BIN": files["GOOD.BIN"]})
    return damaged("chain_too_short", f)


def c_chain_out_of_range():
    def f(img, c, files):
        fat_set(img, c[0], 0x00FFFFF0)
        return [("O BAD_____BIN 00 2000", None), ("R 512 15", files["BAD.BIN"][:512])]
    return damaged("chain_out_of_range", f)


def c_chain_reserved_bits():
    def f(img, c, files):
        fat_set(img, c[0], 0xF0000000 | c[1])       # the top 4 bits are to be ignored
        return read_all(files)
    return damaged("chain_reserved_bits", f)


def c_first_cluster_free():
    def f(img, c, files):
        struct.pack_into("<H", img, find_entry(img, "BAD.BIN") + 26, 0)
        return [("O BAD_____BIN 00 2000", None), ("R 0 15", b"")]
    return damaged("first_cluster_free", f)


def c_folder_loop():
    def f(img, c, files):
        root = struct.unpack_from("<I", img, 44)[0]
        spc, _, base = geometry(img)
        at = base + (root - 2) * spc * 512
        for i in range(at, at + 512, 32):           # no end mark in the folder
            if img[i] == 0:
                img[i] = 0xE5
        fat_set(img, root, root)
        return [("O NOTHERE_BIN 15", None)] + read_all({"GOOD.BIN": files["GOOD.BIN"]})
    return damaged("folder_loop", f)


def c_read_error():
    """The card reports one read error: the first mount fails, the next one works."""
    v = Volume("read_error"); standard(v)
    return v.raw(), None, 0, [("M 06", None), ("O PROGRAM1BAS 11", None), ("M 00", None)] + \
        read_all(v.files), {"FAULT": 2}


def c_crc_error_mount():
    return Volume("crc_error_mount").raw(), None, 0, [("M 07", None), ("M 00", None)], {"FAULT": 1}


def c_crc_error_file():
    """The second sector of the file is spoiled: its last byte is refused."""
    v = Volume("crc_error_file")
    f = data("crc", 1500)
    v.put("A.BIN", f)
    s = [("M 00", None), ("O A_______BIN 00 1500", None), ("R 1023 07", f[:1023]), ("R 0 13", b"")]
    # Sectors read before: sector 0 (twice), FSInfo, folder, first of the file, FAT
    return v.raw(), None, 0, s + read_all(v.files), {"FAULT": 1, "SKIP": 6}


def c_read_timeout():
    return bytearray(512), None, 0, [("M 05", None), ("M 10", None)], {"FAULT": 6}


def c_start_up_timeout():
    return bytearray(512), None, 0, [("M 03", None)], {"FAULT": 8}


def c_bad_voltage_answer():
    return bytearray(512), None, 0, [("M 02", None)], {"FAULT": 9}


def c_version_1_card():
    return c_mbr("version_1_card", spc=1, mb=40, kind=2)


def c_slow_cpu():
    """A pOS period of 20 clk cycles, 1.35 MHz, about the speed of a PC-1500."""
    v = Volume("slow_cpu")
    v.put("SMALL.BIN", data("small", 600))
    return v.raw(), None, 0, [("M 00", None)] + read_all(v.files), {"CPP": 20}


def c_no_card():
    return bytearray(512), None, 0, [("M 01", None), ("M 01", None)], {"KIND": 3}


def c_blank_card():
    return bytearray(512), None, 0, [("M 10", None)], {}


def c_fat16():
    return Volume("fat16", mb=20, fat=16).raw(), None, 0, [("M 10", None)], {}


def c_fat16_as_0c():
    img = Volume("fat16_as_0c", mb=20, fat=16).raw()
    return (img, *with_mbr(img, 2048), [("M 10", None)], {})


def c_exfat_partition():
    img = bytearray(1024)
    return (img, *with_mbr(img, 2048, 0x07), [("M 10", None)], {})


def written(case, script, files, spc=1, mb=40, start=None, generics=None):
    """A writing case: files are what the card must hold afterwards."""
    v = Volume(case, spc=spc, mb=mb)
    for name, content in (start or {}).items():
        v.put(name, content)
    return v.raw(), None, 0, [("M 00", None)] + script, dict(generics or {}, check=files)


def c_write_sizes():
    files = {name: data(name, n) for name, n in SIZES.items()}
    s = [x for name, content in files.items() for x in write(name, content)]
    return written("write_sizes", s + read_all(files) + list_all(files), files)


def c_write_clusters():
    """Clusters of 4 sectors, a file that needs several of them."""
    files = {"BIG.BIN": data("wbig", 6000)}
    return written("write_clusters", write("BIG.BIN", files["BIG.BIN"]) + read_all(files), files, spc=4, mb=140)


def c_folder_grows():
    files = {f"F{i:02}.B": bytes([i]) for i in range(20)}       # 16 entries a sector
    s = [x for name, content in files.items() for x in write(name, content)]
    return written("folder_grows", s + list_all(files), files)


def c_write_exists():
    start = {"A.BIN": b"old"}
    s = [(f"F {dir_name('A.BIN')} 16", None), ("W 1 13 00", None)] + read_all(start)
    return written("write_exists", s, start, start=start)


def c_delete():
    start = {"A.BIN": data("a", 2000), "AB.BIN": data("ab", 10), "B.TXT": data("b", 700)}
    keep = {"B.TXT": start["B.TXT"]}
    s = [("D A???????BIN 00 2", None), ("D NOTHERE_BIN 00 0", None), ("O A_______BIN 12", None)]
    return written("delete", s + read_all(keep) + list_all(keep), keep, start=start)


def c_rename():
    start = {"A.BIN": data("a", 900), "B.BIN": data("b", 5)}
    files = {"C.TXT": start["A.BIN"], "B.BIN": start["B.BIN"]}
    s = [(f"V {dir_name('A.BIN')} {dir_name('B.BIN')} 16", None),
         (f"V {dir_name('X.BIN')} {dir_name('Y.BIN')} 12", None),
         (f"V {dir_name('A.BIN')} {dir_name('C.TXT')} 00", None)]
    return written("rename", s + read_all(files), files, start=start)


def c_abort():
    """A file that is given up leaves nothing behind."""
    start = {"A.BIN": b"a"}
    s = [(f"F {dir_name('B.BIN')} 00", None), (f"W 512 00 {data('x', 512).hex()}", None),
         (f"W 512 00 {data('y', 512).hex()}", None), ("A 00", None)]
    return written("abort", s + write("C.BIN", b"cc"), {"A.BIN": b"a", "C.BIN": b"cc"}, start=start)


def c_write_rejected():
    """The card refuses the first block that is written. The program gives the file up."""
    files = {"B.BIN": b"second"}
    s = write("A.BIN", b"first", "09") + [("A 00", None)] + write("B.BIN", b"second")
    return written("write_rejected", s, files, generics={"FAULT": 3})


def images_on(case, names):
    """The board with the disk images of CP/M (sd_image_port): the ROM turns them off."""
    start = {n: data(n, 20000) for n in names}
    start["PROG.BAS"] = data("prog", 1500)
    files = dict(start, **{"NEW.BAS": data("new", 700)})
    script = read_all(start) + write("NEW.BAS", files["NEW.BAS"]) + read_all({"NEW.BAS": files["NEW.BAS"]}) + list_all(files)
    return written(case, script, files, start=start, generics={"IMAGES": "true"})


def c_images_on():
    return images_on("images_on", [])


def c_images_on_files():
    return images_on("images_on_files", ["A.IMG"])


CASES = {n[2:]: f for n, f in list(globals().items()) if n.startswith("c_")}


def run(case):
    d = OUT / case
    d.mkdir(parents=True, exist_ok=True)
    img, mbr, lba, script, generics = CASES[case]()
    generics = dict(generics)
    check = generics.pop("check", None)
    n = write_image(d / "image.txt", img, mbr, lba)
    (d / "script.txt").write_text("".join(line + "\n" for line, _ in script))
    g = dict(IMAGE=d / "image.txt", SCRIPT=d / "script.txt", OUTPUT=d / "output.txt", ROM=SIM / "rom.txt",
             SECTORS=n + (400 if check is not None else 1), **generics)
    if check is not None:
        g["DUMP"] = d / "dump.txt"
    r = subprocess.run([SIM / "tb_rom", *(f"-g{k}={v}" for k, v in g.items()), "--ieee-asserts=disable"],
                       capture_output=True, text=True, timeout=3000, cwd=d)
    log = r.stdout + r.stderr
    (d / "sim.log").write_text(log)
    if "RESULT PASS" not in log or "error)" in log:
        bad = [x for x in log.splitlines() if "error" in x or "FAIL" in x]
        return case, "; ".join(bad[:3]) or log[-300:], 0
    want = [content for line, content in script if content is not None]
    got = [bytes.fromhex(x) for x in (d / "output.txt").read_text().split("\n")[:len(want)]]
    if got != want:
        return case, "data read differs from the file", 0
    total = sum(map(len, want))
    if check is not None:
        problem = check_card(d, img, check)
        if problem:
            return case, problem, 0
        total += sum(map(len, check.values()))
    return case, "", total


def check_card(d, img, files):
    """The card after the run: sound for fsck.fat and with exactly these files."""
    after = bytearray(img)
    for line in (d / "dump.txt").read_text().split("\n"):
        if line:
            sector, block = line.split()
            after[int(sector) * 512:int(sector) * 512 + 512] = bytes.fromhex(block)
    path = d / "after.img"
    path.write_bytes(after)
    r = subprocess.run(["fsck.fat", "-n", "-v", str(path)], capture_output=True, text=True)
    if r.returncode:
        return "fsck.fat: " + r.stdout[-300:]
    r = subprocess.run(["mdir", "-b", "-i", str(path), "::"], capture_output=True, text=True, env=ENV)
    names = sorted(x[3:] for x in r.stdout.split())
    if names != sorted(files):
        return f"files on the card: {names}"
    for name, content in files.items():
        out = d / "back.bin"
        out.unlink(missing_ok=True)
        sh("mcopy", "-i", path, "::" + name, out)
        if out.read_bytes() != content:
            return f"{name} differs on the card"
    return ""


def build_rom():
    """The ROM with short waiting loops, and the test program."""
    SIM.mkdir(parents=True, exist_ok=True)
    for f in (ROOT / "rom").iterdir():
        shutil.copy(f, SIM)
    (SIM / "limits.inc").write_text("TMOINI = 0xFF\nTMOTOK = 0xFC\nDIRMAX = 0xFFC0\nCM0TRY = 5\n")
    for name in ("microsd1500", "bank1", "test_main"):
        subprocess.run([AS, "-l", "-o", "-s", name + ".asm"], check=True, cwd=SIM)
        subprocess.run([LD, "-n", "-i", name], check=True, cwd=SIM)
        if name == "microsd1500":               # bank 1 needs the addresses of the bank switch routines
            subprocess.run([sys.executable, ROOT / "tools/mkrom.py", "symbols", SIM / "microsd1500.sym",
                            SIM / "common.inc"], check=True)
    low, high = SIM / "low.bin", SIM / "high.bin"
    subprocess.run([sys.executable, ROOT / "tools/mkrom.py", SIM / "microsd1500.hex", SIM / "bank1.hex",
                    low, high], check=True)
    subprocess.run([sys.executable, PC1500 / "tools/microsd1500_rom2vhdl.py", low, high,
                    SIM / "microsd1500_rom_pkg.vhd"], check=True)
    with open(SIM / "rom.txt", "w") as f:       # Intel HEX to "address byte" lines
        for line in (SIM / "test_main.hex").read_text().split():
            b = bytes.fromhex(line[1:])
            if b[3] == 0:
                for i, v in enumerate(b[4:4 + b[0]]):
                    f.write(f"{(b[1] << 8 | b[2]) + i:04x} {v:02x}\n")


def main():
    names = sys.argv[1:] or list(CASES)
    build_rom()
    subprocess.run([GHDL, "-a", "--std=08", "-frelaxed", "-Wno-hide", "--work=cpu5801", f"--workdir={SIM}",
                    *CPU_SOURCES], check=True, cwd=ROOT)
    subprocess.run([GHDL, "-a", "--std=08", "-frelaxed", "-Wno-hide", f"--workdir={SIM}", f"-P{SIM}", *SOURCES], check=True, cwd=ROOT)
    subprocess.run([GHDL, "-e", "--std=08", "-frelaxed", f"--workdir={SIM}", f"-P{SIM}", "-o", "tb_rom", "tb_rom"], check=True, cwd=SIM)
    failed = 0
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        for case, problem, n in pool.map(run, names):
            failed += bool(problem)
            print(f"{'FAIL' if problem else 'PASS'} {case}" + (f": {problem}" if problem else f" ({n} bytes compared)"), flush=True)
    print(f"{len(names) - failed} of {len(names)} passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
