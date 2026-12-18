# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Build, test and count u-IX from micro/ itself, as tiny/Makefile does
# for t-IX. u-IX has no build of its own yet: the host's micro-ml (by
# OCaml and dune) compiles the boot image, and the boot compiles the
# rest from the disk. Each script of tests/ does both, in a directory
# of its own.
#
# Here are the targets:
#
#   make         builds the host's micro-ml and micro-machine with dune
#                (from here, dune builds micro/ alone)
#   make run     runs u-IX with the shell on the console (ui/Console):
#                each line a command or a phrase, its answer printed;
#                the boot image and the system's files given on the
#                console, loaded from the disk, kept in _make/disk from
#                a run to the next (run.sh)
#   make run-window  does the same in a window of the host's, with the
#                Tool and the Log viewers, the keys and the mouse
#                (ui/System); ../micro-machine [-window] u-ix does the
#                same from the root, as ../tiny-machine for t-IX
#   make tix     builds micro-machine.texe and micro-ml.texe, u-IX's
#                machine and compiler for t-IX, here, with t-IX's tools
#                beside their sources (the Buildfile), against t-IX's
#                build (make -C ../tiny images)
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
#                clean's files and _make (u-IX's disk among them)

# t-IX's tools by their names on the host, tiny-ml... (../bin is dune's),
# tiny-shell running the recipes; tiny-build itself by its path, as
# tiny/Makefile says why
BIN = $(abspath ../bin)
export PATH := $(BIN):$(PATH)
BUILD = $(BIN)/tiny-build TINY=tiny-

all:
	dune build @default

run: all
	./run.sh
# (tiny-machine-window: micro-machine -window shows the screen in it)
run-window: all
	dune build ../tiny/TinyMachine/TinyMachineWindow.exe
	./run.sh -window

tix:
	$(BUILD)

test:
	../tests/lite.sh uix

check:
	$(MAKE) -C .. check-uix

loc:
	cd .. && scripts/stats/loc.py -u

clean:
	$(BUILD) clean
	rm -rf _make .tiny-build

.PHONY: all run run-window tix test check loc clean
