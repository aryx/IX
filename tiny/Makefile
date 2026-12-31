# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Build and run t-IX from tiny/ itself, as ../Makefile's tix, test-tix
# and self-tix targets do from the top. t-IX builds itself in three
# stages, as a compiler does:
#
#   stage 0  make stage0  the tools stage 1 runs (tiny-ml, tiny-lk...),
#                       by OCaml and dune, in ../bin
#   stage 1  make       t-IX, by stage 0's tools, here
#   stage 2  make self  t-IX, by stage 1's tools on tiny-kernel, from
#                       /src: the same image as stage 1's, byte for byte
#
# What goes in a Buildfile and what in a Makefile:
# - the Buildfiles (here, TinyLibCore/'s, TinyKernel/'s) are what t-IX
#   makes of itself, the same files on the host and in /src under t-IX,
#   each recipe rc running t-IX's tools: the programs, the library, the
#   kernel, boot.img, build install. Their comments say what t-IX is
#   made of;
# - the Makefiles are what the host alone does: build stage 0's tools
#   (dune), turn build install's directory into disks (tiny-mkfs), run
#   tiny-machine (run, the sessions, self), copy tiny/ for a build of
#   its own (git, tar). Their comments say how the host drives t-IX.
#   This one drives; tests/TinyKernel_tests/'s runs the sessions.
# A file that the host would make for the Buildfile (a generated
# source) breaks the division: it is a source, or a Buildfile's rule
# (TinyKernel/machine/kfont.s takes the font by .incbin; old: this Makefile
# made it with od and awk).
#
# Here are the targets:
#
#   make         builds t-IX with its own tools, here, beside the sources:
#                make stage0, then tiny-build TINY=tiny- over the Buildfile,
#                as build in /src does under t-IX (the programs, the
#                kernel, and the manifests mini-analyze reads; 2 s, 1 s
#                when nothing changed)
#   make rc.texe any other target is the Buildfile's: tiny-build TINY=tiny-
#                rc.texe, as build rc.texe under t-IX (make boot.img,
#                make depend)
#   make images  makes _make/'s boot.img, and the two disks, disk.img
#                (the system) and src.img (the sources)
#   make run     runs tiny-kernel on tiny-machine on the images, with sh
#                on the console, and the network: tests/www's pages, the
#                Internet (get / example.com 80), and the host's port
#                8080 to the machine's 80 (httpd)
#   make run-window  does the same in a window of the host's, with the
#                screen, the mouse and the speaker (desktop, tiny-windows,
#                paint, tetris, www OCaml... from sh)
#   make run-window-jit  the same by tiny-machine with its JIT, several
#                times faster, on an arm host that runs 32-bit arm
#                programs (Linux on arm64), not the Mac (make run-jit:
#                make run's; make self-jit: make self's; see below)
#   make run-window-nested  the same with u-IX ready on t-IX's root
#                disk: u-ix -window at t-IX's prompt, u-IX under t-IX
#                (make run-nested: make run's, u-ix, then 1 + 2); by
#                the JIT on Linux arm64
#   make self-quick  has t-IX build a few of its own targets on
#                tiny-kernel, and compares them with the host's (25 s)
#   make self    has t-IX build itself on tiny-kernel, from /src, and
#                checks that the image is the host's, byte for byte (6
#                minutes on the author's Mac; a 2.2 GHz Neoverse N1 takes
#                4 to 5 times longer: plan_tiny_self_speed.md, Other hosts)
#   make -C tests/TinyKernel_tests  runs tiny-kernel's sessions, each
#                compared with its recording (a minute; its README.md)
#   make host    builds all the tiny programs for the host with dune, in
#                ../bin (stage 0's and tiny-tetris, tiny-emacs, tiny-www...;
#                from here, dune builds tiny/ alone: a no-op takes 0.6 s,
#                against 4 s for the whole tree); a convenience, ix built
#                by ix being the way to build it
#   make stage0  builds only the tools the targets here run (the
#                others depend on it)
#   make test    runs the shared jobs of make test-lite and t-IX's own
#                (a minute)
#   make check   checks t-IX's code with mini-analyze -caps, -dead, -bugs
#                and -exn, each against its recording (../Makefile's
#                check-tix, which builds the analyzer first; 20 s)
#   make loc     counts t-IX's lines alone (../scripts/stats/loc.py -t
#                counts the files git knows, and lists those set apart at
#                the end)
#   make clean   removes what the targets above wrote here: build clean's
#                files, _make, the steps' builds, and tiny-build's
#                digests (dune's _build belongs to the whole tree, so
#                ../Makefile's clean removes it). To run after a change
#                to a tool, tiny-ml, tiny-as...: the digests are of the
#                recipes and the sources, not of the tools (t-IX does not
#                imitate m-IX's dependencies on its tools, for simplicity)
#
#   MEMORY=segments  runs the images with the processes in segments,
#                their text shared (plan_tiny_memory.md; partitions are
#                the default), only boot.img made again;
#   MEMORY=pages  or with the processes in pages, given when touched and
#                shared after a fork until written
#   O=dir        makes the images in dir, an absolute path, rather than
#                _make, from a copy of the sources (see the images, below)
#
# The tiny programs that ix builds are built by the mkfile (mini-mk).

