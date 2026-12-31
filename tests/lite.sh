#!/usr/bin/env bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# make test-lite: two minutes for a good confidence that nothing
# regressed, where make test-all (tests/all.sh) takes half an hour. Every
# family of programs by its fastest checks that mean something, nothing
# that needs a reference outside the repository, and all of them at
# once: the machine's cores are what makes it short.
# - dune's build (first, alone), and ix's types by OCaml 5.5 when its
#   opam switch is there;
# - each program's unit tests and differential tests, the linker's
#   recorded bytes, the generators against ocamllex and ocamlyacc, the
#   tiny programs' tests, tiny-kernel booted, the machines' decoders;
# - mini-ml: every file of ix compiled (a directory a job), programs of
#   today's OCaml compiled, linked and run against OCaml (four jobs);
# - ix built by ix, from nothing, each time (in its own directory: mini-mk's
#   jobs in parallel, NPROC, and the programs side by side): then, with
#   what was just built, mini-rc's and mini-ed's tests, the tiny
#   programs', the games' frames, the toolchain's
#   own output on a few files against dune's, a kernel's step and
#   mini-xv6 booted under mini-qemu.
# The jobs in three groups (plan_tests.md): shared (what both systems
# stand on: OCaml 5's types, lib_core by mini-ml), t-ix (the tiny
# programs, tiny-kernel) and m-ix (the mini programs, ix built by ix,
# which builds and tests the tiny programs too); one group alone when
# the change is in one system. A line for each job as soon as it ends,
# its group first ([t-ix] ...: grep keeps one), its seconds, the
# failures' first lines; at the end the failures again, a line a group,
# and, when the whole is past its 2 minutes, the jobs past 1 (said, not
# a failure). The logs are kept when one fails. What this machine
# cannot do is said too, a "skip" line with its reason, and is not a
# failure: mini-xv6 without xv6's disk image (~/xv6), the arm64
# programs that mini-ml makes on a machine that does not run them
# (neither arm64 nor with qemu-aarch64 registered, binfmt_misc).
# usage: tests/lite.sh [mix] [tix] [uix]    (none: all; shared always)

# (in braces, read whole before it runs: bash reads a script as it goes,
# and a session editing this file would change a run under way)
{
# (the mkfiles' recipes are rc's: mkfiles/mkconfig)
export MINI=mini-
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd $ROOT
export PATH=$ROOT/bin:$PATH
# the games' frames and sounds against ~/playground's own: test-all's
# suite playground, not here (its TinyVirtuaRacing alone was 4 minutes)
export PLAYGROUND=/nonexistent
# the C locale and UTC, as in CI's docker build: a sort's order or a
# day's text recorded under the author's en_US and CET is caught here
# (caps_types.sh's expected.out, read differently by CI for days)
export LC_ALL=C TZ=UTC
# claude: a named directory, removed on any exit (an early one, ^C, a
# kill) except when the logs are kept for a failure at the end; and the
# logs kept by earlier runs, older than a day, removed here (they filled
# the disk: ~1500 directories in four days, up to 660M each)
T=${TMPDIR:-/tmp}; T=${T%/}
find "$T" -maxdepth 1 -name 'ix-lite.*' -type d -mtime +0 -exec rm -rf {} + 2> /dev/null
W=$(mktemp -d "$T/ix-lite.XXXXXX")
keep_logs=
trap '[ -n "$keep_logs" ] || rm -rf "$W"' EXIT
# milliseconds: GNU's date has %N, BSD's (macOS) prints it as is, so perl there
if [ "$(date +%3N)" = 3N ]; then now() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
else now() { date +%s%3N; }; fi
begun=$(now)
# (on a terminal, said while it runs: it waits for dune's lock when
# another build holds it, without a word)
[ -t 1 ] && printf 'dune build (waiting for its lock, if another dune runs)...'
dune build 2> $W/dune.log || { echo; echo "FAIL dune build"; head -20 $W/dune.log; exit 1; }
[ -t 1 ] && printf '\r\033[K'

# the groups (plan_tests.md): shared, what both systems stand on (OCaml
# 5, sources git can diff, lib_core compiled by mini-ml); t-ix,
# the tiny programs and tiny-kernel; m-ix, the mini programs, mini-ml,
# and ix built by ix. The arguments choose (mix, tix; shared always), none all.
want_groups=" "
for a in "$@"; do
  case $a in
    mix|m-ix) want_groups+="m-ix ";;
    tix|t-ix) want_groups+="t-ix ";;
    uix|u-ix) want_groups+="u-ix ";;
    *) echo "usage: tests/lite.sh [mix] [tix] [uix]"; exit 2;;
  esac
done
[ "$want_groups" = " " ] && want_groups=" m-ix t-ix u-ix "
G=shared
group() { G=$1; }
wanted() { [ $G = shared ] || [[ "$want_groups" == *" $G "* ]]; }
# a job: its name, then the command (its input an empty pipe: tests/all.sh says why)
names=()
groups=()
jobpids=()
# jobs at once by tokens (JOBS=n: another
# count), each taking a token of a pipe before it starts and giving it
# back after: a job has a core, here or on GitHub's four, and a
# timeout is its own time. Its clock starts with its token.
# (old: all of them at once, 135 on four cores: a program of 3.5 s
# alone over its 60, six jobs failing there only)
# The builds' processes (mini-mk's NPROC, exported: its jobs' builds,
# smoke.sh's, the kernels' tests'): NPROC=n another count. And the jobs
# at once: half the cores, all of them on 8 or fewer (GitHub's 4). The
# whole niced, so that the machine's own programs (a browser) get their
# share first. Measured on 64 cores (the author: "trade comfort for
# absolute speed"): 64 jobs and NPROC 32, 109 s, the load past 50; 64
# and 8, 109 s; 32 and 8, 111 s; 16 and 8, 119 s; 64 and 2, 129 s.
# old: the cores' count of jobs, 32 each build, not niced
export NPROC=${NPROC:-8}
renice -n 10 $$ > /dev/null 2>&1
cores=$(nproc)
mkfifo $W/slots; exec 3<> $W/slots
for i in $(seq ${JOBS:-$(( cores > 8 ? cores / 2 : cores ))}); do echo >&3; done
# -after-ix (-after-tix): a check of what ix built by ix (t-IX by its
# tools), its clock started once the build is done (its own job); a
# skip when the build failed. Its family:
# the last `family`'s, a line of the report with the others' (below; a
# job of none, a line of its own), and its kind, the color of its name:
# build (compiles), system (boots one, in an emulator), reference
# (against another program or a recorded output), check (ix's own code
# by its analyses: no new report), test (none: its own)
families=()
kinds=()
F=
KD=
family() { F=$1; KD=$2; }
job() {
  wanted || return 0
  local after=; case $1 in -after-ix|-after-tix) after=${1#-after-}; shift;; esac
  local name=$1; shift
  # its build not in this run (lite.sh uix has no t-IX build): a skip,
  # where it would wait for the build's .done forever
  if [ -n "$after" ] && [[ "$built" != *" $after "* ]]; then
    skip "$name" "$after's build is not in this run"; return 0; fi
  names+=("$name"); groups+=($G); families+=("$F"); kinds+=("$KD")
  local k=$W/job${#names[@]}
  ( if [ -n "$after" ]; then
      until [ -f $W/$after.done ]; do sleep 0.5; done
      [ "$(cat $W/$after.done)" = ok ] ||
        { echo "skip 0" > $k.st && mv $k.st $k.status; exit; }
    fi
    read -r -u 3
    # (its start, for the progress lines: the running ones)
    now > $k.run
    t0=$(now); if true | "$@" > $k.log 2>&1 3>&-; then s=ok; else s=FAIL; fi
    echo >&3
    # (renamed: the loop at the end never reads it half written)
    echo "$s $(( $(now) - t0 ))" > $k.st && mv $k.st $k.status ) &
  jobpids+=($!)
}
sh_() { bash -c "$1"; }
# what is left out here, and why
skips=()
# the builds in this run (tix, ix), that a -after- job waits for
built=" "
skip() { wanted && skips+=("$(printf '%-8s' "[$G]") skip           $1 ($2)"); }
# does this machine run arm64's programs?
runs7=1
[ "$(uname -m)" = aarch64 ] || [ -e /proc/sys/fs/binfmt_misc/qemu-aarch64 ] || runs7=
no7="arm64's programs do not run here"

# (each program's unit tests a job: the one that fails is named. Testo's
# directories first: each of the four makes them if they are not there,
# and two at once in a fresh checkout is "mkdir: EEXIST" for one)
mkdir -p tests/snapshots _build/testo/status

group shared
family "builds with OCaml 5 too" build
# ix by the other OCaml too, its types (@check, in _build5): CI builds
# with 4.14 and 5.5, a keyword of 5's (effect) once broke the second
# unseen (plan_tests.md); here when the switch is there and dune's
# build above was 4's
ocaml5=5.5.1
t5="ix by OCaml $ocaml5, its types"
has5() { command -v opam > /dev/null &&
  opam switch list -s 2> /dev/null | grep -qx $ocaml5; }
# Only that it builds: the rest of make test runs on 4.14's build. The
# tools built by OCaml 5 write other bytes: its Marshal sets the color
# bits of a block's header when it writes the header whole (a tag of 16
# or more, 8 fields or more), and tiny-as's objects have such blocks, so
# tiny-kernel's objects are not the host's (old: TinyLibCore compiled by
# both tiny-mls and compared, by a rule of tiny/TinyKernel/Makefile gone
# with 12b1da04).
by5() {
  opam exec --switch=$ocaml5 -- dune build @check ./tiny/TinyML/TinyML.exe --build-dir _build5
}
case $(ocamlfind ocamlopt -version) in
  5.*) skip "$t5" "dune's build is OCaml 5's already";;
  *) if has5; then job "$t5" by5
     else skip "$t5" "no opam switch $ocaml5"; fi;;
esac
family "git can diff every source"
job "no control byte in a source (git takes it for binary)" tests/text_files.sh

# [book system dir name]: the job of a system's literate book
# (syncweb is of another opam switch than dune's OCaml on the author's
# machine: any switch's will do)
syncweb=$(command -v syncweb || ls $HOME/.opam/*/bin/syncweb 2> /dev/null | head -1)
book() {
  local t="$1's book ($2/docs/literate/$3.nw): each source it has is the one of $2/, and no file with its marks is missing from it"
  if [ -n "$syncweb" ]; then job "$t" env SYNCWEB=$syncweb tests/literate.sh $2 $3
  else skip "$t" "no syncweb"; fi
}

group t-ix
family "each tiny program's tests"
job "tiny-shell: scripts against 9base's rc" tiny/tests/TinyShell_test.sh
job "tiny-editor: sam's commands against 9base's sam" tiny/tests/TinyEditorLine_test.sh
job "tiny-db: random sessions against SQLite" tiny/tests/TinyDatabase_test.sh 5
job "tiny-vcs: its laws on random work" tiny/tests/TinyVCS_test.sh 3
job "tiny-cpu, tiny-as: programs, random listings" tiny/tests/TinyCPU_test.sh 50
job "the assembly printed (tiny-as -S): the same object" tiny/tests/TinyAssembler_test.sh
job "tiny-machine: unit tests" tiny/tests/TinyMachine_test.sh
job "tiny-kernel: its graphics" tiny/tests/KGraphics_test.sh
job "TinyLibPlayground: unit tests" tiny/tests/TinyLibPlayground_test.sh
job "tiny-tetris: recorded frames" tiny/tests/TinyGameTetris_test.sh
job "tiny-orrery: its lines and screen" tiny/tests/TinyAppOrrery_test.sh
job "TinyLibGUI: unit tests" tiny/tests/TinyLibGUI_test.sh
job "TinyLibCore: unit tests" tiny/tests/TinyLibCore_test.sh
job "TinyLibRegex: grep's and ed's patterns, by hand and against Regex" tiny/tests/TinyLibRegex_test.sh
job "tiny-emacs: recorded screens" tiny/tests/TinyEditorScreen_test.sh
job "tiny-browser: pages" tiny/tests/TinyBrowser_test.sh
job "tiny-office: pages, by OCaml and on tiny-cpu" tiny/tests/TinyOffice_test.sh
job "tiny-troff: printed, by OCaml and on tiny-cpu" tiny/tests/TinyTroff_test.sh
job "tiny-profiler: profiles" tiny/tests/TinyProfiler_test.sh
job "tiny-cc -O3: programs against cc, its errors" tiny/tests/TinyC_test.sh
job "tiny-cc -O0, the simple compiler: programs against cc" env OPT=-O0 tiny/tests/TinyC_test.sh
job "tiny-ml -O3: programs against OCaml, units linked, its errors" tiny/tests/TinyML_test.sh
job "tiny-ml -O0, the simple compiler: programs against OCaml" env OPT=-O0 tiny/tests/TinyML_test.sh
job "tiny-arm64: programs translated, run as on tiny-cpu" tiny/tests/TinyMachineArm64_test.sh 30
job "tiny-build: its Buildfiles" tiny/tests/TinyBuildSystem_test.sh
job "tiny-play: unit tests" tiny/tests/TinyPlay_test.sh
book "t-IX" tiny tIX
family "tiny-kernel on tiny-machine" system
# t-IX built by its own tools once, its images (boot, disk, src) and
# programs used by the -after-tix jobs below, which copy a disk before
# writing it: in this run's directory, as ix's (tiny/_make is the
# sessions', rebuilt under a run). old: each job built its own,
# seven builds a run with check.sh tiny's
X=$W/tix
tix_build() {
  if make -s -C tiny O=$X $X/boot.img $X/disk.img $X/src.img
  then echo ok > $W/tix.done; else echo FAIL > $W/tix.done; return 1; fi
}
job "t-IX built by its own tools: its images" tix_build
wanted && built+="tix "
job -after-tix "tiny-kernel: its network" env IMAGE=$X/boot.img DISK=$X/disk.img tiny/tests/KNetwork_test.sh
job -after-tix "tiny-kernel: as fast as recorded, its instructions in three sessions" env IMAGE=$X/boot.img DISK=$X/disk.img tiny/tests/KernelSpeed_test.sh
job "tiny-kernel: its sound" tiny/tests/KAudio_test.sh
job "tiny-kernel: its file system" tiny/tests/KFS_test.sh
# tiny-kernel booted, its tests in ML and a shell's files and pipe; its
# whole check (81 s, 12 minutes of cores) is make test-long's
tiny_kernel() {
  local o=$W/tiny-kernel m="tiny-machine -date 820540800 -seed 1"
  mkdir -p $o
  cp $X/disk.img $o/run.img; truncate -s 64M $o/run.img
  echo mltests | timeout 60 $m -d $o/run.img $X/boot.img > $o/mltests.out
  grep -q 'mltests: ALL OK' $o/mltests.out ||
    { tail -5 $o/mltests.out; return 1; }
  printf 'echo hi | cat > f; cat f; wc < f; rm f; cat f\n' |
    timeout 60 $m -d $o/run.img $X/boot.img > $o/sh.out
  # (its lines, not its banner, which says the memory's size)
  local l
  for l in '$ hi' '      1       1       3' 'cat: f: cannot open'; do
    grep -qxF "$l" $o/sh.out ||
      { echo "tiny-kernel: no \"$l\" in:"; cat $o/sh.out; return 1; }
  done
}
job -after-tix "tiny-kernel: booted, mltests, a shell's files" tiny_kernel
family "t-ix builds part of itself" system
# t-ix building in itself, a small part (plan_tests.md; make self-quick
# 167 s, make self hours): in tiny-kernel, on a disk of its own, ping.c
# by cc, its object the host's (read from the disk by
# KFS_tests' Cat; compiled in /src, as the host's in tiny/, since the
# object records its -I); Stdlib.ml by ml -c, its interface the host's
# (its object is in /lib/ml/stdlib.a: make self-quick compares that); and
# a program without libc linked by lk and run. 22 s
tiny_self() {
  local o=$W/tiny-self m="tiny-machine -date 820540800 -seed 1"
  local cat=_build/default/tiny/tests/KFS_tests/Cat.exe
  mkdir -p $o
  cp $X/disk.img $o/self.img; truncate -s 64M $o/self.img
  cp $X/src.img $o/selfsrc.img; truncate -s 64M $o/selfsrc.img
  timeout 120 $m -d $o/self.img -d $o/selfsrc.img $X/boot.img > $o/self.out <<'END'
rc
mkdir q; cd /src
cc -O3 -I runtime/c -o /usr/glenda/q/ping.o user/ping.c
cd /usr/glenda/q
ml -c -O3 -o Stdlib.o /src/TinyLibCore/Stdlib.ml
cmp Stdlib.tmi /lib/ml/Stdlib.tmi && echo Stdlib.tmi: the host
echo 'int main(void) { return 6 * 7; }' > m.c
cc -o m.o m.c
as -o start.o /src/runtime/c/start.s
as -o udivmod.o /src/runtime/c/udivmod.s
as -o sys.o /src/runtime/c/sys.s
lk -o m start.o udivmod.o sys.o m.o
./m; echo m: status $status
exit
END
  grep -q 'Stdlib.tmi: the host' $o/self.out &&
    grep -q 'm: status 42' $o/self.out ||
    { echo "tiny-kernel: not the host's Stdlib, or m not run:"; cat $o/self.out; return 1; }
  # The objects are compared on OCaml 4 alone: OCaml 5's Marshal writes
  # a big block's header with GC bits (NOT_MARKABLE) that 4.14's, and
  # tiny's runtime, leave 0, so the host's ping.o differs in those bytes.
  case $(ocamlc -version) in 5.*) return 0;; esac
  $cat $o/self.img usr/glenda/q/ping.o | cmp - $X/src/user/ping.o ||
    { echo "tiny-kernel: ping.o not the host's"; return 1; }
}
job -after-tix "t-ix built in tiny-kernel: cc, as, ml, lk, a part" tiny_self

# u-IX (micro/): its corpus, its machine and its compiler
group u-ix
family "u-IX" test
job "u-IX's corpus: each program OCaml's, its output the recorded one" micro/tests/corpus.sh ocaml
job "u-IX's corpus and micro-ml in tiny-ml's language too (compiled)" micro/tests/corpus.sh tiny-ml
job "micro-machine: programs written by hand in its text (calls, tail calls, exceptions, blocks)" micro/tests/machine.sh
job "micro-ml: the corpus compiled to micro-machine, its outputs OCaml's, with the collector in 4 MiB; its library, kernel, compiler and loader type-checked by OCaml against it" sh_ "micro/tests/corpus.sh micro && micro/tests/ocaml_check.sh"
job "micro-ml compiles itself on u-IX, from the disk: the image the host's, byte for byte (the fixpoint)" micro/tests/self.sh
job "micro-ml refuses each program of micro/tests/errors/ with its message (types, signatures, u-ML's rules, another module's constructor)" micro/tests/errors.sh
job "u-IX's boot on micro-machine: an empty disk made, the library and 15 programs of the corpus written to it, compiled, linked and run from it twice, their outputs OCaml's, a file kept from one boot to the next; a module whose start raises named by the boot; snapshots committed on one boot, read and restored on the next" micro/tests/boot.sh
job "u-IX's screen, from keys and clicks of a file: a program drawn by the graphics pipeline, each shape of it, whole, clipped and inverted, one text shown by two views, and the panes with phrases clicked, run by the toplevel and logged, an OCaml file opened in its colours, every pane closed and the Launcher and the Log opened again by the background's menu, then a shell from it, commands typed there; an application whose click raises, its exception said in its box and the Launcher still answering; the console and the last screen the recorded ones (micro/tests/screen/*/screen.png)" micro/tests/screen.sh hello shapes views system raise
job "u-IX's network library (micro/net/): IP and TCP between two stacks over a wire that loses packets, run by OCaml and by micro-machine, the same lines and packets; tiny-ml compiles it; tcpdump reads its capture, every checksum correct" micro/tests/net.sh
job "u-IX's threads (micro/kernel/Thread.ml): turns, the collector with threads asleep (written over when their stacks are not scanned), each thread's exception its own handler's, slots used again, the limit; a device's wait, the others running meanwhile" micro/tests/threads.sh
job "u-IX's traps (micro/kernel/Trap.ml): an endless loop, a stack filled and a bad address each end their command by an exception, wherever the timer stops it, and what runs after is right" micro/tests/traps.sh
job "u-IX's shell on its console: commands typed, help, pipes, phrases, errors, the answers the recorded ones (micro/tests/shell/out)" micro/tests/shell.sh
job "u-IX's speed: the instructions of its boot and of a session (Help.md clicked, scrolled by the wheel and typed into, a phrase run, the calculator opened), within 2% of the recorded ones (micro/tests/speed/counts)" micro/tests/speed.sh
job "u-IX's applications and documents on its screen: the calculator and the snake clicked, typed and ticked; a page's styles set, stored as Markdown's marks, read back; a calculator put in the page and used, stored as its phrase, made again when the page is read and typed into; a snake put in the page, ticked and steered; a page of the help opened from Help.md, its phrase clicked; a web page fetched from micro-machine -net, rendered as a document, its link clicked; a clock stopped at 10:10:30, its hands and its date drawn; the console and the last screen the recorded ones" micro/tests/screen.sh apps doc web time
job "u-IX's paint, spreadsheet, music, slides and Word on their screens: strokes, lines and polygons drawn in colours, undone; a budget typed in a sheet's cells, a mistake taken back by Backspace, its formulas computed (a sum, a cycle, a division by zero, a text in a sum, a cell out of the sheet), the arrows moved, the sheet's file read back by a second pane; a chart of a sheet's cells as bars, drawn again when a value typed in the sheet changes its file; a tune's text played on the speaker, its notes lit as they play; a talk opened from the Office launcher, which the Launcher's Office.view opens, its slides turned by the middle button on its toolbar's Slides.next, the calculator on one of them computing 7 times 6; a letter written in Word, a word made bold, a line italic, a bold undone, lines made a list, its words counted, stored and read back as Markdown; the console, the last screen and the speaker's samples the recorded ones" micro/tests/screen.sh paint sheet chart music slides word
job "u-IX's editor and IDE on their screens: a new file typed, selected, cut, pasted, undone and saved by the right button's menu; an OCaml file in its colours, and the desktop's dark look; a module's names coloured by their roles, a name's type and its definition in another module by the right button; an unbound name typed, its line underlined and its error in the toolbar, gone once fixed; the lines that use a name, in the Log as places, one opened by the middle button; a word looked for by the right button, its next place in the text selected (Look) and its lines on the disk in the Log as places (Grep); commands typed in a toolbar, which grows a line and shrinks back, and run from there; the console and the last screen the recorded ones" micro/tests/screen.sh edit colors ide errors uses search toolbar dark
job "u-IX's debugger and notebook on their screens: a profile of the Mandelbrot demo, its hottest function named and coloured in its module; two gauges of phrases, one an int drawn as a curve; a function's calls traced, each with its arguments and result in the Log, by Trace.on and by the right button; a notebook's cells run, their answers under them, then checked again, the one changed found; the console and the last screen the recorded ones" micro/tests/screen.sh profile watch trace notebook
job "u-IX's Launcher after an endless loop and a bottomless recursion clicked in it: each ended by an exception said in the Log, the next phrase run; the loop with no limit, ended by ^C" micro/tests/screen.sh forever stop
job "u-IX's games on their screens: Breakout and the platformer opened by a click on the Launcher's second column, past its '|'; Breakout's ball launched, a brick hit, the paddle dragged under the falling ball, which it sends back; the platformer's runner taken through its whole world by the arrows, over pillars and pits, its coins gathered and two crawlers stomped, to the flag; both by arrows held and let go, the runner stopped, turned, the paddle gliding; Wolfenstein's maze walked by the arrows, a treasure taken, another seen half hidden by a wall, the map drawn, the walls with their pictures and without; the console, the last screen and the speaker's tones the recorded ones" micro/tests/screen.sh breakout platformer wolfenstein flat release
job "u-IX's Wolfenstein and its guards: two of them see the player come in, walk up and shoot until the game is over; r starts it again; one is shot dead by three bullets and the player takes those that it leaves; the console, the last screen and the tones of the shots the recorded ones" micro/tests/screen.sh guards
job "u-IX's text adventure, played to its good end by words typed (north, take lamp) and phrases clicked in the story, its map drawn in the text; Life's gun and its gliders and the Mandelbrot set, zoomed by a click, in two panes; the four examples, one typed into and one clicked; the console, the last screen and the tones the recorded ones" micro/tests/screen.sh cave demos examples
job "u-IX's Launcher and help pages (Help.md, micro/docs/pages/): every phrase of theirs runs on u-IX, every file they open is on run.sh's disk" micro/tests/pages.sh
job "u-IX's own rules by mini-analyze -bugs (micro/kernel/analyze.dl): the machine's memory, the devices and Cap.boot reached by the kernel alone, a capability at each way to a device, none taken but used; a module breaking each reported" micro/tests/analyze.sh
book "u-IX" micro uIX
# micro-machine and micro-ml built by t-IX's tools (micro/Buildfile)
# against this run's t-IX, in a build of their own (O, as t-IX's
# above: the sessions' builds are beside micro/'s sources), then u-IX's
# programs run on tiny-kernel (micro-ml run there, u-IX resumed and its
# window are make test-long's, micro/tests/tiny_long.sh)
micro_tix() {
  local o=$W/micro-tix
  make -s -C micro tix O=$o T=$X/src > $W/micro-tix.log 2>&1 ||
    { cat $W/micro-tix.log; return 1; }
  micro/tests/tiny.sh $o/micro-machine.texe $X
}
job -after-tix "micro-machine and micro-ml on t-IX: built by tiny-ml and tiny-lk, u-IX's programs run on tiny-kernel, their outputs the corpus's; pages got over u-IX's TCP, tiny-machine -net answering" micro_tix

group m-ix
family "each program's unit tests"
job "mini-mk: unit tests" _build/default/builder/tests/Test.exe
job "mini-rc: unit tests" _build/default/shell/tests/Test.exe
job "mini-ed: unit tests" _build/default/editors/ed/tests/Test.exe
job "mini-rio: what wctl's words say (new -at, -max, -label, -cd, -hold, exit)" _build/default/windows/rio/tests/Test.exe
job "the desktop's panel and start menu: buttons, what a press asks, apps.table against the card" _build/default/windows/desktop/tests/Test.exe
job "mini-stats: what it reads in the kernel's files, a rate's height on the strip" _build/default/profilers/misc/tests/Test.exe
job "mini-chidb: unit tests" _build/default/database/tests/Test.exe
job "mini-smalltalk: unit tests" _build/default/languages/smalltalk/tests/Test.exe
job "mini-scheme: unit tests" _build/default/languages/scheme/tests/Test.exe
job "mini-pascal: unit tests" _build/default/languages/pascal/tests/Test.exe
job "mini-netscape: a page that makes the engine fail is an error page in its tab, not the browser down" _build/default/browsers/netscape/tests/Test.exe
job "the JITs' arm instructions: the words mini-asm and mini-ld make of their text" _build/default/lib_code/jit/tests/Arm32_code_tests.exe
job "mini-prolog: unit tests" _build/default/languages/prolog/tests/Test.exe
job "mini-emacs: unit tests" _build/default/editors/emacs/tests/Test.exe
job "gui4: unit tests" _build/default/lib_gui/examples/gui4/tests/Test.exe
job "mini-office: unit tests" _build/default/office/tests/Test.exe
job "lib_mime, mini-open: a file's kind by its bytes, the program for it" sh_ '_build/default/lib_mime/tests/Test.exe && apps/files/tests/open.sh'
job "lib_graphics/videos, mini-play's window: Y4M, FLI, AVI, GIF, the sound's clock" sh_ '_build/default/lib_graphics/videos/tests/Test.exe && apps/media/tests/film.sh'
job "mini-files: the window's recorded frames, what it starts, its changes to a scratch tree" sh_ 'apps/files/tests/frames.sh && apps/files/tests/changes.sh'
job "mini-maps: the map's arithmetic, its window's frames against mini-httpd" sh_ '_build/default/apps/maps/tests/Test.exe && apps/maps/tests/frames.sh && apps/maps/tests/cache.sh && apps/maps/tests/weather.sh && apps/maps/tests/route.sh'
job "mini-pim: unit tests, a session with mini-maild (SMTP, IMAP, offline)" sh_ '_build/default/apps/pim/tests/Test.exe && apps/pim/tests/session.sh'
job "mini-pim: the window's recorded frames, against mini-maild" apps/pim/tests/frames.sh
job "lib_graphics/images, svg: unit tests" sh_ '_build/default/lib_graphics/images/tests/Test.exe && _build/default/lib_graphics/svg/tests/Test.exe'
job "lib_crypto: the standards' vectors" _build/default/lib_crypto/tests/Test.exe
job "lib_networking: unit tests" _build/default/lib_networking/tests/Test.exe
job "browsers/html: unit tests" _build/default/browsers/html/tests/Test.exe
job "browsers/javascript: unit tests, three ways" browsers/javascript/tests/modes.sh
job "browsers/webapi: unit tests" _build/default/browsers/webapi/tests/Test.exe
job "browsers/css: unit tests" _build/default/browsers/css/tests/Test.exe
job "browsers/engine: unit tests, a page's boxes" sh_ '_build/default/browsers/engine/tests/Test.exe && browsers/engine/tests/boxes.sh'
job "lib_graphics/pdf: unit tests" _build/default/lib_graphics/pdf/tests/Test.exe
family "same output as recorded" reference
job "mini-emacs: recorded screens, and in a terminal" sh_ 'editors/emacs/tests/keys.sh && editors/emacs/tests/terminal.py'
job "games: recorded frames" games/tests/frames.sh
job "games: recorded sounds" games/tests/audio.sh
job "mini-music: recorded frames and sounds" sh_ 'apps/music/tests/frames.sh && apps/music/tests/audio.sh'
job "mini-drscheme: recorded frames" editors/drscheme/tests/frames.sh
job "lib_gui's examples: recorded frames" lib_gui/examples/tests/frames.sh
job "mini-office: recorded frames" office/tests/frames.sh
job "mini-lynx: a recorded session" browsers/lynx/tests/session.sh
job "mini-netscape: recorded frames, the profile, the helpers" sh_ 'browsers/netscape/tests/frames.sh && browsers/netscape/tests/profile.sh && browsers/netscape/tests/helpers.sh'
job "mini-rc: recorded cases" shell/tests/differential.sh
job "mini-ed: recorded cases" editors/ed/tests/differential.sh
job "mini-mk: recorded cases" builder/tests/differential.sh
job "mini-hoc: recorded cases" utilities/calc/hoc/tests/differential.sh
job "mini-awk: recorded cases" utilities/text/awk/tests/differential.sh
job "mini-dc: recorded cases" utilities/calc/dc/tests/differential.sh
job "mini-bc: recorded cases" utilities/calc/bc/tests/differential.sh
job "mini-asm, mini-ld: recorded executables" linker/tests/golden.sh
job "mini-ld: Plan 9 symbol and line tables as 5l's" linker/tests/symtab.sh
job "mini-ld arm64: the literal pool never flushed inside a CASE's table (a match jumping into data)" linker/tests/pool_case.sh
job "mini-nm, mini-where: a program's names and lines read back" debuggers/tests/tables.sh
job "mini-5i: a fault's stack walked, its functions and lines" debuggers/tests/walk.sh
job "mini-5i's /proc: children stopped, read, written, killed; a breakpoint; a hang at exec" debuggers/tests/proc.sh
job "mini-5i's segments: code written in one attached, segflush, the new code run (a JIT's way)" machine/tests/seg.sh
job "mini-acid: its language, scripts printed as Plan 9's acid prints them" debuggers/tests/acid.sh
job "mini-acid with ix's acid library on a process under mini-5i: new, breakpoints, step, next, stk of C and mini-ml" debuggers/tests/acid_proc.sh
job "mini-acid on Linux by ptrace: a program of gcc's stopped at a breakpoint, its stack, its C values printed by their types" debuggers/tests/acid_linux.sh
job "mini-turbopascal: recorded screens" editors/turbopascal/tests/keys.sh
job "mini-page: recorded frames" apps/page/tests/frames.sh
job "mini-office: pictures" office/tests/image.sh
family "vs real tools (gcc, git...)" reference
job "libc: ix's fmt and vlrt against glibc and gcc" lib_core/libc/tests/check.sh 1000
job "libc: memmove, memset and arm's division, the machines' assembly" lib_core/libc/tests/mem_check.sh
job "mini-ml -pp" languages/ml/tests/pp.sh
job "mini-prolog: the language, by text" languages/prolog/tests/run.sh -dune
job "mini-forth: the words, by text" languages/forth/tests/run.sh -dune
job "mini-datalog: its programs, naive and semi-naive" languages/datalog/tests/run.sh -dune
job "pointer analyses (Andersen's, Doop's contexts): what each tells apart in a C and an ML program, each inside the coarser" analyzers/datalog/tests/run.sh
job "the analysis tutorial's toys (Steensgaard vs Andersen, SSA, liveness, path sensitivity, taint with summaries): notes_analysis.md's answers" analyzers/datalog/tests/tutorial/run.sh
job "capabilities as OCaml's types, in Datalog: the errors planted in a program OCaml refuses" analyzers/datalog/tests/caps_types.sh
job "analyzers/datalog/FACTS.md: each fact it shows is what the compilers say, each relation in it" analyzers/datalog/tests/facts_doc.sh
job "unused variables by Datalog rules: the same names as OCaml's warnings 26 and 27" analyzers/datalog/tests/unused_ocaml.sh
job "mini-dotnet: Microsoft's assemblies read, listed (-S), run: what Microsoft's runtime prints" languages/dotnet/tests/run.sh -dune
job "mini-tiger: fork-tiger's programs and Appel's 49, compiled to .NET, run by mini-dotnet" languages/tiger/tests/run.sh -dune
job "mini-csc: the survey's C# and its own, compiled to .NET, run by mini-dotnet: what Microsoft's printed" languages/dotnet/csc/tests/run.sh -dune
job "mini-ml -dotnet: ML compiled to .NET, verified and run by mini-dotnet: what OCaml prints" languages/ml/dotnet/tests/run.sh -dune
job "mini-cc -dotnet: C to .NET, run by mini-dotnet as the tests' .out; what it refuses" languages/c/dotnet/tests/run.sh -dune
job "mini-datalog -dotnet: rules compiled to .NET, run by mini-dotnet: the interpreter's answers" languages/datalog/dotnet/tests/run.sh
job "mini-analyze's two roads: native and .NET (one process, rules compiled), the same answers" analyzers/dotnet/tests/run.sh
job "mini-analyze -facts, -flow of C: a C file's facts, the pointer analysis and liveness on them" analyzers/c/tests/run.sh
job "mini-analyze -flow: ML's SSA as facts, liveness and dominators against the compiler's" analyzers/ml/tests/run.sh
job "mini-analyze: toy C and ML programs, each call through a pointer or a closure, its targets, the bugs and dead functions found" analyzers/tests/run.sh
job "mini-analyze: the man page's examples, run as it writes them, its reports" analyzers/examples/run.sh
job "mini-play: a file of each format, its samples" lib_audio/tests/play.sh
job "mini-curl, mini-httpd: a directory served, TLS with openssl's server" sh_ 'networking/tests/served.sh && networking/tests/tls.sh'
job "mini-troff, mini-man: a page of ix's own" typesetting/tests/sample.sh
job "docs/man: the files each page's EXAMPLES name are in ix" docs/man/tests/examples.sh
job "mini-node: its scripts" browsers/javascript/tests/scripts.sh
job "mini-lex: ocamllex's tokens" generators/tests/tokens.sh
job "mini-yacc: ocamlyacc's trees" generators/tests/trees.sh
job "mini-git: sessions, queries" sh_ 'version_control/tests/session.py 3 && version_control/tests/query.py 3'
job "lib_compression, lib_crypto: zlib, SHA-1 against Python's" lib_compression/tests/check.py 50
job "lib_crypto: the vectors, by OCaml" sh_ '_build/default/lib_crypto/tests/Vectors.exe | cmp - lib_crypto/tests/Vectors.expected'
job "mini-git: objects against git's" version_control/tests/objects.sh
job "mini-git: git9's tests" version_control/tests/git9_tests.sh
job "mini-git: clone, fetch, push against git's servers" version_control/tests/net.sh
job "mini-qemu's Pi 1: user mode may not write CP15 (turn the MMU off), only its barriers and thread register" _build/default/machine/raspberry/tests/User_cp15.exe
job "mini-5i: decoders, random blocks" sh_ 'machine/tests/decode_check.py && machine/tests/decode_check.py -64 && machine/tests/random_blocks.py 300 30 && machine/tests/random_blocks.py -64 300 30 && machine/tests/random_blocks.py -vfp 100 30'

family "mini-ml code runs as OCaml's" reference
# mini-ml, m-ix's compiler: programs of today's OCaml, in four jobs
# (each builds the stdlib first)
M=languages/ml/tests/modern
if [ -n "$runs7" ]; then
job "mini-ml: stdlib, formats, fields" languages/ml/tests/modern.sh $M/later_stdlib.ml $M/hashtables.ml $M/formats.ml $M/fields.ml $M/constructors.ml
job "mini-ml: floats, digests, marshal" languages/ml/tests/modern.sh $M/floats.ml $M/digests.ml $M/marshalled.ml $M/engines.ml
job "mini-ml: files, unix, signals" languages/ml/tests/modern.sh $M/files.ml $M/unix_calls.ml $M/unix_sockets.ml $M/signals.ml
job "mini-ml: the runtime from C" sh_ "languages/ml/tests/run.sh 7 $W/rt languages/ml/tests/runtime/*.ml languages/ml/tests/tiny/exceptions.ml languages/ml/tests/tiny/gc.ml"
job "mini-ml: the checked annotations, [@tailcall] to [@@unboxed_float]: a call not in tail position, an allocation, a function never inlined, a float boxed refused" languages/ml/tests/annotations.sh
job "mini-ml: a match that misses a case or has one never used, a variable never read, refused, as OCaml's warnings 8, 11, 26 and 27 do" languages/ml/tests/checks.sh
else skip "mini-ml: its programs run, against OCaml" "$no7"; fi
# the same on arm, under qemu-arm: arm's code otherwise ran only in
# test-all's ix-arm, where a shift by 0 encoded as one by 32 broke
# mini-chidb's records for days (docs/plans/bugs/ix.md, 2026-11-04)
if command -v qemu-arm > /dev/null; then
job "mini-ml on arm (qemu-arm): the runtime from C, shifts by 0" sh_ "languages/ml/tests/run.sh 5 $W/rt5 languages/ml/tests/runtime/*.ml languages/ml/tests/tiny/exceptions.ml languages/ml/tests/tiny/gc.ml"
else skip "mini-ml on arm: the runtime from C" "no qemu-arm"; fi
# every file of ix compiled by mini-ml: a directory a job, in the group
# of what it holds (lib_core both systems', tiny t-ix's), one family:
# a line a group, named by what it compiles (-v: a failing file's error
# in the log, the part's lines)
compiles() { languages/ml/tests/compile_ix.sh -v "$@" | tee /dev/stderr | tail -1 | grep -q '^\([1-9][0-9]*\) of \1 compile'; }
for d in lib_core assembler linker languages/c languages/ml languages/scheme languages/prolog languages/datalog languages/forth languages/dotnet languages/tiger "languages/pascal lib_terminal" generators database builder shell editors machine version_control kernels; do
  case $d in
    lib_core) group shared; family "mini-ml compiles lib_core" build;;
    *) group m-ix; family "mini-ml compiles m-ix" build;;
  esac
  job "mini-ml compiles ${d%% *}" compiles $d
done
# the longer ones, a job each of their parts (each 15-30 s here) and
# one of the rest of the directories, whatever it holds: a folder added
# later is compiled too. old: a job each, 66, 78 and 85 s, past the 60
# (mini-ml compiles a file after the other)
compiles_parts() {
  local dirs=$1 p n rest; shift
  # (a part of several directories named by its first: a line in 80)
  for p in "$@"; do
    n=${p%% *}; [ "$n" = "$p" ] || n="$n..."
    job "mini-ml compiles $n" compiles $p
  done
  rest=$(tests/ix_files.sh $dirs | grep '\.ml$' |
    grep -vE "^($(echo $* | tr ' ' '|'))/")
  job "mini-ml compiles ${dirs%% *}..., the rest" compiles $rest
}
group t-ix
family "mini-ml compiles tiny/" build
compiles_parts tiny tiny/TinyKernel \
  "tiny/TinyML tiny/TinyOffice tiny/TinyBrowser tiny/TinyMachine tiny/TinyC"
# tiny/ and micro/ copied alone, nothing else of ix but the ties
# tests/standalone.sh names: they could be a repository of their own
family "t-IX and u-IX alone" build
job "tiny/ and micro/ build without m-IX's libraries (a repository of their own)" \
  tests/standalone.sh $W/alone
group m-ix
family "mini-ml compiles m-ix" build
compiles_parts "lib_compression lib_crypto lib_networking networking browsers" \
  browsers/javascript "browsers/engine browsers/webapi" \
  "browsers/netscape browsers/css browsers/html"
compiles_parts \
  "games lib_playground lib_graphics lib_gui apps office" \
  games/fps "games/racing apps" "lib_graphics lib_playground"
family "m-ix builds part of itself" system

# ix built by ix, from nothing: the libraries, the assembler (the others
# read its interfaces' objects), then the programs side by side
# (in this run's directory, not a shared _mk/lite: two runs at once,
# other sessions', do not build over each other, and none waits)
B=$W/mk/7
K=$B
mk() { (cd $1 && mini-mk B=$B) > "$W/mk.$(echo $1 | tr / _).log" 2>&1 || { echo "mini-mk failed in $1:"; tail -3 "$W/mk.$(echo $1 | tr / _).log" | cut -c1-200; return 1; }; }
# a kernel's image booted until its line is said, 30 seconds at most
# (5 times its boot alone, mini-xv6's 5.3 s, the step's 6.2; old: 15,
# over on GitHub's four cores)
boot() {
  local out=$W/boot.$RANDOM$RANDOM.txt n=0 pid
  mini-qemu -cpu cortex-a72 -M raspi4b -m 2G -kernel $1 -nographic < /dev/null > $out 2> /dev/null &
  pid=$!
  until grep -aq "$2" $out || [ $n -ge 300 ]; do sleep 0.1; n=$((n + 1)); done
  kill $pid 2> /dev/null; wait $pid 2> /dev/null
  grep -aq "$2" $out || { echo "$1: no \"$2\" in:"; head -5 $out; return 1; }
}
same() {   # the toolchain just built against dune's, on a few files: the same bytes
  # (an object is marshalled, and OCaml 5.5's Marshal writes a block's header
  # with its color, where 4.14's and mini-ml's write none: dune's by 4.14 only)
  case $(ocamlfind ocamlopt -version) in 4.*) ;; *) echo "the toolchain built by ix: not compared with dune's (OCaml $(ocamlfind ocamlopt -version))"; return 0;; esac
  $K/assembler/mini-asm -m 7 -o $W/a.7 kernels/lib_machine/pi4/l.s && bin/mini-asm -m 7 -o $W/b.7 kernels/lib_machine/pi4/l.s && cmp $W/a.7 $W/b.7 || return 1
  L=lib_core/libc; C="-I$L/include -I$L/include/utf -I$L -I$L/include/arch/arm64 -Darm64 -Dlinux"
  $K/languages/c/mini-cc -m 7 $C -o $W/a.o languages/ml/runtime/runtime.c && bin/mini-cc -m 7 $C -o $W/b.o languages/ml/runtime/runtime.c && cmp $W/a.o $W/b.o || return 1
  # (and by ssa/, as lib_core's mkfile builds it)
  $K/languages/c/mini-cc -m 7 -O3 $C -o $W/a.o languages/ml/runtime/runtime.c && bin/mini-cc -m 7 -O3 $C -o $W/b.o languages/ml/runtime/runtime.c && cmp $W/a.o $W/b.o || return 1
  I=$(for d in core base collections printing parsing system commons; do echo -n "-I lib_core/$d "; done)
  $K/languages/ml/mini-ml -m 7 -I linker -I assembler $I -o $W/a.m linker/Arm64.ml && bin/mini-ml -m 7 -I linker -I assembler $I -o $W/b.m linker/Arm64.ml && cmp $W/a.m $W/b.m
}
# the tiny programs, on lib_core as m-ix's: `mk tiny` builds them, and
# their tests run on those
# (old: on t-ix's own copy of lib_core, tiny/TinyLibHost/, and built
# again on lib_core, not tested: plan_tiny_self_hosting.md's step 2)
tiny_tests() {
  local t=$K/tiny
  TS=$t/tiny-shell tiny/tests/TinyShell_test.sh && TE=$t/tiny-editor tiny/tests/TinyEditorLine_test.sh &&
  TD=$t/tiny-db tiny/tests/TinyDatabase_test.sh 5 && V=$t/tiny-vcs tiny/tests/TinyVCS_test.sh 3 &&
  TB=$t/tiny-build tiny/tests/TinyBuildSystem_test.sh && TA=$t/tiny-as TL=$t/tiny-lk T=$t/tiny-cpu tiny/tests/TinyCPU_test.sh 50
}
ix() {
  rm -rf $B
  # the libraries first, one after the other in their order (the top
  # mkfile's libs: a program's mkfile takes their archives as they are)
  (mini-mk B=$B libs) > "$W/mk.libs.log" 2>&1 || { echo "mini-mk failed in libs:"; tail -3 "$W/mk.libs.log" | cut -c1-200; return 1; }
  # (the assembler's and the linker's with them, each with its program;
  # old: mk assembler after them, mini-ar after mk linker)
  # side by side; the ones that take another's objects after it (tiny-vcs
  # mini-git's SHA-1 and zlib, and below mini-emacs mini-ml's parser)
  local pids=() d bad=0
  for d in languages/c languages/prolog languages/datalog languages/forth generators/lex generators/yacc database builder shell editors/ed machine kernels/steps/step3 $xv6; do mk $d & pids+=($!); done
  (mk games && mk editors/drscheme && mk lib_gui/examples && mk office && mk apps/music/rebirth) & pids+=($!)
  mk linker/tools & pids+=($!)
  (mk version_control && mk tiny) & pids+=($!)
  mk lib_crypto/tests & pids+=($!)
  # (by the top mkfile: the libraries installed, then examples/ on them)
  (mini-mk B=$B examples > "$W/mk.examples.log" 2>&1 || { echo "mini-mk failed in examples:"; tail -3 "$W/mk.examples.log" | cut -c1-200; exit 1; }) & pids+=($!)
  mk apps/media/play & pids+=($!)
  (mk networking && mk browsers/lynx) & pids+=($!)
  mk typesetting/man & pids+=($!)
  # (browsers/javascript is a library, made by libs with its mini-node:
  # built again here, beside browsers/netscape which reads its lib.a, it
  # removed and made the archive again when a time was a tie, on macOS,
  # where OCaml's stat has whole seconds, and netscape's link found none)
  mk browsers/engine/tests & pids+=($!)
  mk browsers/netscape & pids+=($!)
  mk apps/files & pids+=($!)
  mk apps/maps & pids+=($!)
  mk apps/pim & pids+=($!)
  # (mini-emacs: it links mini-ml's objects of its parser, listed by its
  # mkfiles, which dune's build does not read: Annotations missing from
  # them broke the link unseen, ad93e2ae; so after languages/ml, its two
  # side by side)
  (mk languages/ml || exit 1; mk editors/emacs/hosts/tty & e=$!
   mk editors/emacs/hosts/draw || exit 1; wait $e) & pids+=($!)
  for p in "${pids[@]}"; do wait $p || bad=1; done
  [ $bad = 0 ] || return 1
  echo "$(find $B -type f | wc -l) files, $(ls $B/*/mini-* $B/*/*/mini-* $B/tiny/tiny-* | wc -l) programs"
}
# the build, then its checks' signal
ix_build() { if ix; then echo ok > $W/ix.done; else echo FAIL > $W/ix.done; return 1; fi; }
# what was built, used: each check a job of its own (no "FAIL" line, nor
# "skipped" for the languages', whose reference is the program itself)
nofail() { ! "$@" | grep '^FAIL'; }
noskip() { ! "$@" | grep '^FAIL\|^skipped'; }
by_ix_rc() { nofail env MINIRC=$K/shell/mini-rc RC=$ROOT/bin/mini-rc ORC= shell/tests/differential.sh; }
by_ix_ed() { nofail env MINIED=$K/editors/ed/mini-ed ED=$ROOT/bin/mini-ed editors/ed/tests/differential.sh; }
# (the facts by dune's mini-analyze: it is not built by ix)
by_ix_facts() {
  nofail env DATALOG=$K/languages/datalog/mini-datalog analyzers/c/tests/run.sh
}
by_ix_net() {
  nofail networking/tests/served.sh $K/networking && nofail networking/tests/tls.sh $K/networking &&
  nofail browsers/lynx/tests/session.sh $K
}
by_ix_files() { nofail apps/files/tests/frames.sh $K/apps && nofail apps/files/tests/changes.sh $K/apps; }
by_ix_pim() { HTTPD=$K/networking/mini-httpd nofail apps/pim/tests/session.sh $K/apps/pim; }
by_ix_maps() { nofail apps/maps/tests/frames.sh $K/apps/maps && nofail apps/maps/tests/cache.sh $K/apps/maps && nofail apps/maps/tests/weather.sh $K/apps/maps && nofail apps/maps/tests/route.sh $K/apps/maps; }
by_ix_browsers() {
  nofail browsers/javascript/tests/scripts.sh $K/browsers/javascript &&
  nofail browsers/engine/tests/boxes.sh $K/browsers/engine/tests &&
  nofail browsers/netscape/tests/frames.sh $K/browsers
}
by_ix_vectors() { $K/lib_crypto/tests/vectors | cmp - lib_crypto/tests/Vectors.expected; }
by_ix_play() { ! lib_audio/tests/play.sh $K/apps/media/play/mini-play | grep -v "^play.sh:"; }
# m-ix building in itself, a part (kernels/9pi/tests/smoke.sh: ix for
# arm and Plan 9, a mini-9pi, a small card; on it under QEMU, a unit and
# a C file compiled, two programs linked and run, the host's bytes;
# about 75 s, beside "ix built by ix"); the kernel by ix's tools too.
# old: by ocaml-light for arm and gcc for arm, skipped without them
t9="m-ix built in mini-9pi: ml, cc, ld, a part"
if ! command -v qemu-system-arm > /dev/null; then skip "$t9" "no qemu-system-arm"
else job "$t9" kernels/9pi/tests/smoke.sh $W/9pi-smoke; fi
# make self-mix's make ix in a fresh tree: each directory after those
# whose objects it takes (here _mk/5-plan9 hides a wrong order)
job "the top mkfile's order: each directory after those whose objects it takes" kernels/9pi/tests/ixdirs.sh
# mini-9pi for the Pi 1 built by ix (mini-ml's OCaml, mini-cc -O3's C),
# from nothing in this run's own directory, booted under mini-qemu to
# rc's prompt on principia's card (about 75 s): the other jobs' kernels
# are ocaml-light's or arm64's, and a change of the compilers' contract
# on arm breaks this one first (2026-10-29: R10, docs/plans/bugs/ix.md)
P=$HOME/principia
pi1_by_ix() {
  local b=$W/mk/5 out=$W/pi1.txt n=0 pid
  (mini-mk O=5 B=$b libs) > $W/mk5.libs.log 2>&1 ||
    { echo "mini-mk O=5 failed in libs:"; tail -3 $W/mk5.libs.log | cut -c1-200; return 1; }
  (cd kernels/9pi && mini-mk O=5 B=$b PRINCIPIA=$P) > $W/mk5.9pi.log 2>&1 ||
    { echo "mini-mk O=5 failed in kernels/9pi:"; tail -3 $W/mk5.9pi.log | cut -c1-200; return 1; }
  # (timeout: an interrupted run leaves no emulator spinning; one did, 1 h 47)
  timeout 120 mini-qemu -M raspi1ap -device loader,file=$b/kernels/9pi/kernel.img,addr=0x8000,cpu-num=0,force-raw=on -nographic \
    -drive file=$P/qemu-sd.img,if=sd,format=raw,snapshot=on < /dev/null > $out 2>&1 &
  pid=$!
  # (the emulator reads the image at its start: once the kernel says a
  # word, it is relinked for the two boots below while this one goes on.
  # old: one after the other, 124 s, past make test's 120)
  until [ -s $out ] || [ $n -ge 300 ]; do sleep 0.1; n=$((n + 1)); done
  local r=0 spid ppid
  # relinked with a boot that runs machine/tests/plan9/seg.c (code
  # written in a segment, segflush, run) and text.c (a store into the
  # text a trap; 17 s), a copy of it with
  # mini-acid debugging a program in it (stage 7's #p: a breakpoint,
  # stk, step; 21 s), and one that panics (plan_debugger.md's stage 6:
  # its trace named by mini-where; 13 s), the four boots side by side
  rm -rf $b/kernels/9pi-acid; cp -a $b/kernels/9pi $b/kernels/9pi-acid
  rm -rf $b/kernels/9pi-panic; cp -a $b/kernels/9pi $b/kernels/9pi-panic
  kernels/9pi/tests/seg.sh $b > $W/seg.txt 2>&1 & spid=$!
  kernels/9pi/tests/panic.sh $b kernels/9pi-panic > $W/panic.txt 2>&1 & ppid=$!
  kernels/9pi/tests/acid.sh $b check kernels/9pi-acid || r=1
  wait $spid || r=1
  wait $ppid || r=1
  cat $W/seg.txt $W/panic.txt
  n=0
  until grep -aq '^%' $out || [ $n -ge 600 ]; do sleep 0.1; n=$((n + 1)); done
  kill $pid 2> /dev/null; wait $pid 2> /dev/null
  grep -aq '^%' $out || { echo "no rc prompt in:"; head -5 $out | cut -c1-200; return 1; }
  return $r
}
tp="mini-9pi for the Pi 1 built by ix, booted to rc; its segments run a JIT's code, its text read only; mini-acid debugs in it; its panic's trace named"
if [ -f $P/qemu-sd.img ] && [ -x $P/ROOT/arch/arm/bin/rc ]; then job "$tp" pi1_by_ix
else skip "$tp" "no principia's card in $P"; fi
xv6=
if [ -f $HOME/xv6/forks/arm64-pi4/fs.img ]; then xv6=kernels/xv6
else skip "mini-xv6 built by ix and booted" "no xv6 disk image: ~/xv6/forks/arm64-pi4/fs.img"; fi
family "ix built by its own tools" build
job "ix built by ix" ix_build
wanted && built+="ix "
if [ -n "$runs7" ]; then
  a=-after-ix
  job $a "the toolchain built by ix: dune's bytes" same
  job $a "mini-rc built by ix: recorded cases" by_ix_rc
  job $a "mini-ed built by ix: recorded cases" by_ix_ed
  job $a "mini-prolog built by ix" noskip env MINIPROLOG=$K/languages/prolog/mini-prolog languages/prolog/tests/run.sh -mini
  job $a "mini-forth built by ix" noskip env MINIFORTH=$K/languages/forth/mini-forth languages/forth/tests/run.sh -mini
  job $a "mini-datalog built by ix" noskip env MINIDATALOG=$K/languages/datalog/mini-datalog languages/datalog/tests/run.sh -mini
  job $a "mini-ml -dotnet built by ix, its assemblies run by dune's mini-dotnet" noskip env MK=$K MINIML=$K/languages/ml/mini-ml MINIDOTNET=_build/default/languages/dotnet/Main.exe languages/ml/dotnet/tests/run.sh -mini
  job $a "mini-cc -dotnet built by ix, its assemblies run by dune's mini-dotnet" noskip env MINICC=$K/languages/c/mini-cc MINIDOTNET=_build/default/languages/dotnet/Main.exe languages/c/dotnet/tests/run.sh -mini
  job $a "mini-datalog built by ix: the pointer analysis and liveness on C's facts" by_ix_facts
  job $a "games built by ix: recorded frames" nofail games/tests/frames.sh $K/games
  job $a "games built by ix: recorded sounds" nofail games/tests/audio.sh $K/games
  job $a "mini-music built by ix: frames, sounds" sh_ "! { apps/music/tests/frames.sh $K/apps; apps/music/tests/audio.sh $K/apps; } | grep '^FAIL'"
  job $a "mini-drscheme built by ix: recorded frames" nofail editors/drscheme/tests/frames.sh $K/editors
  job $a "lib_gui's examples built by ix: recorded frames" nofail lib_gui/examples/tests/frames.sh $K/lib_gui/examples
  job $a "mini-office built by ix: recorded frames" nofail office/tests/frames.sh $K
  job $a "examples built by ix: what they print, two frames" nofail examples/tests/run.sh $K/examples
  job $a "mini-play built by ix" by_ix_play
  job $a "lib_crypto built by ix: the vectors" by_ix_vectors
  job $a "mini-curl, mini-httpd, mini-lynx built by ix" by_ix_net
  job $a "mini-play's window built by ix: its frames, the sound's clock" nofail apps/media/tests/film.sh $K/apps
  job $a "mini-files built by ix: its window's frames, its changes to a scratch tree" by_ix_files
  job $a "mini-maps built by ix: its window's frames, its cache" by_ix_maps
  job $a "mini-pim built by ix: mail sent by SMTP, read by IMAP, archived, offline (mini-maild's)" by_ix_pim
  job $a "mini-node, browsers/engine, mini-netscape built by ix" by_ix_browsers
  job $a "mini-troff built by ix: a page" nofail typesetting/tests/sample.sh $K
  job $a "tiny programs built by ix: their tests" tiny_tests
else skip "ix built by ix: its programs used" "$no7"; fi
job -after-ix "a kernel's step built by ix, booted" boot $K/kernels/steps/step3/kernel8.img 'no process left to run'
# (mk's graph read, the build's own B: tests/depend_edges.sh says why)
job -after-ix "each unit compiled after those it inlines (else builds differ)" env B=$B tests/depend_edges.sh
[ -n "$xv6" ] && job -after-ix "mini-xv6 built by ix, booted" boot $K/kernels/xv6/kernel8.img 'init: starting sh'

# ix's own code read by mini-analyze: its reports the recorded ones, read
# and known; a new one fails (new code around a capability, dead, a bug
# the rules know). m-ix's -dead and -bugs: make check's (a minute each
# here, two under make test's load); not -exn: mini-ml's alone a minute, 6 GB
group t-ix
family "ix's code by its analyses: no new report" check
job -after-tix "mini-analyze -caps on tiny/'s programs dune links: no report but the recorded ones (tiny/tests/checks/caps.txt)" env TIX=$X/src analyzers/datalog/tests/check.sh tiny -caps -check
# (-comments: a name a comment gives that the code no longer has, M.f(),
# M.t#, See X.mli, a .mli's header; a second, any OCaml)
job -after-tix "mini-analyze -comments on tiny/'s programs: no stale comment but the recorded (tiny/tests/checks/comments.txt)" env TIX=$X/src analyzers/datalog/tests/check.sh tiny -comments -check
# -dead, -bugs and -exn are recorded on OCaml 5's build: on 4.14's, dune
# links Parallel's single.ml.in, whose spawn calls nothing, and
# mini-analyze, reading it, finds tiny-machine's cores' loop dead (on
# OCaml 5 Parallel is read by its interface alone: mini-ml has no Domain)
t_dead="mini-analyze -dead on tiny/'s programs as t-IX and dune link them: no dead code but the recorded (tiny/tests/checks/dead.txt)"
t_bugs="mini-analyze -bugs on tiny/'s programs as t-IX and dune link them: no bug report but the recorded (tiny/tests/checks/bugs.txt)"
t_exn="mini-analyze -exn on tiny/'s programs as t-IX and dune link them: no exception escaping a toplevel but the recorded (tiny/tests/checks/exn.txt)"
case $(ocamlc -version) in
  5.*) job -after-tix "$t_dead" env TIX=$X/src analyzers/datalog/tests/check.sh tiny -dead -check
       job -after-tix "$t_bugs" env TIX=$X/src analyzers/datalog/tests/check.sh tiny -bugs -check
       job -after-tix "$t_exn" env TIX=$X/src analyzers/datalog/tests/check.sh tiny -exn -check;;
  *) for t in "$t_dead" "$t_bugs" "$t_exn"; do
       skip "$t" "recorded on OCaml 5's build"; done;;
esac
group m-ix
# (check.sh ix reads ix's build as mini-ld linked it, its manifests: the
# one above, the programs it has; make check's, all of _mk/7. old: the
# 44 programs read from their mkfiles)
job -after-ix "mini-analyze -caps on m-ix's programs as ix links them: no report but the recorded ones (tests/checks/caps.txt)" env MK=$K analyzers/datalog/tests/check.sh ix -caps -check
job -after-ix "mini-analyze -comments on m-ix's programs as ix links them: no stale comment but the recorded (tests/checks/comments.txt)" env MK=$K analyzers/datalog/tests/check.sh ix -comments -check

# The report, a tree: a line a group (shared, u-ix, t-ix, m-ix: by size), and under it
# a line a family, each with its bar, its jobs ended and its failures,
# then its time when done, or its longest running job. On a terminal it
# is drawn again as jobs end, a failure said above it at once (its job,
# its errors), colors (not with NO_COLOR); elsewhere (GitHub, a pipe)
# each job's line as it ends, the tree at the end. Then the skips, the
# failures again, the jobs past the budget when the whole is
# (plan_tests.md: the whole 180 s, a job 90 s; said, not a failure;
# old: 120 and 60, before u-ix and the tests since).
budget_whole=180000; budget_job=90000
# old: only each job's line, 143 of them, and a line a group
tag() { printf '%-8s' "[$1]"; }
pad='                       '
tty=; [ -t 1 ] && tty=1
color=; [ -n "$tty" ] && [ -z "${NO_COLOR:-}" ] && color=1
paint() { if [ -n "$color" ]; then printf '\033[%sm%s\033[0m' $1 "$2"; else echo -n "$2"; fi; }
word() {
  local w; w=$(printf '%-4s' $1)
  case $1 in ok) paint 32 "$w";; FAIL) paint '1;31' "$w";; *) paint 33 "$w";; esac
}
gtag() { case $1 in shared) paint 90 "$(tag $1)";; t-ix) paint '1;36' "$(tag $1)";; u-ix) paint '1;33' "$(tag $1)";; *) paint '1;35' "$(tag $1)";; esac; }
# a family's name in its kind's color; a time in its budget's (green
# within half, yellow within, red past: $2, a job's budget or the whole's)
kpaint() {
  case $1 in build) paint '38;5;69' "$2";; system) paint '38;5;208' "$2";;
    reference) paint '38;5;139' "$2";; check) paint '38;5;37' "$2";;
    *) echo -n "$2";; esac
}
tpaint() {
  local c=32; [ $(( $1 * 2 )) -ge $2 ] && c=33; [ $1 -gt $2 ] && c=31
  paint $c "$3"
}
secs() { echo "$1 / 1000" | bc -l; }
line() {
  printf "%s %s %s  %s\n" "$(gtag $1)" "$(word $2)" "$(tpaint $3 $budget_job "$(printf '%5.1f s' $(secs $3))")" "$4"
}
# a bar of width $1, $2 of $3, red with a failure ($4)
bar() {
  local i f=$(( $2 * $1 / $3 )) c=32; [ -n "$4" ] && c=31
  paint $c "$(for i in $(seq 1 $f); do echo -n '#'; done)"
  paint 90 "$(for i in $(seq $((f + 1)) $1); do echo -n '.'; done)"
}
failures=0
failed=()
slow=()
# a job's family: its group's, or itself alone; their order, the jobs'
declare -A g_ok g_fail g_end g_jobs g_done f_parts f_done f_fail f_end f_start f_kind f_max
fkeys=()
fkey=()
for n in $(seq 1 ${#names[@]}); do
  g=${groups[n-1]}; g_jobs[$g]=$(( ${g_jobs[$g]:-0} + 1 ))
  k="$g/${families[n-1]:-${names[n-1]}}"; fkey[n]=$k
  [ -z "${f_parts[$k]}" ] && { fkeys+=("$k"); f_kind[$k]=${kinds[n-1]}; }
  f_parts[$k]=$(( ${f_parts[$k]:-0} + 1 ))
done
report() {
  local n=$1 k=$W/job$1 s ms g=${groups[$1-1]} name=${names[$1-1]} key=${fkey[$1]}
  # no status: the job's shell itself died, a failure too
  read -r s ms < $k.status 2> /dev/null || { s=FAIL; ms=0; echo "(no status: the job's shell died)" >> $k.log; }
  # (a terminal: a job's line only when it fails, above the tree, which
  # is taken out first; the tree says the others)
  [ -n "$tty" ] && [ $s = FAIL ] && erase
  [ -z "$tty" ] || [ $s = FAIL ] && line $g $s $ms "$name"
  g_end[$g]=$(( $(now) - begun )); g_done[$g]=$(( ${g_done[$g]:-0} + 1 ))
  # (a family's time: its first job's start to its last's end)
  local st=; read -r st < $k.run 2> /dev/null
  [ -n "$st" ] && { [ -z "${f_start[$key]}" ] || [ $st -lt ${f_start[$key]} ]; } && f_start[$key]=$st
  f_done[$key]=$(( ${f_done[$key]:-0} + 1 )); f_end[$key]=$(now)
  [ $ms -gt ${f_max[$key]:-0} ] && f_max[$key]=$ms
  [ $ms -gt $budget_job ] &&
    slow+=("$(tag $g) $(printf '%5.1f' $(secs $ms)) s  $name")
  if [ $s = ok ]; then g_ok[$g]=$(( ${g_ok[$g]:-0} + 1 ))
  elif [ $s = skip ]; then
    skips+=("$(tag $g) skip           $name (ix's build failed)")
  else
    failures=$((failures + 1)); failed+=("$(tag $g) FAIL           $name")
    g_fail[$g]=$(( ${g_fail[$g]:-0} + 1 )); f_fail[$key]=$(( ${f_fail[$key]:-0} + 1 ))
    # its lines that say a failure (Testo's are "[FAIL]", in colors: taken out;
    # not its legend, nor a test's name with "error" in it; compile_ix -v's
    # "file.ml: line: error"), then the log's end: in Docker the log itself
    # is gone with the build
    sed 's/\x1b\[[0-9;]*m//g' $k.log > $k.txt
    grep -a '^FAIL\|^\[FAIL\]\|[Ee]rror:\| differ\|!=\|[1-9][0-9]* failure\|failed\|fail$\|\.ml: [0-9][0-9]*: ' $k.txt | grep -v ' 0 fail\|^\[RUN\]\|^\[PASS\]' | head -8 | cut -c1-160 | sed "s/^/$pad/"
    echo "$pad... the log's end:"
    grep -av '^\[RUN\]\|^\[PASS\]\|^$\|Path to captured log' $k.txt | tail -20 | cut -c1-160 | sed "s/^/$pad| /"
  fi
}
# the tree, each line within the terminal's columns, 80 elsewhere (a
# longer one wrapped would make more lines than drawn counts): past 80, a
# family's name whole, then the running job's longer (read at each
# drawing: the terminal may change)
maxname=30
for k in "${fkeys[@]}"; do x=${k#*/}; [ ${#x} -gt $maxname ] && maxname=${#x}; done
tree() {
  local g k n t st el run long longn nskip x c=80 nw lw
  [ -n "$tty" ] && read -r x c < <(stty size < /dev/tty 2> /dev/null)
  [ "${c:-0}" -gt 80 ] 2> /dev/null || c=80
  nw=$(( 30 + c - 80 )); [ $nw -gt $maxname ] && nw=$maxname
  lw=$(( 14 + c - 80 - (nw - 30) ))
  t=$(now)
  for g in shared u-ix t-ix m-ix; do
    nskip=0
    for x in "${skips[@]}"; do [[ "$x" == "[$g]"* ]] && nskip=$((nskip + 1)); done
    [ -n "${g_jobs[$g]}" ] || [ $nskip != 0 ] || continue
    printf "%s %s %3d/%-3d" "$(gtag $g)" "$(bar 20 ${g_done[$g]:-0} ${g_jobs[$g]:-1} "${g_fail[$g]}")" ${g_done[$g]:-0} ${g_jobs[$g]:-0}
    [ -n "${g_fail[$g]}" ] && printf "  %s %d" "$(word FAIL)" ${g_fail[$g]}
    [ $nskip != 0 ] && printf "  %d skipped" $nskip
    [ "${g_done[$g]:-0}" = "${g_jobs[$g]:-0}" ] &&
      printf "  %s" "$(tpaint ${g_end[$g]:-0} $budget_whole "$(printf '%5.1f s' $(secs ${g_end[$g]:-0}))")"
    echo
    for k in "${fkeys[@]}"; do
      [[ $k == $g/* ]] || continue
      printf "   %s %3d/%-3d %s " "$(bar 10 ${f_done[$k]:-0} ${f_parts[$k]} "${f_fail[$k]}")" ${f_done[$k]:-0} ${f_parts[$k]} "$(kpaint "${f_kind[$k]}" "$(printf '%-*.*s' $nw $nw "${k#*/}")")"
      if [ "${f_done[$k]:-0}" = ${f_parts[$k]} ]; then
        if [ -n "${f_fail[$k]}" ]; then word FAIL; else word ok; fi
        # (its time, colored by its longest job's: the budget is a job's)
        printf " %s" "$(tpaint ${f_max[$k]:-0} $budget_job "$(printf '%5.1f s' $(secs $(( ${f_end[$k]} - ${f_start[$k]:-${f_end[$k]}} ))))")"
      else
        # its longest running job, how long so far
        long=-1; longn=; run=0
        for n in $(seq 1 ${#names[@]}); do
          [ "${fkey[n]}" = "$k" ] && [ -z "${done_[n]}" ] && [ -f $W/job$n.run ] || continue
          run=$((run + 1)); read -r st < $W/job$n.run; el=$((t - st))
          [ $el -gt $long ] && { long=$el; longn=${names[n-1]}; }
        done
        # (a family of one: its time alone)
        [ ${f_parts[$k]} = 1 ] && longn=
        [ $run -gt 0 ] && printf "%s %.*s" "$(tpaint $long $budget_job "$(printf '%3d s' $((long / 1000)))")" $lw "$longn"
      fi
      echo
    done
  done
  # (the colors' legend)
  [ -n "$color" ] && printf "%s: %s %s %s %s test;  %s: %s, %s, %s\n" kinds \
    "$(kpaint build compile)" "$(kpaint system boot)" "$(kpaint reference compare)" \
    "$(kpaint check check)" \
    "time" "$(tpaint 0 1 'under half the budget')" "$(tpaint 1 1 under)" "$(tpaint 2 1 over)"
}
# a terminal's: the tree made first, then written over the one drawn
# before in one go, each line's end cleared, then what is below: nothing
# taken out between (old: erased, then drawn line by line, its commands
# slow enough to see it come and go). erase: before a line said above it
drawn=0
draw() {
  local out nl
  out=$(tree)
  nl=${out//[^$'\n']/}
  [ $drawn -gt 0 ] && printf '\033[%dA' $drawn
  printf '%s\033[K\n\033[J' "${out//$'\n'/$'\033[K\n'}"
  drawn=$(( ${#nl} + 1 ))
}
erase() { [ $drawn -gt 0 ] && printf '\033[%dA\033[J' $drawn; drawn=0; }
left=${#names[@]}
done_=()
changed=1; last=0
while [ $left -gt 0 ]; do
  for n in $(seq 1 ${#names[@]}); do
    [ -n "${done_[n]}" ] && continue
    # ended: its status written, or its shell gone (then its status looked at again)
    [ -f $W/job$n.status ] || ! kill -0 ${jobpids[n-1]} 2> /dev/null || continue
    report $n; done_[n]=1; left=$((left - 1)); changed=1
  done
  # (drawn again when a job ended, else each second: the running times)
  if [ -n "$tty" ] && { [ -n "$changed" ] || [ $(( $(now) - last )) -ge 1000 ]; }; then
    draw; changed=; last=$(now)
  fi
  [ $left -gt 0 ] && sleep 0.2
done
wait
total=$(( $(now) - begun ))
[ -n "$tty" ] && erase
tree
for k in "${skips[@]}"; do echo "$k"; done
for k in "${failed[@]}"; do echo "$k"; done
# (the jobs past their budget said only when the whole is past its: under the
# run's load, 64 jobs at once, a job takes 3 times its time alone, and
# the long one matters when it makes the whole long. old: said whenever
# a job was, a list each run with the whole in its budget)
if [ $total -gt $budget_whole ]; then
  echo "past the budget (plan_tests.md: the whole $((total / 1000)) s for $((budget_whole / 1000)); the jobs over $((budget_job / 1000)) s, the first to make faster):"
  for k in "${slow[@]}"; do echo "  $k"; done
fi
printf "test-lite: %d jobs, %d failure(s), %d skipped, %.0f s\n" ${#names[@]} $failures ${#skips[@]} $(echo "$total / 1000" | bc -l)
# the tree's changes to what ix builds itself with in its own system
# (the toolchain, the kernel, the machine): this runs them on the host
# only, make self-quick (6 min) in the system, where make self's first
# night found two bugs (bugs/ix.md). Said, not run
changed=$(git diff --name-only HEAD 2> /dev/null)
self=
grep -qE '^(languages/(ml|c)|assembler|linker|builder|shell|lib_core|kernels/(9pi|lib_machine|tools))/' <<< "$changed" &&
  self="$self mix"
grep -qE '^tiny/(TinyML|TinyC|TinyAssembler|TinyLinker|TinyMachine|TinyKernel|TinyBuildSystem)(\.|/|Runtime)' <<< "$changed" &&
  self="$self tix"
case $self in
  " mix tix") echo "test-lite: the toolchain or a kernel changed: run make self-quick (6 min)";;
  " "*) echo "test-lite: the toolchain or a kernel changed: run make self-quick-${self# } (6 min)";;
esac
if [ $failures != 0 ]; then keep_logs=1; echo "the logs: $W"; fi
[ $failures = 0 ]
exit
}
