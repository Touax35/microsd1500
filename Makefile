# SPDX-License-Identifier: GPL-3.0-or-later
# ROM of the microSD interface. The images live in ../lhconf/rom/microsd1500.
AS     = ../as5801/asxmak/linux/exe/as5801
LD     = ../as5801/asxmak/linux/exe/aslink
B      = build
ROMDIR = ../lhconf/rom/microsd1500
LOW    = $(ROMDIR)/microsd1500_low.bin
HIGH   = $(ROMDIR)/microsd1500_high.bin
SRC    = $(wildcard rom/*.asm rom/*.inc)

.PHONY: all clean
all: $(LOW)

$(AS) $(LD):
	$(MAKE) -C ../as5801/asxmak/linux/build as5801 aslink

$(LOW): $(SRC) tools/mkrom.py $(AS) $(LD)
	@mkdir -p $(B) $(ROMDIR)
	cp rom/*.asm rom/*.inc $(B)
	cd $(B) && ../$(AS) -l -o -s microsd1500.asm && ../$(LD) -n -i microsd1500
	python3 tools/mkrom.py symbols $(B)/microsd1500.sym $(B)/common.inc
	cd $(B) && ../$(AS) -l -o -s bank1.asm && ../$(LD) -n -i bank1
	python3 tools/mkrom.py $(B)/microsd1500.hex $(B)/bank1.hex $(LOW) $(HIGH)

clean:
	rm -rf $(B)
