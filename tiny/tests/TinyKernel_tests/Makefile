# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# tiny-kernel's sessions, each a boot of TinyKernel.ml on tiny-machine
# compared with its recording (README.md says what each one checks):
#
#   make              runs them side by side (a minute)
#   make check-name   runs one alone (make check-rc); RECORD=1 records
#                     it, or all of them with make
#   make self         has tiny-kernel build its image from /src, and
#                     checks that it is the host's, byte for byte
#   make self-quick   does the same for a few of its targets (25 s)
#
# The images are ../../Makefile's (make images: boot.img, disk.img,
# src.img in its _make; O=dir, an absolute path, for others). self and
# self-quick are usually run from there (make self in tiny/), which
# gives them its release tiny-machine on four cores; here they run on
# bin/'s.

BIN = $(abspath ../../../bin)
MACHINE = $(BIN)/tiny-machine
# GNU timeout puts itself and the machine in a process group of their
# own, out of the terminal's: Ctrl-C then reached make alone, which
# waited for the machine (make self: 10 hours). --foreground leaves
# them in make's group (the machine is one process, still killed at
# the end).
TIMEOUT = timeout --foreground
SELF_CORES =
SELF_J = 1

O = ../../_make
check:
# (O for tiny/'s make: absolute)
images:
	@$(MAKE) --no-print-directory -C ../.. images O=$(abspath $(O))

# A run's disk is one of the two disks grown to 64 MB, what it writes
# kept there (KFS.mli's fs_mount uses the disk whole)
grown = cp $(1) $(2); truncate -s 64M $(2)

# make check's sessions are the files here: a console's, name.expected,
# and a screen's, name.cksum. A session is added by adding its files.
CONSOLES = $(filter-out self-quick,$(basename $(wildcard *.expected)))
SCREENS = $(basename $(wildcard *.cksum))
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
check: images
	rm -rf $(O)/check; mkdir -p $(O)/check
	$(MAKE) $(if $(findstring jobserver,$(MAKEFLAGS)),,-j$(J)) -k check-parts
	rm -rf $(O)/check && echo "tiny-kernel: check ok"
check-parts: $(CONSOLES:%=$(O)/check/%.out) $(SCREENS:%=$(O)/check/%.sum) $(HEARD)
HEARD = $(O)/check/tetris.wav.heard
check-%: images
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
$(O)/check/%.out: %.keys $(O)/check/%.img
	$(BOOT) $(FLAGS_$*) $(O)/boot.img < $< | $(MASKED)
	$(call compare,$*.expected,$@,$*: another console ($@))
$(O)/check/%.out: %.events $(O)/check/%.img
	$(BOOT) -events $< $(O)/boot.img | $(MASKED)
	$(call compare,$*.expected,$@,$*: another console ($@))
$(O)/check/%.sum: %.events $(O)/check/%.img
	$(BOOT) -net ../www -events $< -screen $(O)/check/$*.ppm $(O)/boot.img > /dev/null
	cksum < $(O)/check/$*.ppm > $@
	$(call compare,$*.cksum,$@,$*.events: another screen ($(O)/check/$*.ppm))

# The sessions' own flags: the network, against tiny-machine's end of
# the wire (-net: the directory it serves), and toolchain's second disk,
# the sources (/src)
FLAGS_ping = -net .
FLAGS_getwww = -net ../www
FLAGS_toolchain = -d $(O)/check/toolchain.src.img
$(O)/check/toolchain.out: $(O)/check/toolchain.src.img
$(O)/check/toolchain.src.img: $(O)/src.img
	$(call grown,$<,$@)

# The sessions with rules of their own. put's files, kept by
# tiny-machine's end of the wire, are there at the second boot.
$(O)/check/put.out: put.keys put-2.keys $(O)/check/put.img
	rm -rf $(O)/check/put.kept; mkdir $(O)/check/put.kept
	{ $(BOOT) -net $(O)/check/put.kept $(O)/boot.img < put.keys; \
	  cat $(O)/check/put.kept/notes; wc -c < $(O)/check/put.kept/numbers | tr -d ' '; \
	  $(BOOT) -net $(O)/check/put.kept $(O)/boot.img < put-2.keys; } | $(MASKED)
	$(call compare,put.expected,$@,put: another console ($@))
# get loses a packet (the wire's trace says so), and its file is whole
$(O)/check/get.out: get.keys $(O)/check/get.img
	$(BOOT) -net ../www -net-lose 7 -net-trace $(O)/boot.img < $< 2> $(O)/check/get.trace | $(MASKED)
	cut -c15- $(O)/check/get.trace | grep -q '^x ' && echo "the wire: a packet lost" >> $@
	$(call compare,get.expected,$@,get: another console ($@))
# disk boots three times on a blank disk, which the kernel formats
$(O)/check/disk.out: disk.keys disk-2.keys disk-3.keys
	rm -f $(O)/check/disk.img
	for k in $^; do $(BOOT) $(O)/boot.img < $$k; done | $(MASKED)
	$(call compare,disk.expected,$@,disk: another console ($@))