# The tools by their names on the host, tiny-ml... (../bin is dune's),
# tiny-shell running the recipes
BIN = $(abspath ../bin)
export PATH := $(BIN):$(PATH)
# The tools the Makefile runs by their paths: make 3.81 (macOS's) runs a
# command without a shell from the PATH it started with, not the one
# exported above (the recipes' tools, run by tiny-build, find the
# exported one)
BUILD = $(BIN)/tiny-build TINY=tiny- -j 32
MKFS = $(BIN)/tiny-mkfs
MACHINE = $(BIN)/tiny-machine

# stage 1
all: stage0
	$(BUILD)

# stage 0: tiny/'s programs, and the tools the targets here run: stage
# 1's (tiny-build, tiny-shell for its recipes, and those of the
# recipes), and the kernel's (tiny-mkfs, tiny-machine). Each is named:
# ../bin holds the whole tree's links (_build/install), which a dune
# build at the top makes and one here does not
TOOLS = tiny-build tiny-shell tiny-ml tiny-cc tiny-as tiny-lk tiny-ar \
  tiny-utils tiny-mkfs tiny-machine

# the other public names of tiny/'s dune files, for make host's links
PROGRAMS = tiny-calc tiny-cpu tiny-db tiny-editor tiny-emacs \
  tiny-machine-fetch tiny-machine-socket tiny-machine-window tiny-mkfat \
  tiny-office tiny-orrery tiny-play tiny-prof tiny-tetris tiny-troff \
  tiny-vcs tiny-www

INSTALLED = ../_build/install/default/bin

stage0:
	dune build @default $(TOOLS:%=$(INSTALLED)/%)
host:
	dune build @default $(TOOLS:%=$(INSTALLED)/%) $(PROGRAMS:%=$(INSTALLED)/%)

test:
	../tests/lite.sh tix

check: stage0
	dune build ../analyzers/Main.exe
	$(MAKE) -C .. check-tix

loc:
	cd .. && scripts/stats/loc.py -t


#############################################################################
# The images
#############################################################################

# make images is the Buildfile's boot.img and build install, then the
# two disks, all in _make: a target for each file, and images (and run)
# for stage 0's tools first, then the files, by a make of its own (with
# -j, a prerequisite would start beside stage0). tests/lite.sh asks for
# the files, the tools already built.
O = _make
IMAGES = $(O)/boot.img $(O)/disk.img $(O)/src.img
images: stage0
	@$(MAKE) --no-print-directory $(IMAGES)

# For _make, the build runs here, as make does: what it makes goes
# beside the sources, and tiny-build makes again what changed (by its
# digests). Another O is a build of its own (make test's and check.sh
# tiny's, which run beside the sessions' and each other's), so it runs
# in O/src, a copy of tiny/'s sources made at each make, kept between
# them.
S = $(if $(filter $(abspath _make),$(abspath $(O))),.,$(O)/src)

# tiny/'s sources, the files that git knows or would know (not
# ignored), without the ones deleted, and without tests/ and the
# literate book (they are not the system's), as a list. They cannot be told from tiny/ by its
# directories alone, since tiny/ also holds what make built here,
# beside them: rc, ml... and the .o, which are not sources. src.img is
# the example: it is /src, which make self builds from, so it must
# hold the sources alone (the programs built here would not even fit
# in its 8 MB). ../.gitignore says what the build makes, so this list
# follows it. A tree without its .git (Docker's copy, .dockerignore) is
# asked the same through a git directory made for the occasion, empty:
# every file not ignored is then "other" (-o).
SOURCES = { if git rev-parse --git-dir > /dev/null 2>&1; then \
    git ls-files -co --exclude-standard; git ls-files -d; \
  else g=$$(mktemp -d) && git init -q $$g && \
    GIT_DIR=$$g/.git GIT_WORK_TREE=$$(pwd) \
      git ls-files -o --exclude-standard; rm -rf $$g; fi; } | \
  LC_ALL=C sort | uniq -u | grep -v -e '^tests/' -e '^docs/literate/'

