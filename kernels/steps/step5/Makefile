# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# mini-xv6, step 5 (docs/plans/done/plan_kernel.md): this Makefile
# builds kernel.img, the Pi1's, linked at KERNBASE + 0x8000 and loaded
# at 0x8000 (kernel.ld), from
# - the OCaml program (Main.ml), compiled by ocaml-light's arm backend
#   into one object with the parts of the stdlib it uses (-output-obj);
# - ocaml-light's native runtime (the C of asmrun/ and byterun/, and
#   arm.S), compiled freestanding for the Pi1's ARMv6 and its VFP;
# - libc.c (the C library the runtime asks for) and start.s (the entry);
# - machine.c (the machine's primitives) and image.s, which carries
#   user.s's program (linked at 0 by user.ld) in the kernel's data.
# They are linked as kernel.ld says, then made into a raw image.
#
# ocaml-light cross-compiled for arm: ../../ocaml-light.sh builds it in
# $(OCL), from ~/ocaml-light, which it leaves untouched.
#
#   make            builds kernel.img
#   make run        runs it under mini-qemu (Ctrl-A x quits)
#   make qemu       runs it under QEMU's raspi1ap

OCL ?= $(abspath ../../../_cross/ocaml-light-arm)
OCAMLOPT = $(OCL)/bin/ocamlopt
SRC = $(OCL)/src
CROSS = arm-linux-gnueabihf-
CPU = -march=armv6kz -mfpu=vfp -mfloat-abi=hard -marm
# The code is freestanding: no PIE (so no GOT), no _FORTIFY_SOURCE's
# __sprintf_chk, and no 64-bit file offsets' open64 beyond what libc.c
# stubs.
CFLAGS = $(CPU) -O2 -ffreestanding -fno-builtin -fno-pie -U_FORTIFY_SOURCE -w -DMMU_ON -I$(SRC)/byterun -I$(SRC)/config -I$(SRC)/asmrun -DNATIVE_CODE -DTARGET_arm -DSYS_linux_elf
RTFLAGS = $(CFLAGS) -I$(SRC)/byterun -I$(SRC)/config -DNATIVE_CODE -DTARGET_arm -DSYS_linux_elf
B = build

# asmrun's Makefile's COBJS, without main.o, because libc.c's kmain
# starts OCaml
RUNTIME = startup fail roots signals misc freelist major_gc minor_gc memory alloc compare ints \
  floats str array io extern intern hash sys parsing gc_ctrl terminfo md5 obj lexing printexc \
  backtrace callback weak compact custom
RTOBJS = $(RUNTIME:%=$(B)/rt_%.o) $(B)/rt_arm.o

all: kernel.img

$(B):
	mkdir -p $(B)/bin
	# ocaml-light's -output-obj calls "ld -r", and this link makes it
	# the ARM one
	ln -sf $$(command -v $(CROSS)ld) $(B)/bin/ld

$(B)/rt_%.o: | $(B)
	src=$(SRC)/asmrun/$*.c; [ -f $$src ] || src=$(SRC)/byterun/$*.c; $(CROSS)gcc $(RTFLAGS) -c $$src -o $@

$(B)/rt_arm.o: | $(B)
	$(CROSS)gcc $(CPU) -DSYS_linux_elf -c $(SRC)/asmrun/arm.S -o $@

$(B)/%.o: %.c | $(B)
	$(CROSS)gcc $(CFLAGS) -c $< -o $@

$(B)/%.o: %.s | $(B)
	$(CROSS)as -march=armv6kz -mfpu=vfp -mfloat-abi=hard $< -o $@

$(B)/ocaml.o: Main.ml | $(B)
	cp Main.ml $(B)/Main.ml
	cd $(B) && PATH=$$PWD/bin:$$PATH $(OCAMLOPT) -output-obj -o ocaml.o Main.ml

# The user program is an image of its own, linked at 0 (user.ld), and
# it sits in the kernel's data (image.s).
$(B)/user.bin: $(B)/user.o user.ld
	$(CROSS)ld -T user.ld -o $(B)/user.elf $(B)/user.o
	$(CROSS)objcopy -O binary $(B)/user.elf $@

$(B)/image.o: image.s $(B)/user.bin
	$(CROSS)as $< -o $@

kernel.elf: $(B)/start.o $(B)/libc.o $(B)/machine.o $(B)/image.o $(B)/ocaml.o $(RTOBJS) kernel.ld
	$(CROSS)ld -T kernel.ld -o $@ $(B)/start.o $(B)/ocaml.o $(RTOBJS) $(B)/machine.o $(B)/libc.o $(B)/image.o

kernel.img: kernel.elf
	$(CROSS)objcopy -O binary $< $@

LOADER = loader,file=kernel.img,addr=0x8000,cpu-num=0,force-raw=on

run: kernel.img
	../../../_build/default/machine/raspberry/hosts/unix/Main.exe -M raspi1ap -device $(LOADER) -nographic

qemu: kernel.img
	qemu-system-arm -M raspi1ap -device $(LOADER) -nographic

clean:
	rm -rf $(B) kernel.elf kernel.img

.PHONY: all run qemu clean
