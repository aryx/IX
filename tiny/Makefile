# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Build and test t-IX from tiny/ itself, as ../Makefile's tix, test-tix
# and self-tix targets do from the top. t-IX builds itself in three
# stages, as a compiler does:
#
#   stage 0  make stage0  the tools stage 1 runs (tiny-ml, tiny-ld...),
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
#   tiny-machine (run, check, self), copy tiny/ for a build of its own
#   (git, tar). Their comments say how the host drives t-IX.
# A file that the host would make for the Buildfile (a generated
# source) breaks the division: it is a source, or a Buildfile's rule
# (TinyKernel/kfont.s takes the font by .incbin; old: this Makefile
# made it with od and awk).
#
# Here are the targets:
#
#   make         builds t-IX with its own tools, here, beside the sources:
#                make stage0, then tiny-build TINY=tiny- over the Buildfile,
#                as build in /src does under t-IX (the programs, the
#                kernel, and the manifests mini-analyze reads; 2 s, 1 s
#                when nothing changed)
#   make rc      any other target is the Buildfile's: tiny-build TINY=tiny-
#                rc, as build rc under t-IX (make boot.img, make depend)
#   make host    builds all the tiny programs for the host with dune, in
#                ../bin (stage 0's and tiny-tetris, tiny-emacs, tiny-www...;
#                from here, dune builds tiny/ alone: a no-op takes 0.6 s,
#                against 4 s for the whole tree); a convenience, ix built
#                by ix being the way to build it
#   make stage0  builds only the tools the targets here run (the
#                others depend on it)
#   make test    runs the shared jobs of make test-lite and t-IX's own
#                (a minute)
#   make run     runs tiny-kernel on tiny-machine, with sh on the console
#                (make stage0 first, for the tools; then TinyKernel/'s make
#                run, which builds the boot image)
#   make run-window  does the same in a window (tiny-machine -window)
#   make self-quick  has t-IX build a few of its own targets on
#                tiny-kernel, and compares them with the host's (25 s)
#   make self    has t-IX build itself on tiny-kernel, and checks that the
#                image is the same as the host's (6 minutes on the
#                author's Mac, about 30 on a Neoverse N1; both
#                targets are TinyKernel/'s, and O=dir builds in another
#                directory than TinyKernel/_make)
#   make check   checks t-IX's code with mini-analyze -caps, -dead, -bugs
#                and -exn, each against its recording (../Makefile's
#                check-tix, which builds the analyzer first; 20 s)
#   make loc     counts t-IX's lines alone (../scripts/stats/loc.py -t
#                counts the files git knows, and lists those set apart at
#                the end)
#   make clean   removes what the targets above wrote here: build clean's
#                files, TinyKernel/'s builds, the steps' builds, and
#                tiny-build's digests (dune's _build belongs to the whole
#                tree, so ../Makefile's clean removes it). To run after a
#                change to a tool, tiny-ml, tiny-as...: the digests are
#                of the recipes and the sources, not of the tools (t-IX
#                does not imitate m-IX's dependencies on its tools, for
#                simplicity)
#
# The tiny programs that ix builds are built by the mkfile (mini-mk).
# tiny-kernel has its own Makefile (TinyKernel/: make run, make check),
# which runs the same build here for its images.

# The tools by their names on the host, tiny-ml... (../bin is dune's),
# tiny-shell running the recipes
export PATH := $(abspath ../bin):$(PATH)
# tiny-build by its path: make 3.81 (macOS's) runs a command without a
# shell from the PATH it started with, not the one exported above (the
# recipes' tools, run by tiny-build, find the exported one)
BUILD = $(abspath ../bin)/tiny-build TINY=tiny- -j 32

# stage 1
all: stage0
	$(BUILD)

# stage 0: tiny/'s programs, and the tools the targets here run: stage
# 1's (tiny-build, tiny-shell for its recipes, and those of the
# recipes), and the kernel's (tiny-mkfs, tiny-machine). Each is named:
# ../bin holds the whole tree's links (_build/install), which a dune
# build at the top makes and one here does not
TOOLS = tiny-build tiny-shell tiny-ml tiny-cc tiny-as tiny-ld tiny-ar \
  tiny-mkfs tiny-machine

# the other public names of tiny/'s dune files, for make host's links
PROGRAMS = tiny-calc tiny-cpu tiny-db tiny-editor tiny-emacs \
  tiny-machine-fetch tiny-machine-socket tiny-machine-window tiny-mkfat \
  tiny-office tiny-orrery tiny-play tiny-prof tiny-tetris tiny-troff \
  tiny-utils tiny-vcs tiny-www

INSTALLED = ../_build/install/default/bin

stage0:
	dune build @default $(TOOLS:%=$(INSTALLED)/%)
host:
	dune build @default $(TOOLS:%=$(INSTALLED)/%) $(PROGRAMS:%=$(INSTALLED)/%)

test:
	../tests/lite.sh tix

# TinyKernel/'s targets, run after dune has built the tools they use
# (self: stage 2)
KERNEL_TARGETS = run run-window self self-quick
$(KERNEL_TARGETS): stage0
	$(MAKE) -C TinyKernel $@

check: stage0
	dune build ../analyzers/Main.exe
	$(MAKE) -C .. check-tix

loc:
	cd .. && scripts/stats/loc.py -t

# (tiny-build and tiny-shell first: TinyKernel's clean runs the
# Buildfile's, which knows what it made, and a dune clean or a fresh
# clone has no ../bin)
clean:
	dune build $(INSTALLED)/tiny-build $(INSTALLED)/tiny-shell
	$(MAKE) -C TinyKernel clean
	$(MAKE) -C TinyKernel/steps clean
	find . -name .tiny-build -type f -exec rm -f {} +

PHONY = all host stage0 test $(KERNEL_TARGETS) check loc clean

# Any other target given is the Buildfile's (make rc, make boot.img), a
# rule for each, not .DEFAULT, which a target that is a file, rc once
# built, would not reach
BUILD_GOALS = $(filter-out $(PHONY),$(MAKECMDGOALS))
ifneq ($(BUILD_GOALS),)
$(BUILD_GOALS): stage0
	$(BUILD) $@
endif
.PHONY: $(PHONY) $(BUILD_GOALS)