# boot.img and kernel.img are made by the Buildfile, and copied out of
# the build when they changed (so that what stands on them is not made
# again). The same build installs the system in _make/system (its bin,
# lib and examples). The Makefile's own commands are not printed (@),
# only tiny-build's, and a line for each file of _make that changed.
$(O)/boot.img: FORCE
	@mkdir -p $(O)
	@if [ $(S) != . ]; then mkdir -p $(S) && $(SOURCES) | tar -cf - -T - | tar -C $(S) -xf -; fi
	@rm -rf $(SYSTEM)
	@cd $(S) && $(BUILD) $(if $(MEMORY),MEMORY=$(MEMORY)) \
	  BIN=$(SYSTEM)/bin LIB=$(SYSTEM)/lib EXAMPLES=$(SYSTEM)/examples boot.img install
	@cmp -s $(S)/boot.img $(O)/boot.img || { cp $(S)/boot.img $(O)/boot.img; echo "$(O)/boot.img: changed"; }
	@cmp -s $(S)/TinyKernel/kernel.img $(O)/kernel.img || cp $(S)/TinyKernel/kernel.img $(O)/kernel.img
	@test $$(wc -c < $@) -lt 10485760 || { echo "$@: over 10 MB, where KFS.ml has its buffers"; rm $@; exit 1; }
$(O)/kernel.img: $(O)/boot.img
SYSTEM = $(abspath $(O))/system

# The disks use tiny-kernel's file system and are made by tiny-mkfs
# (TinyKernel/host/TinyMkfs.ml), as m-ix's machine has its boot.img and
# its card.img. They are given to the machine by -d: the first is the
# root, in a union with the image's files (/boot), and the second is
# /src. Each disk holds files of a directory, listed by a command, in
# the order of their names, so that the same files make the same disk.
# A disk is made at each make, as the image is (a program of the disk
# can change while the image does not), and kept when its bytes are the
# same:
#     $(call disk,directory,megabytes,disk,list)
# A disk has the fewest megabytes that hold its files, which is what a
# web page fetches. For a run or a build on tiny-kernel, a copy is grown
# to 64 by truncate -s (KFS.mli's fs_mount uses the disk whole).
disk = cd $(1) && $(MKFS) -m $(2) $(abspath $(3)).new $$({ $(4); } | LC_ALL=C sort | sed 's|.*|&=&|') && \
  cd $(CURDIR) && { cmp -s $(3).new $(3) && rm $(3).new || { mv $(3).new $(3); echo "$(3): changed"; }; }

# disk.img holds the system, which build install put in _make/system:
# /bin (where utils's names are its hard links), /lib and /examples
$(O)/disk.img: $(O)/boot.img FORCE
	@$(call disk,$(SYSTEM),12,$@,find . -type f | sed 's|^\./||')
# src.img holds tiny/'s sources (SOURCES, above), what tiny-kernel
# builds itself from
$(O)/src.img: $(O)/boot.img FORCE
	@$(call disk,.,8,$@,$(SOURCES))


#############################################################################
# The runs
#############################################################################

# The long runs (make run, make self and the like) use a tiny-machine
# built by dune's release profile, about 20% faster
# (plan_tiny_self_speed.md, step 1). dune's dev profile, the default,
# compiles each library with -opaque, so nothing is inlined across
# libraries, and the machine's inner loop calls TinyMachineCPU's small
# functions from TinyMachineDevices on every instruction. The release
# build has its own build directory, so that dune build and these runs
# do not rebuild everything each time the profile changes. The sessions
# keep bin/'s tiny-machine, the one everyone uses, and a MACHINE given
# on the command line wins.
#
# make self, make run and make run-window also run on four cores, each
# on a host's core (an OCaml 5 domain, -cores-parallel), its builds
# with -j 4: 5 min 50 s instead of 11 min 50 s on one
# (plan_tiny_self_speed.md, step 7). That needs a tiny-machine built by
# OCaml 5, so when opam has the switch OCAML5 (as tests/lite.sh and
# mini-pi look for it) the release build is OCaml 5's, in _build5;
# without it, make self runs on one core as before (the cores in turns
# would be no faster). Only tiny-machine is OCaml 5's: the tools stay
# the default OCaml's, whose objects are the host's (tests/lite.sh:
# OCaml 5's Marshal writes other bytes). The cores make a run vary
# (which recipe starts first), not what make self checks; SELF_CORES=
# SELF_J=1 gives the one core's run, the same each time.
OCAML5 = 5.5.1
ifneq ($(filter run run-window self,$(MAKECMDGOALS)),)
DOMAINS := $(shell command -v opam > /dev/null && opam switch list -s 2> /dev/null | grep -qx $(OCAML5) && echo yes)
endif
ifeq ($(DOMAINS),yes)
RELEASE_MACHINE = $(abspath ../_build5/default/tiny/TinyMachine/hosts/unix/TinyMachineMain.exe)
RELEASE_DUNE = opam exec --switch=$(OCAML5) -- dune build --build-dir _build5
SELF_CORES = -cores 4 -cores-parallel
SELF_J = 4
else
RELEASE_MACHINE = $(abspath ../_build_release/default/tiny/TinyMachine/hosts/unix/TinyMachineMain.exe)
RELEASE_DUNE = dune build --build-dir _build_release
SELF_CORES =
SELF_J = 1
endif
ifneq ($(origin MACHINE),command line)
run run-window run-nested run-window-nested self self-quick: MACHINE = $(RELEASE_MACHINE)
run run-window run-nested run-window-nested self self-quick: | $(RELEASE_MACHINE)
endif
# -window runs another program, which tiny-machine looks for beside
# itself (TinyMachineMain.ml's window_open), so in the same build directory;
# run-window's variable is also its prerequisites'. So do -net-out's
# helpers, which make run and make run-window use, like ../tiny-machine.
RELEASE_PROGRAMS = ./tiny/TinyMachine/hosts/unix/TinyMachineMain.exe
run run-window run-nested run-window-nested: RELEASE_PROGRAMS += \
  ./tiny/TinyMachine/hosts/unix/TinyMachineSocket.exe \
  ./tiny/TinyMachine/hosts/unix/TinyMachineFetch.exe
run-window run-window-nested: RELEASE_PROGRAMS += \
  ./tiny/TinyMachine/hosts/sdl/TinyMachineWindow.exe
$(RELEASE_MACHINE): FORCE
	cd .. && $(RELEASE_DUNE) --profile release $(RELEASE_PROGRAMS)

# A run is on the two disks, grown to 64 MB: run.img and runsrc.img,
# what is written there kept from one run to the next, until the disk
# is made again
grown = cp $(1) $(2); truncate -s 64M $(2)
$(O)/run.img: $(O)/disk.img
	$(call grown,$<,$@)
$(O)/runsrc.img: $(O)/src.img
	$(call grown,$<,$@)
# The network, as ../tiny-machine gives it: tests/www's documents, the
# way out to the Internet (get / example.com 80, www OCaml), and the
# host's port 8080 to the machine's 80 (httpd)
RUN_NET = -net tests/www -net-out -net-forward 8080:80
run run-window: stage0
	@$(MAKE) --no-print-directory $(O)/run.img $(O)/runsrc.img
	@$(if $(filter run-window,$@),echo "t-IX: type desktop at the prompt for the desktop (Start, Expose); windows for the window system alone",true)
	$(MACHINE) $(SELF_CORES) $(if $(filter run-window,$@),-window) -d $(O)/run.img -d $(O)/runsrc.img $(RUN_NET) $(O)/boot.img
# make run-nested and make run-window-nested: the same, t-IX booted
# from runnested.img, a copy of micro/'s t-IX root disk with u-IX ready
# on it (micro/'s make tix-disk, a few minutes, made here when it is
# missing; make -C ../micro tix-disk makes it again): u-ix at t-IX's
# prompt, then a phrase (1 + 2), or u-ix -window, u-IX's screen in
# t-IX's (../docs/notes/notes_nested_emulators.md). The copy is kept
# from one run to the next, as run.img, until that disk is made again.
# By tiny-machine-jit (make jit, below) where it runs, Linux on arm64:
# u-IX's phrase there in 1.2 s, against 6 s by the interpreter, which
# runs it elsewhere (the Mac).
NESTED_JIT = $(filter Linux-aarch64,$(shell uname -s)-$(shell uname -m))
TIX_DISK = ../micro/_make/tix-disk.img
$(TIX_DISK):
	$(MAKE) -C ../micro tix-disk
$(O)/runnested.img: $(TIX_DISK)
	cp $< $@
run-nested run-window-nested: $(if $(NESTED_JIT),jit,stage0)
	@$(MAKE) --no-print-directory $(O)/runnested.img $(O)/runsrc.img
	$(if $(NESTED_JIT),$(JIT_DIR)/tiny-machine-jit -jit,$(MACHINE) $(SELF_CORES)) $(if $(filter run-window-nested,$@),-window) -d $(O)/runnested.img -d $(O)/runsrc.img $(RUN_NET) $(O)/boot.img

# make run-jit and make run-window-jit: make run and make run-window by
# tiny-machine-jit, tiny-machine with its JIT (TinyMachine/jit/arm32/,
# plan_nested_emulators_speed.md), several times faster. Its code is
# arm's 32-bit code, so these run on an arm host that runs such
# programs (Linux on arm64, a Pi), not on the Mac (Apple's processors
# have no 32-bit mode). tiny-machine-jit is mini-ml's build for arm
# (mini-mk O=5: the libraries, tiny-machine's units, the JIT's), in
# ../_mk/5/tiny, its window and its network's helpers the release
# build's native programs, linked beside it (it looks for them there,
# by their installed names). One core; with a window, at the rate it
# measures by its JIT (113 million instructions a second on a 2.2 GHz
# Neoverse N1). make self-jit: make self by it, on one core (4.6
# minutes there, against about 30 natively on 4). make jit builds it
# alone.
JIT_DIR = $(abspath ../_mk/5/tiny)
# The libraries it links, in their order: tiny/mkfile's (lib_core,
# lib_crypto) and the JIT's (TinyMachine/jit/arm32/mkfile's LIBDIRS and what
# they link), not all of m-IX's (old: mini-mk O=5 libs, about 40).
JIT_LIBS = lib_core lib_crypto assembler lib_executable linker lib_code/jit
RELEASE_DIR = $(abspath $(dir $(RELEASE_MACHINE))..)
jit run-nested run-window-nested: RELEASE_PROGRAMS += \
  ./tiny/TinyMachine/hosts/unix/TinyMachineSocket.exe \
  ./tiny/TinyMachine/hosts/unix/TinyMachineFetch.exe \
  ./tiny/TinyMachine/hosts/sdl/TinyMachineWindow.exe
# (mini-mk and the tools it runs, mini-ml..., are the root's stage 0,
# which the stage0 here does not build)
jit: stage0 $(RELEASE_MACHINE)
	$(MAKE) -C .. stage0
	cd .. && mini-mk MINI=mini- O=5 $(JIT_LIBS:%=%.dir)
	mini-mk MINI=mini- O=5 ../_mk/5/tiny/tiny-machine
	cd TinyMachine/jit/arm32 && mini-mk MINI=mini- O=5
	ln -sf $(RELEASE_DIR)/unix/TinyMachineSocket.exe $(JIT_DIR)/tiny-machine-socket
	ln -sf $(RELEASE_DIR)/unix/TinyMachineFetch.exe $(JIT_DIR)/tiny-machine-fetch
	ln -sf $(RELEASE_DIR)/sdl/TinyMachineWindow.exe $(JIT_DIR)/tiny-machine-window
run-jit run-window-jit: jit
	@$(MAKE) --no-print-directory $(O)/run.img $(O)/runsrc.img
	$(JIT_DIR)/tiny-machine-jit -jit $(if $(filter run-window-jit,$@),-window) -d $(O)/run.img -d $(O)/runsrc.img $(RUN_NET) $(O)/boot.img
self-jit: jit
	$(MAKE) -C tests/TinyKernel_tests self MACHINE="$(JIT_DIR)/tiny-machine-jit -jit" SELF_CORES= SELF_J=1

# stage 2, tests/TinyKernel_tests/'s, with the release machine
self self-quick: stage0
	$(MAKE) -C tests/TinyKernel_tests $@ MACHINE=$(MACHINE) SELF_CORES='$(SELF_CORES)' SELF_J=$(SELF_J)


# (tiny-build and tiny-shell first: the Buildfile's clean knows what it
# made, and a dune clean or a fresh clone has no ../bin)
clean:
	dune build $(INSTALLED)/tiny-build $(INSTALLED)/tiny-shell
	rm -rf $(O)
	$(BUILD) clean
	$(MAKE) -C TinyKernel/steps clean
	find . -name .tiny-build -type f -exec rm -f {} +

PHONY = all host stage0 test check loc images run run-window self \
  self-quick jit run-jit run-window-jit self-jit run-nested \
  run-window-nested clean FORCE
FORCE:

# Any other target given is the Buildfile's (make rc.texe, make
# boot.img), a rule for each, not .DEFAULT, which a target that is a
# file, rc.texe once built, would not reach; _make's files are this
# Makefile's
BUILD_GOALS = $(filter-out $(PHONY) $(O)/% $(RELEASE_MACHINE),$(MAKECMDGOALS))
ifneq ($(BUILD_GOALS),)
$(BUILD_GOALS): stage0
	$(BUILD) $@
endif
.PHONY: $(PHONY) $(BUILD_GOALS)
