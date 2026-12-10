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
#                compiler and its fixpoint, the boot, the screens, u-IX's
#                rules)
#   make check   checks u-IX's code with mini-analyze -dead, -exn and
#                -comments, each against its recording (../Makefile's
#                check-uix; analyzers/datalog/tests/check.sh micro). u-IX's
#                own rules by -bugs (tests/analyze.sh) and OCaml's types
#                (lib/ocaml_check.sh) are make test's
#   make loc     counts u-IX's lines alone (../scripts/stats/loc.py -u:
#                the files git knows, without the header comments, as
#                the budget counts them)

all:
	dune build @default

# The runs use micro-machine built by dune's release profile, 1.4 times
# faster: the dev profile's -opaque keeps Word's load and store out of
# the machine's loop (machine/Word.ml); its own build directory, as
# tiny/'s runs have, so that dune build does not build all again
RELEASE = cd .. && dune build --profile release --build-dir _build_release
MM = $(abspath ../_build_release/default/micro/machine/MicroMachine.exe)
run: all
	$(RELEASE) ./micro/machine/MicroMachine.exe
	MM=$(MM) ./run.sh
# (tiny-machine-window: micro-machine -window shows the screen in it)
run-window: all
	$(RELEASE) ./micro/machine/MicroMachine.exe \
	  ./tiny/TinyMachine/TinyMachineWindow.exe
	MM=$(MM) ./run.sh -window

test:
	../tests/lite.sh uix

check:
	$(MAKE) -C .. check-uix

loc:
	cd .. && scripts/stats/loc.py -u

.PHONY: all run run-window test check loc
