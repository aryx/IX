# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# tiny-kernel: TinyKernel.ml, a free kernel in ML for
# tiny-machine (tiny/docs/notes/notes_tiny_kernel.md):
#
#   make run          runs the kernel on tiny-machine, with sh on the console
#   make run-window   does the same in a window of the host's, with the
#                     screen, the mouse and the speaker (tiny-windows,
#                     paint, tetris... from sh)
#   make check        runs the sessions of ../tests/TinyKernel_tests side by
#                     side, each compared with its recording: the console's
#                     text (name.keys typed, or name.events played) against
#                     name.expected, or the screen at the halt (name.events)
#                     against name.cksum; its README.md says what each one
#                     checks (a minute)
#   make check-name   runs one session alone (make check-rc); RECORD=1
#                     records it, or all of them with make check
#   make self         has tiny-kernel build its image from its sources,
#                     /src, on a disk, and checks that the image is the
#                     host's, byte for byte (6 minutes on the author's
#                     Mac; a 2.2 GHz Neoverse N1 takes 4 to 5 times
#                     longer: plan_tiny_self_speed.md, Other hosts)
#   make self-quick   does the same for a few of its targets (25 s)
#   MEMORY=segments   runs any of these with the processes in segments,
#                     their text shared (plan_tiny_memory.md; partitions
#                     are the default), with /boot/memory in the image,
#                     under _make-segments;
#   MEMORY=pages      or with the processes in pages, given when touched
#                     and shared after a fork until written, under
#                     _make-pages
#
# ../Buildfile says what is built, and how (t-IX built by tiny-build):
# - the kernel (by the Buildfile here: kentry.s first, the runtime, the
#   kernel's units, the library, kend.s last);
# - then the image, boot.img: the kernel followed by /boot's files, the
#   repair kit (sh, rc, utils, ed), each as a name, a line, its size, a
#   line and its bytes (a hard link is a name and a line "link bin/utils",
#   since utils is cat, ls, wc...), with an empty line at the end;
# - and the system, /bin, /lib and /examples, by build install.
# This Makefile runs that build in tiny/ itself, as ../Makefile's make
# does (or in a copy of its sources, for another O: see the build,
# below), and makes two disks: the system's, disk.img, and the
# sources', src.img. Then it runs the machine on them, and its tests.
#
# ../user/ has the programs' main files. In C, each file is a program;
# in ML, each is one line, which runs its module's main with
# TinyLibSystem.main. What a C program is linked with to call this
# kernel (user.h, sys.s, draw.c, net.c) is in ../runtime/c/. For an ML
# program, it is ../runtime/ml/'s mlsys.c and
# ../TinyLibSystem/tinykernel/TinyLibSystem.ml, which sits beside the
# other systems' TinyLibSystem (../TinyLibSystem/README.md).
#
# What the build makes goes beside the sources, in tiny/, as in /src
# under t-IX (../.gitignore lists it), and what this Makefile makes
# goes to _make/. _make/ holds:
# - system, what the build's install put there;
# - boot.img and kernel.img, copied out of the build;
# - disk.img and src.img, the two disks, and their grown copies that
#   the runs and the tests use (run.img, runsrc.img, check/...).
# make clean removes it.
# The tools come from the PATH (after `dune install`), or from ix's bin/.

export PATH := $(abspath ../../bin):$(PATH)

# Each tool is given by its path, the one in ix's bin/ when it is
# there, so that make 3.81 (macOS's), which runs a command without a
# shell from the PATH it started with, not the one exported above,
# finds the tool. A tool changed does not make anything again (the
# build's digests are of the recipes and the sources, not of the tools,
# and t-IX does not imitate m-IX's dependencies on its tools, for
# simplicity): after a change to tiny-ml, tiny-as..., make clean.
tool = $(firstword $(wildcard $(abspath ../../bin)/$(1)) $(1))
MKFS = $(call tool,tiny-mkfs)
MACHINE = $(call tool,tiny-machine)
# GNU timeout puts itself and the machine in a process group of their
# own, out of the terminal's: Ctrl-C then reached make alone, which
# waited for the machine (make self: 10 hours). --foreground leaves
# them in make's group (the machine is one process, still killed at
# the end).
TIMEOUT = timeout --foreground
MKFSBIN = $(wildcard $(MKFS))

# The long runs (make run, make self and the like) use a tiny-machine
# built by dune's release profile, about 20% faster
# (plan_tiny_self_speed.md, step 1). dune's dev profile, the default,
# compiles each library with -opaque, so nothing is inlined across
# libraries, and the machine's inner loop calls TinyMachineCPU's small
# functions from TinyMachineDevices on every instruction. The release
# build has its own build directory, so that dune build and these runs
# do not rebuild everything each time the profile changes. The checks
# keep bin/'s tiny-machine, the one everyone uses, and a MACHINE given
# on the command line wins.
#
# make self, make run and make run-window also run on four cores, each on a host's core (an OCaml 5
# domain, -cores-parallel), its builds with -j 4: 5 min 50 s instead of
# 11 min 50 s on one (plan_tiny_self_speed.md, step 7). That needs a
# tiny-machine built by OCaml 5, so when opam has the switch OCAML5 (as
# tests/lite.sh and mini-pi look for it) the release build is OCaml 5's,
# in _build5; without it, make self runs on one core as before (the
# cores in turns would be no faster). Only tiny-machine is OCaml 5's:
# the tools stay the default OCaml's, whose objects are the host's
# (tests/lite.sh: OCaml 5's Marshal writes other bytes). The cores make
# a run vary (which recipe starts first), not what make self checks;
# SELF_CORES= SELF_J=1 gives the one core's run, the same each time.
OCAML5 = 5.5.1
ifneq ($(filter run run-window self,$(MAKECMDGOALS)),)
DOMAINS := $(shell command -v opam > /dev/null && opam switch list -s 2> /dev/null | grep -qx $(OCAML5) && echo yes)
endif
ifeq ($(DOMAINS),yes)
RELEASE_MACHINE = $(abspath ../../_build5/default/tiny/TinyMachine/TinyMachine.exe)
RELEASE_DUNE = opam exec --switch=$(OCAML5) -- dune build --build-dir _build5
SELF_CORES = -cores 4 -cores-parallel
SELF_J = 4
else
RELEASE_MACHINE = $(abspath ../../_build_release/default/tiny/TinyMachine/TinyMachine.exe)
RELEASE_DUNE = dune build --build-dir _build_release
SELF_CORES =
SELF_J = 1
endif
ifneq ($(origin MACHINE),command line)
run run-window self self-quick: MACHINE = $(RELEASE_MACHINE)
run run-window self self-quick: | $(RELEASE_MACHINE)
endif
# -window runs another program, which tiny-machine looks for beside
# itself (TinyMachine.ml's window_open), so in the same build directory;
# run-window's variable is also its prerequisites'.
RELEASE_PROGRAMS = ./tiny/TinyMachine/TinyMachine.exe
run-window: RELEASE_PROGRAMS += ./tiny/TinyMachine/TinyMachineWindow.exe
$(RELEASE_MACHINE): FORCE
	cd ../.. && $(RELEASE_DUNE) --profile release $(RELEASE_PROGRAMS)

# how the kernel gives the processes memory (KMemory.mli)
MEMORY = partitions
O = $(if $(filter segments pages,$(MEMORY)),_make-$(MEMORY),_make)
# the size of /boot/memory, which holds the word and a newline
MEMSIZE = $(if $(filter segments,$(MEMORY)),9,6)
# where the sessions of make check, self and self-quick are
T = ../tests/TinyKernel_tests

# The build is ../Buildfile, t-IX's build by tiny-build, the same one
# that tiny-kernel runs in /src (make self), with the host's tools by
# their names there after tiny- (TINY=tiny-: tiny-ml...). For _make, it
# runs in tiny/ itself, as ../Makefile's make does: what it makes goes
# beside the sources, and tiny-build makes again what changed (by its
# digests). Another O is a build of its own (make test's and
# check.sh tiny's, which run beside the sessions' and each other's;
# MEMORY's), so it runs in O/src, a copy of tiny/'s sources made at each
# make, kept between them.
BUILD = $(call tool,tiny-build) TINY=tiny-
S = $(if $(filter _make,$(O)),..,$(O)/src)