# tetris's music must be heard, and play's and wwwplay's sounds are
# checked by their sums (the README)
$(O)/check/tetris.wav.heard: $(O)/check/tetris.wav.img
	$(BOOT) -events tetris.events -audio $(O)/check/tetris.wav $(O)/boot.img > /dev/null
	n=$$(wc -c < $(O)/check/tetris.wav); \
	  s=$$(tail -c +45 $(O)/check/tetris.wav | LC_ALL=C tr -d '\200' | wc -c); \
	  echo "$$n bytes, $$s samples not silent" > $@; \
	  [ $$n -gt 100000 ] && [ $$((s * 2)) -gt $$n ] || \
	  { echo "tiny-kernel: tetris.events: no music ($(O)/check/tetris.wav: $$n bytes, $$s not silent)"; exit 1; }
$(O)/check/korobeiniki.wav.sum: korobeiniki.keys $(O)/check/korobeiniki.wav.img
	$(BOOT) -audio $(O)/check/korobeiniki.wav $(O)/boot.img < $< > /dev/null
	cksum < $(O)/check/korobeiniki.wav > $@
	$(call compare,korobeiniki.wav.cksum,$@,play: other sounds ($(O)/check/korobeiniki.wav))
$(O)/check/wwwplay.sum: wwwplay.events $(O)/check/wwwplay.img
	$(BOOT) -net ../www -events $< -screen $(O)/check/wwwplay.ppm -audio $(O)/check/wwwplay.wav $(O)/boot.img > /dev/null
	cksum < $(O)/check/wwwplay.ppm > $@
	$(call compare,wwwplay.cksum,$@,wwwplay.events: another screen ($(O)/check/wwwplay.ppm))
	cksum < $(O)/check/wwwplay.wav > $@.wav
	diff korobeiniki.wav.cksum $@.wav || { echo "tiny-kernel: wwwplay.events: other sounds ($(O)/check/wwwplay.wav)"; exit 1; }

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
# (SELF_CORES, ../../Makefile): on the author's Mac about 6 minutes, 12
# on one core (50 before plan_tiny_self_speed.md), so it is not in
# check. None of these checks depends on the order the recipes ran in,
# which the cores change. Last, the instructions of the whole, against
# those recorded (self_speed.sh).
FSCAT = $(abspath ../../../_build/default/tiny/tests/KFS_tests/Cat.exe)
SYSTEM = $(abspath $(O))/system
self: images
	$(call grown,$(O)/disk.img,$(O)/self.img); $(call grown,$(O)/src.img,$(O)/selfsrc.img)
	sed 's|^build |build -j $(SELF_J) |' self.keys | $(TIMEOUT) 36000 $(MACHINE) $(SELF_CORES) -d $(O)/self.img -d $(O)/selfsrc.img $(O)/boot.img > $(O)/self.out 2> $(O)/self.err || { cat $(O)/self.err; exit 1; }
	cat $(O)/self.err
	for f in 'comment: compiled 1 linked 0' 'calc: compiled 1 linked 1 image 0' 'last: compiled 0 linked 0'; do \
	  grep -q "$$f" $(O)/self.out || { echo "tiny-kernel: self: not \"$$f\":"; cat $(O)/self.out; exit 1; }; done
	$(FSCAT) $(O)/self.img usr/glenda/self/first.img > $(O)/self.boot.img
	cmp $(O)/boot.img $(O)/self.boot.img
	cd $(SYSTEM) && for f in $$(find . -type f | sed 's|^\./||'); do \
	  $(FSCAT) $(abspath $(O))/self.img $$f | cmp -s - $$f || { echo "tiny-kernel: self: /$$f not the host's"; exit 1; }; done
	./self_speed.sh $(O)/self.err
	rm $(O)/self.img $(O)/selfsrc.img $(O)/self.out $(O)/self.err $(O)/self.boot.img && echo "tiny-kernel: self ok, its image the host's"

# self in minutes: a few of the Buildfile's targets are built in /src,
# ping (cc, as, lk) and the library (ml, ar), and each one is compared
# with the host's in the system's disk (self-quick.keys: cmp). What the
# shell printed must be self-quick.expected, once masked by MASK (the
# build's transcript is in /usr/glenda/quick.log). The kernel is not
# linked here; make self links it.
self-quick: images
	$(call grown,$(O)/disk.img,$(O)/self-quick.img); $(call grown,$(O)/src.img,$(O)/self-quicksrc.img)
	$(TIMEOUT) 1800 $(MACHINE) -d $(O)/self-quick.img -d $(O)/self-quicksrc.img $(O)/boot.img < self-quick.keys > $(O)/self-quick.out
	sed -E $(MASK) $(O)/self-quick.out | diff self-quick.expected -
	rm $(O)/self-quick.img $(O)/self-quicksrc.img $(O)/self-quick.out && echo "tiny-kernel: self-quick ok, ping and the library the host's"

.PHONY: images check check-parts self self-quick
.SECONDARY:
