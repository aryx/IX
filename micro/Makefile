# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Build, run, test and count u-IX from micro/ itself, as tiny/Makefile
# does for t-IX. u-IX builds itself in three stages, as t-IX and m-IX
# do:
#
#   stage 0  make stage0  the host's micro-ml and micro-machine, by
#                       OCaml and dune
#   stage 1  make       u-IX's boot image, _make/boot.img, by the host's
#                       micro-ml: the compiler, the loader, the toplevel
#                       and Boot. The rest is u-IX's own work: the boot
#                       compiles each module of the system from the
#                       disk as it loads it
#   stage 2  make self  micro-ml compiles itself on u-IX, from the
#                       disk: the image the host's, byte for byte
#                       (tests/self.sh)
#
# The scripts of tests/ make their own boot images, in directories of
# their own, as make test runs them beside the sessions' builds.
#
# Here are the targets:
#
#   make         builds u-IX's boot image (stage 1), after make stage0
#   make run     runs u-IX with the shell on the console (system/Console):
#                each line a command or a phrase, its answer printed;
#                the boot image and the system's files given on the
#                console, loaded from the disk, kept in _make/disk from
#                a run to the next (run.sh)
#   make run-window  does the same in a window of the host's, with the
#                Launcher and the Log panes, the keys and the mouse
#                (system/Desktop); ../micro-machine [-window] u-ix does the
#                same from the root, as ../tiny-machine for t-IX
#   make run-jit, make run-window-jit  the same two by micro-machine-jit,
#                the machine with its JIT (machine/jit/arm32/): u-IX
#                booted in 2.3 s instead of 17. For an arm host that
#                runs arm's 32-bit programs (Linux on arm64, a Pi), as
#                tiny/Makefile's
#   make jit     builds it alone; make test-jit checks it: random
#                programs, and u-IX's tests run by it
#   make self    has micro-ml compile itself on u-IX (stage 2, 8 s)
#   make host    builds all of micro/'s programs for the host with dune
#                (micro-ml, micro-machine and its web page's); a
#                convenience
#   make stage0  builds only the host's tools the targets here run
#   make tix     builds micro-machine.texe and micro-ml.texe, u-IX's
#                machine and compiler for t-IX, here, with t-IX's tools
#                beside their sources (the Buildfile), against t-IX
#                built beside its own (make -C ../tiny, run first)
#   make tix-disk  _make/tix-disk.img, t-IX's root disk with u-IX
#                ready on it, saved at its console and at its screen
#                (tix_disk.sh): mini-9pi's card has it, for u-IX under
#                t-IX under m-IX (its t-ix, then u-ix at t-IX's
#                prompt)
#   make test-long  runs them on tiny-kernel at length: micro-ml there,
#                u-IX resumed and its window (tests/tiny_long.sh, a few
#                minutes; ../Makefile's test-long runs it)
#   make test    runs the shared jobs of make test-lite and u-IX's own
#                (../tests/lite.sh uix: the corpus, the machine, the
#                compiler and its fixpoint, the boot, the screens, u-IX's
#                rules)
#   make check   checks u-IX's code with mini-analyze -dead, -exn and
#                -comments, each against its recording (../Makefile's
#                check-uix; analyzers/datalog/tests/check.sh micro). u-IX's
#                own rules by -bugs (tests/analyze.sh) and OCaml's types
#                (tests/ocaml_check.sh) are make test's
#   make loc     counts u-IX's lines alone (../scripts/stats/loc.py -u:
#                the files git knows, without the header comments, as
#                the budget counts them)
#   make clean   removes what make tix and make run wrote here: build
#                clean's files, and _make's images and input. Not
#                _make/disk, u-IX's disk, which holds the files written
#                in its sessions (rm it for an empty disk)
#
#   O=dir        make tix builds in dir rather than here, from a copy of
#                the Buildfile and its sources (make test's, which runs
#                beside the sessions' builds here)
#   T=dir        make tix builds against the t-IX built beside the
#                sources in dir (make test's own, in a copy) rather
#                than ../tiny, which it then leaves as it is

# t-IX's tools by their names on the host, tiny-ml... (../bin is dune's),
# tiny-shell running the recipes; tiny-build itself by its path, as
# tiny/Makefile says why
BIN = $(abspath ../bin)
export PATH := $(BIN):$(PATH)
BUILD = $(BIN)/tiny-build TINY=tiny-

# stage 1: the boot image, what host.sh's boot_image compiles, made at
# each make (0.06 s), as tiny/'s images are, rather than by a list of
# its sources here, which would repeat boot_image's
all: stage0
	@mkdir -p _make
	bash -c '. ./host.sh && boot_image micro/_make/boot.img'

# stage 0, from here (dune builds micro/ alone, 0.6 s when nothing
# changed)
stage0:
	dune build ./compiler/hosts/unix/MicroMLUnix.exe \
	  ./machine/hosts/unix/MicroMachineUnix.exe
host:
	dune build @default

# stage 2
self: stage0
	./tests/self.sh

run: all
	./run.sh
# (tiny-machine-window: micro-machine -window shows the screen in it)
run-window: all
	dune build ../tiny/TinyMachine/hosts/sdl/TinyMachineWindow.exe
	./run.sh -window

# micro-machine-jit: mini-ml's build for arm (mini-mk O=5: the libraries
# it links, then its units, in ../_mk/5/micro), its window's and its
# network's helpers dune's, linked beside it, where it looks for them
JIT_DIR = $(abspath ../_mk/5/micro)
# (mini-mk and the tools it runs, mini-ml..., are the root's stage 0,
# which the stage0 here does not build)
jit: stage0
	$(MAKE) -C .. stage0
	dune build ../tiny/TinyMachine/hosts/sdl/TinyMachineWindow.exe \
	  ../tiny/TinyMachine/hosts/unix/TinyMachineFetch.exe
	cd .. && mini-mk MINI=mini- O=5 lib_core.dir lib_code/jit.dir
	cd machine/jit/arm32 && mini-mk MINI=mini- O=5
	ln -sf $(HOSTS)/sdl/TinyMachineWindow.exe $(JIT_DIR)/tiny-machine-window
	ln -sf $(HOSTS)/unix/TinyMachineFetch.exe $(JIT_DIR)/tiny-machine-fetch
HOSTS = $(abspath ../_build/default/tiny/TinyMachine/hosts)
run-jit: all jit
	MM="$(JIT_DIR)/micro-machine-jit -jit" ./run.sh
run-window-jit: all jit
	MM="$(JIT_DIR)/micro-machine-jit -jit" ./run.sh -window
test-jit: jit
	./machine/jit/arm32/tests/jit_test.sh

# The copy for another O holds the .ml of the directories the Buildfile
# builds, and none of the objects a build here made beside them
# builds there. The Buildfile's T is ../tiny, which a build here keeps
# (its lines shorter); elsewhere, or against another t-IX, it is given.
O = .
T = ../tiny
ifeq ($(O) $(T),. ../tiny)
TIX = $(BUILD)
else
TIX = $(BUILD) T=$(abspath $(T))
endif
tix:
ifeq ($(T),../tiny)
	$(MAKE) -C ../tiny
endif
	@if [ $(O) != . ]; then mkdir -p $(O) && \
	  find Buildfile machine kernel/net compiler \( -name Buildfile -o -name '*.ml' \) | \
	  tar -cf - -T - | tar -C $(O) -xf -; fi
	cd $(O) && $(TIX)

tix-disk: tix
	$(MAKE) -C ../tiny images
	dune build ../micro/compiler/hosts/unix/MicroMLUnix.exe \
	  ../micro/machine/hosts/unix/MicroMachineUnix.exe
	mkdir -p _make
	./tix_disk.sh _make/tix-disk.img

test-long: tix
	$(MAKE) -C ../tiny images
	./tests/tiny_long.sh $(abspath micro-machine.texe micro-ml.texe ../tiny/_make)

test:
	../tests/lite.sh uix

check:
	$(MAKE) -C .. check-uix

loc:
	cd .. && scripts/stats/loc.py -u

clean:
	$(BUILD) clean
	rm -f .tiny-build _make/*.img _make/input

.PHONY: all stage0 host self run run-window jit run-jit run-window-jit test-jit \
  tix tix-disk test-long test check loc clean
