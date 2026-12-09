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
#   make run     runs u-IX with the toplevel on the console (ui/Console):
#                each line a phrase, its value printed with its type;
#                the boot image and the system's files given on the
#                console, loaded from the disk, kept in _make/disk from
#                a run to the next (run.sh)
#   make run-window  does the same in a window of the host's, with the
#                Tool and the Log viewers, the keys and the mouse
#                (ui/System)
#   make test    runs the shared jobs of make test-lite and u-IX's own
#                (../tests/lite.sh uix: the corpus, the machine, the
#                compiler, the boot, the screens, u-IX's rules)
#   make test-long  has micro-ml compile itself on u-IX, from the disk,
#                and checks that the image is the host's, byte for byte
#                (tests/self.sh, 15 s on the author's Mac; ../Makefile's
#                test-long runs it)
#   make check   checks u-IX's code: its own rules by mini-analyze -bugs
#                (kernel/analyze.dl, tests/analyze.sh), and every
#                directory type-checked by OCaml against its .mli files
#                (lib/ocaml_check.sh). make test runs both too; the
#                checks of tiny/'s make check (-caps, -dead, -exn...) do
#                not know micro/ yet
#   make loc     counts u-IX's lines alone (../scripts/stats/loc.py -u:
#                the files git knows, without the header comments, as
#                the budget counts them)

all:
	dune build @default

run: all
	./run.sh
# (tiny-machine-window: micro-machine -window shows the screen in it)
run-window: all
	dune build ../tiny/TinyMachine/TinyMachineWindow.exe
	./run.sh -window

test:
	../tests/lite.sh uix

test-long: all
	./tests/self.sh

check: all
	dune build ../analyzers/Main.exe
	./tests/analyze.sh
	./lib/ocaml_check.sh

loc:
	cd .. && scripts/stats/loc.py -u

.PHONY: all run run-window test test-long check loc
