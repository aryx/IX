# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# What the host gives u-IX's boot (kernel/Boot.ml), for the scripts
# that run it: run.sh, tests/boot.sh, tests/screen.sh, tests/self.sh.
# They source this file from the repository's top, with ML set to the
# host's micro-ml:
#   boot_image img  the boot image, by the host's micro-ml: micro-ml
#                   (COMPILER), the loader, the toplevel, and Boot as
#                   its main
#   ordered dir     dir's modules in the order of its file order, a
#                   path a line (dir/Mem.ml)
#   files f...      the console's input that writes the files f to the
#                   disk: each one, and its .mli when it has one, as its
#                   name, its number of lines and its lines (Sources)
#   list name f...  the same for one file of the disk, name, that lists
#                   the files f, one a line: the boot's init
#   system last     the system's modules, init's (run.sh), with last
#                   (System or Console) last
#   SYSTEM_FILES    the other files the system's disk has: the font, the
#                   Tool, the help and its pages, the Tool's hello.ml
# The console's input ends with an empty line.

COMPILER="micro/machine/Opcode.ml micro/compiler/Lexer.ml
  micro/compiler/Tree.ml micro/compiler/Parser.ml micro/compiler/Types.ml
  micro/compiler/Compile.ml micro/compiler/Sources.ml"

boot_image() {
  $ML -L micro/lib -L micro/kernel -o $1 $COMPILER micro/kernel/Load.ml \
    micro/kernel/Toplevel.ml micro/kernel/Boot.ml
}

ordered() {
  for m in $(cat $1/order); do echo $1/$m.ml; done
}

files() {
  for f in "$@"; do
    for g in $f ${f}i; do
      if [ -f $g ]; then echo $g; echo $(wc -l < $g); cat $g; fi
    done
  done
}

system() {
  ordered micro/lib
  for m in Mem Cap Disk Files Screen Input Command; do
    echo micro/kernel/$m.ml
  done
  ordered micro/graphics
  ordered micro/ui | grep -v -e System -e Console
  ordered micro/apps
  echo micro/ui/$1.ml
}

SYSTEM_FILES="micro/fonts/plan9.hex micro/ui/Tool.txt micro/ui/Help.md
  $(ls micro/docs/pages/*.md) micro/tests/corpus/hello.ml"

list() {
  echo $1; shift
  echo $#
  for f in "$@"; do echo $f; done
}
