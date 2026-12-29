###############################################################################
# Prelude
###############################################################################

# The usual entry points: make, which builds ix by ix (make stage0
# first, dune's build of the tools), and make test, which you run before each
# commit and which takes two minutes (docs/testing.md). Below them are
# the targets that check ix built by ix (make test-ix...) and the one
# that tests everything (make test-all).
#
# ix builds itself in three stages, as a compiler does:
#
#   stage 0  make stage0  the tools stage 1 runs (mini-ml, mini-ld...),
#                       by OCaml and dune, in bin/ (make host: all of
#                       dune's build, the tests' programs among them)
#   stage 1  make       ix, by stage 0's tools, in _mk/7
#   stage 2  make self  ix, by stage 1's tools in its own systems, t-IX
#                       in tiny-kernel and m-IX in mini-9pi: each file
#                       the same as stage 1's, byte for byte (make
#                       test-ix-fixpoint: stage 2 on the host)

###############################################################################
# Main targets
###############################################################################

# (the mkfiles' recipes are rc scripts, run by mini-rc: see
# mkfiles/mkconfig)
export MINI = mini-
# mini-mk's jobs, 1 by default as Plan 9's mk: 8 directories at once,
# each with 8 jobs of its own (as tests/lite.sh). make when nothing
# changed: 3.5 s, against 14 s for one at a time; a whole build: 30 s,
# against almost 5 minutes. NPROC=n make another count.
export NPROC ?= 8
# make builds ix by ix, as on m-IX itself: make stage0, then mini-mk over
# the mkfiles (the top mkfile's all), into _mk/7. Any other target is
# the top mkfile's, make libs, make lib_core.dir, make install, make
# depend, as mk libs... in /src on mini-9pi's card (make ix: make's old
# name). make host is dune's build of everything, the tools of ix's
# first build among them (bin/): a convenience, fast, with recent
# OCaml compilers and OCaml 5's domains for some programs, ix built by
# ix being the way to build it.
# stage 1
all: stage0
	$(IXPATH) mini-mk
# stage 0: the tools of mkfiles/mkconfig, those the top mkfile's
# targets run (a build from nothing with them alone in bin/, 2026-11-26).
# Fresh: 10 s, against 34 for make host; nothing changed: 0.5 s,
# against 4. (The kernels' mkfiles run more: mini-singml, mini-qemu;
# their targets depend on host.)
STAGE0 = ml cc asm ar ld lex yacc walk rc mk
stage0:
	dune build $(STAGE0:%=_build/install/default/bin/mini-%)
host:
	dune build
# tix builds t-IX alone (tiny/) and mix builds m-IX (the rest), as
# test-tix and test-mix do. When nothing changed, they take 0.6 s and
# 3 s where make host takes 4 s, because dune checks every rule of what
# it builds, each time.
tix:
	dune build ./tiny
MIX_DIRS = $(filter-out tiny/ docs/ bin/ _%, $(wildcard */))
mix:
	dune build $(MIX_DIRS:%/=./%)

# host-install puts the mini- and tiny- programs in opam's bin, for
# the mkfiles (when ix is built by ix, with mini-mk and then
# mkfiles/check.sh) and for use anywhere. (make install is the top
# mkfile's: the libraries where examples/ links them.)
host-install: host
	dune install

# What the builds make, and who makes it (rm -rf of what is not there
# is nothing):
#  _build          dune's default build (dune clean)
#  _build5         dune by OCaml 5.5: make test's (tests/lite.sh),
#                  mini-pi's, TinyKernel's run and self when opam has it
#  _build_release  dune --profile release by the host's OCaml:
#                  TinyKernel's run and self without OCaml 5.5
#  _mk             what the mkfiles build by mini-mk (_mk/7, _mk/5,
#                  _mk/$O-$OS off Linux)
#  _make*          what the Makefiles make, wherever they are (as
#                  .dockerignore's **/_make*): the kernels' (_make/9pi...)
#                  and tiny/'s (its _make, TinyKernel/steps/_make)
# Not removed: configure's _cross (musl, OCaml cross: long to redo) and
# Makefile.config; rm -rf _cross Makefile.config and rerun ./configure.
clean:
	dune clean
	rm -rf _mk _build5 _build_release
	find . \( -name .git -o -name .claude -o -name '_build*' \) -prune -o -name '_make*' -type d -prune -exec rm -rf {} +

# (tiny-cc and tiny-ml are run on random programs in $(TINY_W), against
# the host's cc and OCaml; see tiny/tests/TinyC_fuzz.py and
# TinyML_fuzz.py)
TINY_W = /tmp/ix-tiny
# make test is the gate, which is make test-lite (below). make test-long
# runs, one after the other, the long forms of what the gate runs short;
# it is the suite "long" of test-all. It runs the random tests with
# their full counts, tiny-cc's and tiny-ml's fuzzers, tiny-kernel's
# steps and its whole check (26 sessions, with their screens and
# sounds), the decoders on random words and on their system
# instructions (docs/plans/done/plan_tests.md), u-IX on t-IX at length
# (micro-ml run there, u-IX resumed, its window: micro/tests/
# tiny_long.sh, some 4 minutes), t-IX in m-IX (tiny-machine booting
# tiny-kernel on mini-9pi's card under QEMU, some 2 minutes), seven
# sessions of mini-9pi's windows and programs, their screens as recorded
# (some 3 minutes), and make check. It also runs eight short checks that
# no suite ran until
# 2026-12-29 (under a minute together): the kernel's USB mice and its
# two file systems, on the host; mini-qemu's sound; tiny-utils against
# m-IX's utilities; the playground's path finding by mini-ml;
# mini-office's PDF files read by poppler; a game for two over UDP. A
# step
# that fails does not stop the others: their failures are listed at the
# end, where test-all shows a suite's last FAIL lines.
test: test-lite
LONG = \
	'./tiny/tests/TinyDatabase_test.sh 20' \
	'./version_control/tests/query.py 10' \
	'./version_control/tests/session.py 10' \
	'./tiny/tests/TinyVCS_test.sh 10' \
	'./tiny/tests/TinyCPU_test.sh' \
	'mkdir -p $(TINY_W)/c && ./tiny/tests/TinyC_fuzz.py --32 $(TINY_W)/c 30 && RECORD=1 ./tiny/tests/TinyC_test.sh $(TINY_W)/c/*.c' \
	'mkdir -p $(TINY_W)/ml && ./tiny/tests/TinyML_fuzz.py --31 $(TINY_W)/ml 30 && RECORD=1 ./tiny/tests/TinyML_test.sh $(TINY_W)/ml/*.ml' \
	'$(MAKE) -C tiny/TinyKernel/steps clean all' \
	'$(MAKE) -C tiny/TinyKernel/steps/t6 check' \
	'$(MAKE) -C tiny/tests/TinyKernel_tests check' \
	'./machine/tests/decode_check.py --random 5000' \
	'./machine/tests/decode_check.py -64 --random 5000' \
	'./machine/tests/decode_check.py -64fp --random 5000' \
	'./machine/tests/decode_check.py machine/tests/words_arm_system.txt' \
	'./machine/tests/decode_check.py -64 machine/tests/words_arm64_system.txt' \
	'./machine/tests/random_blocks.py 3000 30' \
	'./machine/tests/random_blocks.py -64 3000 30' \
	'./machine/tests/random_blocks.py -vfp 1000 30' \
	'./machine/tests/random_blocks.py -64fp 1000 30' \
	'./kernels/9pi/buses/lib_usb/tests/hid.sh' \
	'./kernels/9pi/filesystems/lib_fat/tests/fat.sh' \
	'./kernels/9pi/filesystems/lib_xv6fs/tests/xv6fs.sh' \
	'$(IXPATH) ./machine/raspberry/tests/pwm.sh' \
	'./tiny/tests/TinyUtilities_test.sh' \
	'./lib_playground/ai/tests/mini_ml.sh' \
	'./office/tests/export.sh' \
	'./games/tests/network.sh' \
	'$(MAKE) -C micro test-long' \
	'$(MAKE) -C kernels/9pi check-card-tiny' \
	'$(MAKE) -C kernels/9pi check-card-tiny-window' \
	'$(MAKE) -C kernels/9pi GJOBS=2 check-quick' \
	'$(MAKE) -C kernels/9pi check-card-nested' \
	'$(MAKE) check'
test-long: host
	@f=$$(mktemp); for c in $(LONG); do echo "$$c"; \
	  sh -c "$$c" || echo "FAIL test-long: $$c" >> $$f; done; \
	cat $$f; n=$$(grep -c . $$f); rm -f $$f; echo "test-long: $$n failure(s)"; [ $$n = 0 ]

# make check runs ix's analyses over its code
# (analyzers/datalog/README.md): mini-analyze -caps, -dead, -bugs and
# -exn, each compared with its recording, the baseline. It prints the
# new reports whole, and the reports that are gone. make test runs
# tiny/'s four and m-ix's -caps; make check runs them all, with a
# longer budget. check-mix reads ix's build, _mk/7, as mini-ld linked
# it (its manifests), made or brought up to date first (make ix, and
# the kernels make ix does not build, mini-9pi's, oberon's, squeak's,
# Singularity's; squeak's after languages/smalltalk's objects, which it
# links and make ix builds for Plan 9 alone): a minute for each
# analysis, -exn two. mini-9pi's image is built with an empty boot
# directory (FS=/dev/null), not bootable: its link and manifest are the
# same as with ix's programs in it (make ix's, which mini-mk O=5
# OS=plan9 builds), the analyses' needs.
check: check-tix check-mix check-uix
# (a system's analyses side by side, as make test's jobs, each one's
# output printed whole, in order, once all are done: check-mix's four
# 135 s, its -exn's, against 250 s one after the other; 10.5 GB at
# most together, -exn's 6.3, GitHub's arm machine 16):
# $(call checks,system,flags)
checks = d=$$(mktemp -d); for f in $(2); do \
	  { ./analyzers/datalog/tests/check.sh $(1) $$f -check > $$d/$$f 2>&1 || \
	    touch $$d/$$f.failed; } & done; wait; \
	st=0; for f in $(2); do cat $$d/$$f; [ -e $$d/$$f.failed ] && st=1; done; \
	rm -rf $$d; exit $$st
# (tiny/'s -dead, -bugs and -exn are recorded on OCaml 5's build: on
# 4.14's, Parallel's spawn calls nothing; tests/lite.sh says more). It
# reads t-IX's build, tiny/'s make, as check-mix reads ix's.
check-tix:
	$(MAKE) -C tiny
	@case $$(ocamlc -version) in 5.*) fs="-caps -dead -bugs -exn -comments";; \
	  *) fs="-caps -comments"; \
	  echo "check-tix: -dead, -bugs, -exn skipped (OCaml 4)";; esac; \
	$(call checks,tiny,$$fs)
# u-IX's modules (check.sh's micro: no build to read, its files given;
# -caps is t-IX's and m-IX's capabilities, -bugs tests/analyze.sh's)
check-uix:
	dune build ./analyzers/Main.exe
	@$(call checks,micro,-dead -exn -comments)
check-mix: ix host
	@(cd kernels/9pi && $(IXPATH) mini-mk FS=/dev/null > /dev/null) || exit 1; \
	for d in kernels/oberon languages/smalltalk kernels/squeak \
	  kernels/singularity; do \
	  (cd $$d && $(IXPATH) mini-mk > /dev/null) || exit 1; done
	@$(call checks,ix,-caps -dead -bugs -exn -comments)

# The website's machine (docs/t-ix.html; plan_web.md). make website
# compiles tiny-machine with js_of_ocaml and puts it, with the kernels'
# images, in the assets' repository, which its own GitHub Pages serve
# (the playground's programs are there too). The page loads
# js/ix/TinyMachineWeb.bc.js and fetches ix/tiny-kernel/boot.img,
# disk.img (the system) and src.img (/src), and also
# ix/tiny-kernel/www/'s documents, which are the other end of the
# machine's wire; or it fetches ix/t6/'s kernel.img and fs.img.
# Then, by hand, change the number after ?v= in docs/t-ix.html
# (otherwise a browser keeps the program it has), and commit and push
# the assets first and the page after, so that no page points at a
# file that is not yet online.
ASSETS ?= $(HOME)/github/assets
website:
	set -e; d=$$(mktemp -d); trap "rm -rf $$d" EXIT; \
	for k in tiny-kernel t6; do ./tiny-machine -web $$d/$$k $$k; mkdir -p $(ASSETS)/ix/$$k; done; \
	mkdir -p $(ASSETS)/js/ix; \
	install -m 644 $$d/tiny-kernel/TinyMachineWeb.js $(ASSETS)/js/ix/TinyMachineWeb.bc.js; \
	install -m 644 $$d/tiny-kernel/boot.img $$d/tiny-kernel/disk.img $$d/tiny-kernel/src.img $(ASSETS)/ix/tiny-kernel/; \
	mkdir -p $(ASSETS)/ix/tiny-kernel/www; install -m 644 $$d/tiny-kernel/www/* $(ASSETS)/ix/tiny-kernel/www/; \
	install -m 644 $$d/t6/kernel.img $$d/t6/fs.img $(ASSETS)/ix/t6/
	$(MAKE) website-mini
	$(MAKE) website-micro
	@echo "website: $(ASSETS)/js/ix and $(ASSETS)/ix written (git -C $(ASSETS) status)"

# m-IX's page (docs/m-ix.html; plan_web.md, stage 1). make website-mini
# compiles mini-qemu's board to JavaScript (machine/raspberry/hosts/web, in release
# mode, where the whole program is compiled at once). It builds
# mini-9pi's kernel for a page (ix-web, which has mini-usbd in it; the
# emulator moves its bytes) and its SD card (card-web: the everyday
# card less what a page has no use for), and compresses both with
# gzip; the page uncompresses them. gzip's -n puts no date in them, so
# the same files give the same bytes, since every new card adds 34 MB
# to the assets' history. Then do the same by hand as after website:
# change ?v= in docs/m-ix.html.
# (website-mini-js makes the board's JavaScript alone, for when only
# the emulator changed; the card is not written again.)
website-mini-js:
	dune build --profile release ./machine/raspberry/hosts/web/MiniQemuWeb.bc.js 2> /dev/null
	mkdir -p $(ASSETS)/js/ix
	install -m 644 _build/default/machine/raspberry/hosts/web/MiniQemuWeb.bc.js $(ASSETS)/js/ix/
website-mini: website-mini-js
	$(MAKE) -C kernels/9pi BOARD=pi1 ix-web card-web > /dev/null
	mkdir -p $(ASSETS)/ix/mini-9pi
	gzip -9 -n -c kernels/9pi/kernel-pi1-web.img > $(ASSETS)/ix/mini-9pi/kernel.img.gz
	gzip -9 -n -c _make/9pi/card-web.img > $(ASSETS)/ix/mini-9pi/card.img.gz

# u-IX's page (docs/u-ix.html). make website-micro compiles
# micro-machine to JavaScript and boots u-IX on the host, saved once
# booted with its disk, both compressed (./micro-machine -web): the page
# resumes it, as the boot takes most of a minute in a browser. Then
# change ?v= in docs/u-ix.html, as after website.
website-micro:
	set -e; d=$$(mktemp -d); trap "rm -rf $$d" EXIT; \
	./micro-machine -web $$d u-ix; \
	mkdir -p $(ASSETS)/js/ix $(ASSETS)/ix/u-ix; \
	install -m 644 $$d/MicroMachineWeb.js $(ASSETS)/js/ix/MicroMachineWeb.bc.js; \
	install -m 644 $$d/state.gz $$d/disk.gz $(ASSETS)/ix/u-ix/; \
	mkdir -p $(ASSETS)/ix/u-ix/www; install -m 644 $$d/www/* $(ASSETS)/ix/u-ix/www/

###############################################################################
# Tests against the references
###############################################################################

# The test targets' names say their category. test-vs-xxx tests against
# another program, xxx, the reference, which make test does not need.
# test-ix-xxx tests ix built by ix (below). test, test-lite, test-long,
# test-all, test-tix and test-mix say how much is run.

# test-vs-mk runs the same corpus through plan9port's (9base) mk and
# xix's omk too, when they are installed; see
# builder/tests/differential.sh.
test-vs-mk: host
	./builder/tests/differential.sh live

# The toolchain against goken (~/goken, built, with its libcs). C
# programs are built with its libc, compared byte for byte, and run;
# see linker/tests/ (golden.sh record re-records the fixtures' bytes
# from goken). The compiler's listings are compared with 5c -O0's and
# 7c -O0's, on the corpus, on languages/c/tests/c/ and on random
# programs; see languages/c/tests/ (and MINICC=1 linker/tests/libc.sh
# for the executables that mini-cc and mini-ld make).
GOKEN_W = /tmp/ix-goken
test-vs-goken: host
	./linker/tests/libc.sh 5 $(GOKEN_W)/libc5 $(HOME)/goken/tests/c/hello_libc/*.c
	./linker/tests/libc.sh 7 $(GOKEN_W)/libc7 $(HOME)/goken/tests/c/hello_libc/*.c
	./languages/c/tests/listing.sh 5 $(GOKEN_W)/listing5 $(HOME)/goken/tests/c/hello_libc/*.c languages/c/tests/c/*.c
	./languages/c/tests/listing.sh 7 $(GOKEN_W)/listing7 $(HOME)/goken/tests/c/hello_libc/*.c languages/c/tests/c/*.c
	./languages/c/tests/acid.sh 5 $(GOKEN_W)/acid5
	./languages/c/tests/acid.sh 7 $(GOKEN_W)/acid7
	./languages/c/tests/fuzz.sh $(GOKEN_W)/fuzz 150
	./languages/c/dotnet/tests/run.sh -dune -fuzz 300
	P9DIFF=$(GOKEN_W)/p9diff ./version_control/tests/diff_fuzz.py 500
	./machine/tests/corpus.py 5 $(GOKEN_W)/libc5/*/*.exe
	./machine/tests/corpus.py 7 $(GOKEN_W)/libc7/*/*.exe
	GOOS=plan9 H=-H2 ./linker/tests/libc.sh 5 $(GOKEN_W)/plan9_5 $(HOME)/goken/tests/c/hello_libc/*.c
	./machine/tests/plan9.py $(GOKEN_W)/plan9_5 $(GOKEN_W)/libc5

# mini-ml against ocaml-light's ocamlopt for arm64 and arm
# (kernels/ocaml-light.sh arm64 and arm build them in
# _cross/ocaml-light-*). Its programs link goken's C library (in
# lib_core/libc), and their files go in GOKEN_W, the directory of
# test-vs-goken. Its front end and type checker run over the corpus
# (languages/ml/tests/). Its programs (tests/tiny/, ocaml-light's test/,
# and random ones from tiny/tests/TinyML_fuzz.py) are run on arm64 and,
# under qemu-arm, on arm, and compared with ocamlopt's.
# (Moretest/io.ml and patmatch.ml are left out, because there mini-ml
# follows OCaml 4.14 and no longer ocaml-light: an index out of bounds
# is an exception, and \b and \r are allowed in an escaped string;
# tests/modern/later_stdlib.ml checks those.)
# (its benchmarks from the copies, which every compiler reads:
# languages/ml/tests/bench/README.md)
OCAML_LIGHT_TESTS = $(addprefix languages/ml/tests/bench/ocaml-light/,fib.ml takc.ml taku.ml sieve.ml quicksort.ml soli.ml bdd.ml boyer.ml nucleic.ml KB) $(addprefix $(HOME)/ocaml-light/test/,Moretest/letstar.ml Moretest/bigints.ml Moretest/equality.ml Moretest/signals.ml Moretest/wc.ml Moretest/testrandom.ml)
test-vs-ocaml-light: host
	mkdir -p $(GOKEN_W)/tinyml && ./tiny/tests/TinyML_fuzz.py $(GOKEN_W)/tinyml 100
	./languages/ml/tests/corpus.sh
	./languages/ml/tests/types.sh
	./languages/ml/tests/run.sh 7 $(GOKEN_W)/ml7 languages/ml/tests/tiny/*.ml languages/ml/tests/runtime/*.ml
	LIVE=1 ./languages/ml/tests/run.sh 7 $(GOKEN_W)/ml7 $(OCAML_LIGHT_TESTS)
	LIVE=1 ./languages/ml/tests/run.sh 5 $(GOKEN_W)/ml5 $(addprefix languages/ml/tests/tiny/,arith.ml closures.ml compare.ml exceptions.ml gc.ml lists.ml loops.ml strings.ml variants.ml)
	LIVE=1 ./languages/ml/tests/run.sh 7 $(GOKEN_W)/ml7 $(GOKEN_W)/tinyml/*.ml

# The database against chidb (~/github/chidb, built). It runs the
# course's .dbmf cases (in make test too, when chidb's checkout is
# there), the SQL corpus (comparing stdout, stderr, the file, and SQLite
# reading it), the B-trees alone, and random sessions; see
# database/tests/.
test-vs-chidb: host
	./_build/default/database/tests/Test.exe
	./database/tests/differential.sh
	./database/tests/btree_differential.sh
	./database/tests/fuzz.py 1 40

# mini-ml on today's OCaml. Each program of tests/modern/ is run by
# OCaml and by mini-ml's executable (arm64), which must give the same
# output; every file of ix is compiled (compile_ix.sh); and the
# preprocessor is tested. (The true | is there because a test asks
# whether its input is a file.)
test-vs-ocaml: host
	true | ./languages/ml/tests/modern.sh
	./languages/ml/tests/compile_ix.sh
	./languages/ml/tests/pp.sh

# mini-qemu against QEMU (plan_pi.md). It runs 9pi's session, the Pi1
# xv6 ports' boots and graphics, the Pi4's boot and 16 of usertests'
# tests (on a copy of xv6 with 4MB of RAM, which is fast: xv6_pi4.py),
# and 3 of them on its four cores. It runs mini-xv6's steps too
# (kernels/test.sh: OCaml bare-metal on the Pi1, under mini-qemu and
# QEMU, with ocaml-light cross-built once). It needs ~/principia, ~/xv6
# and the QEMUs (see machine/raspberry/tests/). With XV6_USERTESTS=-u, it also
# runs the Pi1 ports' full usertests.
# (They run side by side in tests/pi.sh, which has the list.)
test-vs-qemu: host
	./tests/pi.sh $(XV6_USERTESTS)

# Speed regressions. test-speed times the build when nothing changed
# (mini-9pi's programs, the top mini-mk) and counts a game's frames a
# second on mini-9pi under QEMU. Each is compared with a limit taken
# from the author's machine, the only machine the limits are for, and
# each measure is added to tests/speed_history.txt.
test-speed:
	./tests/speed.sh

# mini-git over the Internet: mini-git clones ix from GitHub (https,
# through curl), and git fsck and walk check the clone.
test-vs-github: host
	rm -rf /tmp/ix-github && ./_build/default/version_control/Main.exe clone https://github.com/aryx/IX /tmp/ix-github
	git --git-dir=/tmp/ix-github/.git fsck --strict
	cd /tmp/ix-github && $(CURDIR)/_build/default/version_control/Main.exe walk -q

###############################################################################
# ix built by ix
###############################################################################

# ix built by ix (docs/plans/plan_mkfiles.md): mini-mk runs over the
# mkfiles, with the programs that dune built (./bin) the first time;
# make does it (all, above), and make ix, its old name.
# What is made goes under _mk/7 (arm64) and _mk/5 (arm). There is no
# OCaml from INRIA, no gcc and no GNU binutils in it, only mini-ml,
# mini-lex, mini-yacc, mini-cc, mini-asm, mini-ar and mini-ld.
IXPATH = PATH=$(CURDIR)/bin:$$PATH
ix: all
ix-arm: stage0
	$(IXPATH) mini-mk O=5
# the kernels built by ix's tools, for the Pi 4
# (docs/plans/done/plan_kernel_mini_ml.md; they take xv6's disk image,
# as its Makefile does, and mini-9pi ix's programs for Plan 9, as make
# ix in kernels/9pi)
kernels-ix: ix ix-arm host
	cd kernels/xv6 && $(IXPATH) mini-mk && $(IXPATH) mini-mk O=5
	$(IXPATH) mini-mk O=5 OS=plan9 > /dev/null
	cd kernels/9pi && $(IXPATH) mini-mk && $(IXPATH) mini-mk O=5

# What ix built by ix is checked by:
# - test-ix, which compares each program with dune's build of it (the
#   toolchain's output byte for byte, the differential tests for the
#   others), runs the tiny programs' tests and the kernels' steps, and
#   boots mini-xv6 under mini-qemu and QEMU (mkfiles/check.sh)
# - test-ix-fixpoint, which builds ix twice, first by dune's programs
#   and then by the first build's alone, and expects the same files
#   (mkfiles/fixpoint.sh)
# - test-ix-arm, which runs the arm programs under qemu-arm
#   (mkfiles/check_arm.sh); test-ix-fixpoint-arm builds ix for arm
#   again with them and expects the same files
# - test-ix-kernels, which runs mini-xv6's and mini-9pi's checks, on
#   the Pi 4
# - self, which builds ix by ix in its own system, t-ix in tiny-kernel
#   and m-ix in mini-9pi (the Pi 2 under QEMU), side by side, and
#   expects each file to be the host's (tiny/TinyKernel's make self,
#   kernels/9pi's). It takes hours. self-quick builds a part of each,
#   in a few minutes.
test-ix: all host
	true | ./mkfiles/check.sh
# stage 2 on the host
test-ix-fixpoint: host
	./mkfiles/fixpoint.sh
test-ix-arm: all ix-arm host
	true | ./mkfiles/check_arm.sh
test-ix-fixpoint-arm: host
	./mkfiles/fixpoint.sh 5
test-ix-kernels: host
	./tests/kernels_ix.sh

# stage 2
self self-quick:
	$(MAKE) --no-print-directory -j2 $@-tix $@-mix
self-tix self-quick-tix: host
	$(MAKE) -C tiny $(@:-tix=)
self-mix self-quick-mix: host
	$(MAKE) -C kernels/9pi $(@:-mix=)

# m-ix by hand: mini-9pi on the card that make self builds on (the Pi 2
# under QEMU; ix's sources in /src, its tools), rc at the console in
# the terminal (Ctrl-A x quits), or the screen in a window, for rio;
# the network reaches the Internet (curl http://example.com/).
# cd /src; mk self-quick is what make self-quick-mix runs. SMP=1 for
# the four cores. (t-ix's: make -C tiny run, run-window.)
# make run-nested and run-window-nested: the same, with t-ix and u-IX on
# the card too (t-IX's root disk with u-IX ready on it, built first: a
# few minutes more): t-ix at the card's rc, then u-ix at t-IX's
# prompt; in rio, t-ix -window, then u-ix -window
# (docs/notes/notes_nested_emulators.md).
run run-window run-nested run-window-nested: host
	$(MAKE) -C kernels/9pi $(patsubst run%,run-self%,$@)

###############################################################################
# All the tests
###############################################################################

# Everything: test-all runs every suite of this file, one after the
# other, each in its own log. It prints a line for each, and the list at
# the end. A suite whose references are not on this machine is skipped,
# and it says so. It takes half an hour.
# tests/all.sh -l lists them; tests/all.sh ix ix-arm runs those two.
test-all:
	./tests/all.sh

# test-lite takes under two minutes and runs before each commit, for a
# good confidence that nothing regressed (docs/plans/done/plan_tests.md).
# It runs every family of programs through its fastest checks that mean
# something, all at once on the machine's cores (about 120 jobs): unit
# and differential tests, the linker's recorded bytes, every file of ix
# compiled by mini-ml and programs run, and tiny-kernel booted. It also
# builds ix by ix from nothing (in the run's own directory, so that
# several sessions can run at once), then uses that build: its
# toolchain is compared with dune's, its programs' tests run, a
# kernel's step runs and mini-xv6 boots. tests/lite.sh prints each
# job's seconds, a line for each group, and the jobs that went past the
# budget.
# test-tix, test-mix and test-uix run one system's jobs alone, for a
# change in it
# (with the shared ones: OCaml 5's types, the sources as text, lib_core
# by mini-ml); t-ix takes about a minute.
#
# What it leaves out, on purpose (make test-all has them all):
# - what needs a reference outside the repository: goken's toolchain
#   (test-vs-goken), ocaml-light's ocamlopt (test-vs-ocaml-light), chidb
#   (test-vs-chidb), plan9port's mk (test-vs-mk), QEMU and the C
#   kernels (test-vs-qemu; mini-xv6 here is booted under mini-qemu only);
# - arm, where ix is built for arm and run under qemu-arm (test-ix-arm,
#   test-ix-fixpoint-arm);
# - the fixed point, where ix is built again by the build it just made
#   (test-ix-fixpoint); here the first build is made, and used;
# - mini-9pi built by ix, and mini-xv6's whole check (the session, the
#   screen, USB and usertests, in test-ix-kernels); here mini-xv6 only
#   boots to sh;
# - the long forms of what it has: the random tests' full counts, the
#   rest of tests/modern/, and each tiny program built by ix and run
#   through its tests (make test-long, test-ix).
test-lite:
	./tests/lite.sh
test-tix:
	./tests/lite.sh tix
test-mix:
	./tests/lite.sh mix
test-uix:
	./tests/lite.sh uix
# hooks installs git commit's guard (tests/guard.sh, a pre-commit hook),
# which reports the files left out of a commit in the directories it
# touches. Run it once per clone.
hooks:
	git config core.hooksPath tests/hooks

###############################################################################
# Docker
###############################################################################

# Build and test in a fresh Ubuntu, as GitHub Actions does
# (.github/workflows/docker.yml), with the short tests (make test-lite).
# build-docker-test-all runs the whole suite there (make test-all, half
# an hour); GitHub Actions runs it as its backup, on an arm64 machine.
build-docker:
	docker build -t "ix" .

build-docker-ocaml5:
	docker build -t "ix" --build-arg OCAML_VERSION=5.5.1 .

build-docker-test-all:
	docker build --progress=plain -t "ix-all" --build-arg TESTS=all .

###############################################################################
# Developer targets
###############################################################################

# Lines of OCaml, C and assembly, for each mini program and library
# (m-ix), tiny program (t-ix) and directory of micro/ (u-ix), with the
# three totals to keep under their budgets (scripts/stats/loc.py; -v shows each subdirectory, each
# tests/, ...). Its last lines show what is not counted, the
# alternatives and the optional parts (compat/, opti/, the kernel's
# steps and reference build, the systems of kernels/ other than
# mini-9pi and mini-xv6, mini-smalltalk), with their sum and each one's
# lines (-v gives a row for each, with the reason).
# docs/loc.md is the log of its last numbers; scripts/stats/loc.py -l
# prints today's line.
loc:
	scripts/stats/loc.py
loc-v:
	scripts/stats/loc.py -v
# The lines of each row of the tables in README.md and tiny/README.md.
loc-readme:
	scripts/stats/loc.py -r

# See https://github.com/aryx/codemap and https://github.com/aryx/fork-efuns
visual:
	codemap -screen_size 3 -filter semgrep -efuns_client efuns_client -emacs_client /dev/null .
visual-all:
	codemap -screen_size 3                 -efuns_client efuns_client -emacs_client /dev/null .

PHONY = all host stage0 tix mix host-install website website-mini website-mini-js website-micro test \
  check check-tix check-mix check-uix test-vs-mk test-vs-goken test-vs-ocaml-light \
  test-vs-chidb test-vs-qemu clean loc loc-v loc-readme build-docker \
  build-docker-ocaml5 build-docker-test-all test-vs-ocaml ix ix-arm \
  kernels-ix test-ix test-ix-fixpoint test-ix-arm test-ix-fixpoint-arm \
  test-ix-kernels self self-quick self-tix self-quick-tix self-mix \
  self-quick-mix test-all test-lite test-tix test-mix test-uix hooks test-long \
  test-speed test-vs-github visual visual-all run run-window run-nested run-window-nested
# Any other target given is the top mkfile's (make libs, make
# lib_core.dir, make install: all, above), a rule for each, not
# .DEFAULT, which a target named as a file, examples/, would not reach
MK_GOALS = $(filter-out $(PHONY),$(MAKECMDGOALS))
ifneq ($(MK_GOALS),)
$(MK_GOALS): stage0
	$(IXPATH) mini-mk $@
endif
.PHONY: $(PHONY) $(MK_GOALS)