# tiny/'s sources, the files that git knows or would know (not
# ignored), without the ones deleted and without tests/ (they are not
# the system's), as a list. They cannot be told from tiny/ by its
# directories alone, since tiny/ also holds what make built there,
# beside them: rc, ml... and the .o, which are not sources. src.img is
# the example: it is /src, which make self builds from, so it must
# hold the sources alone (the programs built here would not even fit
# in its 8 MB). ../.gitignore says what the build makes, so this list
# follows it. A tree without its .git (Docker's copy, .dockerignore) is
# asked the same through a git directory made for the occasion, empty:
# every file not ignored is then "other" (-o).
# (run in tiny/)
SOURCES = { if git rev-parse --git-dir > /dev/null 2>&1; then \
    git ls-files -co --exclude-standard; git ls-files -d; \
  else g=$$(mktemp -d) && git init -q $$g && \
    GIT_DIR=$$g/.git GIT_WORK_TREE=$$(cd .. && pwd) \
      git ls-files -o --exclude-standard; rm -rf $$g; fi; } | \
  LC_ALL=C sort | uniq -u | grep -v '^tests/'

all: $(O)/boot.img $(O)/disk.img $(O)/src.img

# The font's bytes: k_font() says where they are, and k_font_size() how
# many there are (as ML integers). The font is Plan 9's default font
# (FONT=fonts/grey.font gives Ubuntu Mono, with two bits a pixel; see
# fonts/README.md). The host alone makes it, beside the kernel's
# sources (it is in /src as it is, and the Buildfile takes it so).
FONT = fonts/plan9.font
kfont.s: $(FONT)
	printf 'k_font:\n\tla\tr13, font\n\tshli\tr13, r13, 1\n\tori\tr13, r13, 1\n\tret\n' > $@
	printf 'k_font_size:\n\tla\tr13, font_end\n\tla\tr12, font\n' >> $@
	printf '\tsub\tr13, r13, r12\n\tshli\tr13, r13, 1\n\tori\tr13, r13, 1\n\tret\nfont:\n' >> $@
	od -An -v -tu1 $(FONT) | awk 'NF { printf "\t.byte\t%s", $$1; for (i = 2; i <= NF; i++) printf ", %s", $$i; print "" }' >> $@
	printf 'font_end:\n\t.align\t4\n' >> $@

# boot.img and kernel.img are made by the Buildfile, and copied out of
# the build when they changed (so that what stands on them is not made
# again). The same build installs the system in _make/system (its bin,
# lib and examples). The Makefile's own commands are not printed (@),
# only tiny-build's, and a line for each file of _make that changed.
$(O)/boot.img: kfont.s FORCE
	@mkdir -p $(O)
	@if [ $(S) != .. ]; then mkdir -p $(S) && (cd .. && $(SOURCES)) | tar -C .. -cf - -T - | tar -C $(S) -xf - && \
	  cp kfont.s $(S)/TinyKernel/kfont.s; fi
	@rm -rf $(SYSTEM)
	@cd $(S) && MEMORY=$(MEMORY) MEMSIZE=$(MEMSIZE) \
	  $(BUILD) -j $(J) BIN=$(SYSTEM)/bin LIB=$(SYSTEM)/lib EXAMPLES=$(SYSTEM)/examples boot.img install
	@cmp -s $(S)/boot.img $(O)/boot.img || { cp $(S)/boot.img $(O)/boot.img; echo "$(O)/boot.img: changed"; }
	@cmp -s $(S)/TinyKernel/kernel.img $(O)/kernel.img || cp $(S)/TinyKernel/kernel.img $(O)/kernel.img
	@test $$(wc -c < $@) -lt 10485760 || { echo "$@: over 10 MB, where KFS.ml has its buffers"; rm $@; exit 1; }
$(O)/kernel.img: $(O)/boot.img
FORCE:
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
$(O)/disk.img: $(O)/boot.img $(MKFSBIN) FORCE
	@$(call disk,$(SYSTEM),12,$@,find . -type f | sed 's|^\./||')
# src.img holds tiny/'s sources (SOURCES, above) and the font the host
# made; they are what tiny-kernel builds itself from
$(O)/src.img: $(O)/boot.img $(MKFSBIN) FORCE
	@$(call disk,..,8,$@,$(SOURCES); echo TinyKernel/kfont.s)

# A disk of 64 MB is one of the two disks, grown. It is used for a run
# (run.img and runsrc.img: what is written there is kept from one run
# to the next, until the disk is made again), for a build on
# tiny-kernel (self.img...) and for a check session.
grown = cp $(1) $(2); truncate -s 64M $(2)
$(O)/run.img: $(O)/disk.img
	$(call grown,$<,$@)
$(O)/runsrc.img: $(O)/src.img
	$(call grown,$<,$@)
run: $(O)/boot.img $(O)/run.img $(O)/runsrc.img
	$(MACHINE) $(SELF_CORES) -d $(O)/run.img -d $(O)/runsrc.img $(O)/boot.img
run-window: $(O)/boot.img $(O)/run.img $(O)/runsrc.img
	$(MACHINE) $(SELF_CORES) -window -d $(O)/run.img -d $(O)/runsrc.img $(O)/boot.img

# make check's sessions are the files of $(T) (its README.md): a
# console's, name.expected, and a screen's, name.cksum. A session is
# added by adding its files.
CONSOLES = $(filter-out self-quick,$(basename $(notdir $(wildcard $(T)/*.expected))))
SCREENS = $(basename $(notdir $(wildcard $(T)/*.cksum)))
# What changes with the programs' code and the kernel's timing is masked
# in a console's text before it is compared:
# - a program's size in /bin (ls -l is checked for its names and links);
# - where a program died (the trap's address);
# - a ping's time;
# - tiny-vcs's hashes (its commits have the date of their second, the
#   boot's and the ticks since);
# - an address, 0x and three digits or more (trace's pointers, a jump's
#   target, a value stack's slot);
# - a backtrace's place in each function (main+0x1c4).
# These follow the code's size. What trace and debug show of the code is
# not masked: the calls and their results, the frames' names and their
# integers.
MASK = -e 's|^(%? ?[-d] +[0-9]+) +[0-9]+ ((/boot)?/bin/)|\1 * \2|' -e 's|: trap ([0-9]+) at [0-9]+,|: trap \1 at *,|' -e 's|in [0-9.]+ ms$$|in * ms|' \
	-e 's|[0-9a-f]{40}|*|g' -e 's|^(%? ?)[0-9a-f]{10} |\1* |' \
	-e 's|^([0-9]+[[:blank:]]+[^+[:blank:]]+)\+0x[0-9a-f]+|\1+*|' -e 's|0x[0-9a-f]{3,}|0x*|g'
# $(call compare,recording,output,what): the output against its
# recording, or made the recording under RECORD=1
compare = $(if $(RECORD),cp $(2) $(1),diff $(1) $(2) || { echo "tiny-kernel: $(3)"; exit 1; })

# (The machine's date is fixed, 2026-01-01 in seconds since 2000, so
# that a run is the same each time, for tiny-vcs's commits and the
# files' dates. It needs override because a tiny-machine can be given as
# MACHINE on the command line.)
check check-parts self self-quick: override MACHINE := $(MACHINE) -date 820540800 -seed 1
# The sessions run side by side, J at a time unless make was given -j
# (one after the other, they would take some 15 minutes), and each one
# that fails says so (-k). Each session's files are $(O)/check/name.*:
# its disk, its text, its screen and its sound. check-name runs one
# session alone, by check-parts on it.
J = 32
check: $(O)/boot.img
	rm -rf $(O)/check; mkdir -p $(O)/check
	$(MAKE) $(if $(findstring jobserver,$(MAKEFLAGS)),,-j$(J)) -k check-parts
	rm -rf $(O)/check && echo "tiny-kernel: check ok"
check-parts: $(CONSOLES:%=$(O)/check/%.out) $(SCREENS:%=$(O)/check/%.sum) $(HEARD)
HEARD = $(O)/check/tetris.wav.heard
check-%: $(O)/boot.img
	rm -rf $(O)/check/$*.*; mkdir -p $(O)/check
	$(MAKE) check-parts CONSOLES='$(filter $*,$(CONSOLES))' SCREENS='$(filter $*,$(SCREENS))' HEARD=

# Each session has its own copy of the system's disk, the root, grown
# (what it writes stays there): $(D). A session is a boot, on that disk,
# with the session's own flags (FLAGS_name), and its output masked.
D = -d $(O)/check/$(basename $(@F)).img
$(O)/check/%.img: $(O)/disk.img
	$(call grown,$<,$@)
BOOT = $(TIMEOUT) 600 $(MACHINE) $(D)
MASKED = sed -E $(MASK) > $@
$(O)/check/%.out: $(T)/%.keys $(O)/check/%.img
	$(BOOT) $(FLAGS_$*) $(O)/boot.img < $< | $(MASKED)
	$(call compare,$(T)/$*.expected,$@,$*: another console ($@))
$(O)/check/%.out: $(T)/%.events $(O)/check/%.img
	$(BOOT) -events $< $(O)/boot.img | $(MASKED)
	$(call compare,$(T)/$*.expected,$@,$*: another console ($@))
$(O)/check/%.sum: $(T)/%.events $(O)/check/%.img
	$(BOOT) -net ../tests/www -events $< -screen $(O)/check/$*.ppm $(O)/boot.img > /dev/null
	cksum < $(O)/check/$*.ppm > $@
	$(call compare,$(T)/$*.cksum,$@,$*.events: another screen ($(O)/check/$*.ppm))

# The sessions' own flags: the network, against tiny-machine's end of
# the wire (-net: the directory it serves), and toolchain's second disk,
# the sources (/src)
FLAGS_ping = -net .
FLAGS_getwww = -net ../tests/www
FLAGS_toolchain = -d $(O)/check/toolchain.src.img
$(O)/check/toolchain.out: $(O)/check/toolchain.src.img
$(O)/check/toolchain.src.img: $(O)/src.img
	$(call grown,$<,$@)

# The sessions with rules of their own. put's files, kept by
# tiny-machine's end of the wire, are there at the second boot.
$(O)/check/put.out: $(T)/put.keys $(T)/put-2.keys $(O)/check/put.img
	rm -rf $(O)/check/put.kept; mkdir $(O)/check/put.kept
	{ $(BOOT) -net $(O)/check/put.kept $(O)/boot.img < $(T)/put.keys; \
	  cat $(O)/check/put.kept/notes; wc -c < $(O)/check/put.kept/numbers | tr -d ' '; \
	  $(BOOT) -net $(O)/check/put.kept $(O)/boot.img < $(T)/put-2.keys; } | $(MASKED)
	$(call compare,$(T)/put.expected,$@,put: another console ($@))
# get loses a packet (the wire's trace says so), and its file is whole
$(O)/check/get.out: $(T)/get.keys $(O)/check/get.img
	$(BOOT) -net ../tests/www -net-lose 7 -net-trace $(O)/boot.img < $< 2> $(O)/check/get.trace | $(MASKED)
	cut -c15- $(O)/check/get.trace | grep -q '^x ' && echo "the wire: a packet lost" >> $@
	$(call compare,$(T)/get.expected,$@,get: another console ($@))
# disk boots three times on a blank disk, which the kernel formats
$(O)/check/disk.out: $(T)/disk.keys $(T)/disk-2.keys $(T)/disk-3.keys
	rm -f $(O)/check/disk.img
	for k in $^; do $(BOOT) $(O)/boot.img < $$k; done | $(MASKED)
	$(call compare,$(T)/disk.expected,$@,disk: another console ($@))
# tetris's music must be heard, and play's and wwwplay's sounds are
# checked by their sums (the README)
$(O)/check/tetris.wav.heard: $(O)/check/tetris.wav.img
	$(BOOT) -events $(T)/tetris.events -audio $(O)/check/tetris.wav $(O)/boot.img > /dev/null
	n=$$(wc -c < $(O)/check/tetris.wav); \
	  s=$$(tail -c +45 $(O)/check/tetris.wav | LC_ALL=C tr -d '\200' | wc -c); \
	  echo "$$n bytes, $$s samples not silent" > $@; \
	  [ $$n -gt 100000 ] && [ $$((s * 2)) -gt $$n ] || \
	  { echo "tiny-kernel: tetris.events: no music ($(O)/check/tetris.wav: $$n bytes, $$s not silent)"; exit 1; }
$(O)/check/korobeiniki.wav.sum: $(T)/korobeiniki.keys $(O)/check/korobeiniki.wav.img
	$(BOOT) -audio $(O)/check/korobeiniki.wav $(O)/boot.img < $< > /dev/null
	cksum < $(O)/check/korobeiniki.wav > $@
	$(call compare,$(T)/korobeiniki.wav.cksum,$@,play: other sounds ($(O)/check/korobeiniki.wav))
$(O)/check/wwwplay.sum: $(T)/wwwplay.events $(O)/check/wwwplay.img
	$(BOOT) -net ../tests/www -events $< -screen $(O)/check/wwwplay.ppm -audio $(O)/check/wwwplay.wav $(O)/boot.img > /dev/null
	cksum < $(O)/check/wwwplay.ppm > $@
	$(call compare,$(T)/wwwplay.cksum,$@,wwwplay.events: another screen ($(O)/check/wwwplay.ppm))
	cksum < $(O)/check/wwwplay.wav > $@.wav
	diff $(T)/korobeiniki.wav.cksum $@.wav || { echo "tiny-kernel: wwwplay.events: other sounds ($(O)/check/wwwplay.wav)"; exit 1; }

# tiny-kernel building itself (plan_tiny_self_hosting.md, step 8). It
# boots on the two disks grown to 64 MB, and the first shell runs build
# all boot.img in /src, with the Buildfile the host's build ran
# (self.keys), and keeps the image in /usr/glenda/self. build install
# puts what it built in /bin, /lib and /examples, over the host's (so
# the builds after it run tiny-kernel's own tools). Then come three
# more builds:
# - after a comment is added to a module (the module is compiled again,
#   its object is the same, and nothing more is done, no link);
# - after a line is added to a program (it is compiled again and the
#   program is linked again; calc is the disk's, so the image is not
#   made again);
# - after nothing (everything is up to date).
# Each build's transcript is kept there (first.log...). The shell prints
# a line of facts for each rebuild, how many units it compiled and
# whether it linked, and those facts are checked here. The transcript's
# lines are not checked, since a unit, a program or a flag added would
# change them, and nothing is compared with a recording. The image of
# the first build, read from the disk by KFS_tests' Cat, must be
# _make/boot.img, byte for byte: the same sources are built by the
# host's tools and by tiny-kernel's, so a change of the code changes
# both, and a difference means that a tool of tiny-kernel's (tiny-ml's
# code, the runtime, the kernel) is wrong. And each file that build
# install put on the disk must be the host's, _make/system's. Its builds
# run with -j 4 on four cores when tiny-machine has OCaml 5's domains
# (SELF_CORES, above): on the author's Mac about 6 minutes, 12 on one
# core (50 before
# plan_tiny_self_speed.md), so it is not in check. None of these checks
# depends on the order the recipes ran in, which the cores change.
FSCAT = $(abspath ../../_build/default/tiny/tests/KFS_tests/Cat.exe)
self: $(O)/boot.img $(O)/disk.img $(O)/src.img
	$(call grown,$(O)/disk.img,$(O)/self.img); $(call grown,$(O)/src.img,$(O)/selfsrc.img)
	sed 's|^build |build -j $(SELF_J) |' $(T)/self.keys | $(TIMEOUT) 36000 $(MACHINE) $(SELF_CORES) -d $(O)/self.img -d $(O)/selfsrc.img $(O)/boot.img > $(O)/self.out
	for f in 'comment: compiled 1 linked 0' 'calc: compiled 1 linked 1 image 0' 'last: compiled 0 linked 0'; do \
	  grep -q "$$f" $(O)/self.out || { echo "tiny-kernel: self: not \"$$f\":"; cat $(O)/self.out; exit 1; }; done
	$(FSCAT) $(O)/self.img usr/glenda/self/first.img > $(O)/self.boot.img
	cmp $(O)/boot.img $(O)/self.boot.img
	cd $(SYSTEM) && for f in $$(find . -type f | sed 's|^\./||'); do \
	  $(FSCAT) $(abspath $(O))/self.img $$f | cmp -s - $$f || { echo "tiny-kernel: self: /$$f not the host's"; exit 1; }; done
	rm $(O)/self.img $(O)/selfsrc.img $(O)/self.out $(O)/self.boot.img && echo "tiny-kernel: self ok, its image the host's"

# self in minutes: a few of the Buildfile's targets are built in /src,
# ping (cc, as, ld) and the library (ml, ar), and each one is compared
# with the host's in the system's disk (self-quick.keys: cmp). What the
# shell printed must be self-quick.expected, once masked by MASK (the
# build's transcript is in /usr/glenda/quick.log). The kernel is not
# linked here; make self links it.
self-quick: $(O)/boot.img $(O)/disk.img $(O)/src.img
	$(call grown,$(O)/disk.img,$(O)/self-quick.img); $(call grown,$(O)/src.img,$(O)/self-quicksrc.img)
	$(TIMEOUT) 1800 $(MACHINE) -d $(O)/self-quick.img -d $(O)/self-quicksrc.img $(O)/boot.img < $(T)/self-quick.keys > $(O)/self-quick.out
	sed -E $(MASK) $(O)/self-quick.out | diff $(T)/self-quick.expected -
	rm $(O)/self-quick.img $(O)/self-quicksrc.img $(O)/self-quick.out && echo "tiny-kernel: self-quick ok, ping and the library the host's"

# (tiny/'s build too: what it made beside the sources, and the font)
clean:
	rm -rf $(O)
	cd .. && $(BUILD) clean
	rm -f kfont.s

.PHONY: all run run-window check check-parts self self-quick clean FORCE
.SECONDARY:
