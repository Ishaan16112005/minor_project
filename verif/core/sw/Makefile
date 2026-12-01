# Assemble directed tests:  make OUT=<dir>   ->  <dir>/<test>.hex (+ .elf, .dump)
CROSS ?= riscv64-linux-gnu-
OUT   ?= build
SRCS  := $(wildcard *.S)
HEXES := $(patsubst %.S,$(OUT)/%.hex,$(SRCS))
CFLAGS := -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles -static -Wl,-melf32lriscv -Wl,--no-relax -Wl,--build-id=none -T link.ld

all: $(HEXES)

$(OUT)/%.elf: %.S macros.h link.ld
	@mkdir -p $(OUT)
	$(CROSS)gcc $(CFLAGS) -o $@ $<

$(OUT)/%.hex: $(OUT)/%.elf bin2hex.py
	$(CROSS)objcopy -O binary $< $(OUT)/$*.bin
	$(CROSS)objdump -d -M no-aliases $< > $(OUT)/$*.dump
	python3 bin2hex.py $(OUT)/$*.bin $@

clean:
	rm -rf $(OUT)
.PHONY: all clean
.SECONDARY:
