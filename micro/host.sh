# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# What the host gives u-IX's boot (kernel/image/Boot.ml), and what the
# scripts that run it share: run.sh, the scripts of tests/ and
# ../micro-machine. Each sources this file by its path, which sets
# ROOT, the repository's top, and goes there; the paths below are from
# it. ML and MM are the host's micro-ml and micro-machine, dune's
# unless given.
#   work            W, a directory of the script's own, removed when it
#                   exits
#   boot_image img  the boot image, by the host's micro-ml: micro-ml
#                   (COMPILER), the loader, the toplevel, and Boot as
#                   its main
#   ordered dir     dir's modules in the order of its file order, a
#                   path a line (dir/Mem.ml)
#   program x       x's modules: x.ml, or those of the directory x, by
#                   its order (the corpus's programs, errors/')
#   kernel          the kernel's modules, the boot image's Heap left
#                   out: its collector is the one
#   base            the library, the drivers, the network and the
#                   graphics: what a program on the screen stands on
#   system last     the system's modules, init's (run.sh): base, then
#                   the interface, the browser, the applications, the
#                   office, the games, the demos and the examples, with last
#                   (system/'s Desktop or Console) last
#   SYSTEM_FILES    the other files the system's disk has: the font, the
#                   Launcher, the help and its pages, the Launcher's hello.ml
#                   and its tune
#   LAUNCHER        the file whose lines are the disk's Launcher.txt: the
#                   system's own, unless a script gives another. The
#                   tests that click in the Launcher at fixed places
#                   take tests/screen/Launcher.txt, which stays as it is
#                   when the system's changes
#   files f...      the console's input that writes the files f to the
#                   disk: each one as its name, its number of lines and
#                   its lines (Sources)
#   list name f...  the same for one file of the disk, name, that lists
#                   the files f, one a line: the boot's init
#   boot_input "init" f...  the console's input of a boot: the modules
#                   of init and the files f written, then init listing
#                   the modules
#   system_input last  the same for the whole system: system last, and
#                   SYSTEM_FILES
#   count err img option...  the instructions micro-machine runs for
#                   img with the options (-count), the console's input
#                   read from the standard input; what the machine wrote
#                   to its standard error kept in err (after the count,
#                   the opcodes run most)
#   tix_root dir x texe  for micro-machine on t-IX (tests/tiny.sh,
#                   tiny_long.sh): t-IX's system in dir, from the build
#                   x (tiny/Makefile's images, x/system), texe as its
#                   /bin/micro-machine, and an empty /micro
#   tix_disk dir img  a disk of t-IX's file system holding dir's files,
#                   by tiny-mkfs, grown to 64 MB as tiny/Makefile's run
#                   grows its own
# The console's input ends with an empty line.

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ML=${ML:-$ROOT/_build/default/micro/compiler/hosts/unix/MicroMLUnix.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/hosts/unix/MicroMachineUnix.exe}
cd $ROOT

work() {
  W=$(mktemp -d)
  trap 'rm -rf $W' EXIT
}

COMPILER="micro/machine/Opcode.ml micro/compiler/Tree.ml
  micro/compiler/Lexer.ml micro/compiler/Parser.ml micro/compiler/Types.ml
  micro/compiler/Emit.ml micro/compiler/Prims.ml micro/compiler/Expr.ml
  micro/compiler/Compile.ml micro/compiler/Sources.ml"

boot_image() {
  $ML -L micro/lib -L micro/kernel -o $1 $COMPILER micro/kernel/image/Load.ml \
    micro/kernel/image/Toplevel.ml micro/kernel/image/Boot.ml
}

ordered() {
  for m in $(cat $1/order); do echo $1/$m.ml; done
}

program() {
  if [ -d $1 ]; then ordered $1; else echo $1.ml; fi
}

kernel() {
  ordered micro/kernel | grep -v /image/Heap.ml
}

base() {
  ordered micro/lib
  kernel
  ordered micro/kernel/net
  ordered micro/graphics
}

system() {
  base
  ordered micro/ui
  ordered micro/debugger
  ordered micro/editor
  ordered micro/browser
  ordered micro/apps
  ordered micro/tools
  ordered micro/office
  ordered micro/games
  ordered micro/demos
  ordered micro/examples
  echo micro/system/$1.ml
}

SYSTEM_FILES="micro/fonts/plan9.hex micro/system/Launcher.txt
  micro/system/Help.md micro/system/tune.score micro/system/budget.sheet
  $(ls micro/docs/pages/*.md) micro/tests/corpus/hello.ml"

LAUNCHER=micro/system/Launcher.txt

files() {
  local f from
  for f in "$@"; do
    from=$f
    if [ $f = micro/system/Launcher.txt ]; then from=$LAUNCHER; fi
    echo $f; echo $(wc -l < $from); cat $from
  done
}

list() {
  echo $1; shift
  echo $#
  for f in "$@"; do echo $f; done
}

boot_input() {
  local init=$1; shift
  files $init "$@"
  list init $init
  echo
}

system_input() {
  boot_input "$(system $1)" $SYSTEM_FILES
}

count() {
  local err=$1 img=$2; shift 2
  timeout 300 $MM "$@" -count $img 2> $err > /dev/null
  sed -n 's/^micro-machine: \([0-9]*\) instructions$/\1/p' $err
}

tix_root() {
  mkdir -p $1/micro
  cp -R $2/system/. $1/
  cp $3 $1/bin/micro-machine
}

tix_disk() {
  (cd $1 && $ROOT/bin/tiny-mkfs -m 32 $2 \
     $(find . -type f | sed 's|^\./||' | LC_ALL=C sort | sed 's|.*|&=&|')) &&
    truncate -s 64M $2
}
