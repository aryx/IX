#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The test of tiny-as's parse and TinyLibMachine's print_line,
# their law: a file's lines, parsed then printed (tiny-as -S),
# assemble to the same object as the file, and printed again are the
# same text. (old: TinyMachineAsm_test.sh, by Law.ml, each line parsed,
# printed and parsed again the same line, when parse was
# TinyMachineAsm's, a library's; it is tiny-as's now, the one
# program that reads assembly.) On the assembly there is: the .s of
# the repository, written by hand (the kernel's, the runtimes', the
# tests'), and what the compilers write, tiny-cc's of TinyC_tests/ and
# tiny-ml's of TinyLibCore's first units.
# usage: TinyAssembler_test.sh

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TAS=${TAS:-$ROOT/_build/default/tiny/TinyAssembler.exe}
TC="${TC:-$ROOT/_build/default/tiny/TinyC/TinyC.exe} -O3"
# (-O3: optimized, as tiny/'s Buildfiles build the programs)
TML="${TML:-$ROOT/_build/default/tiny/TinyML/TinyML.exe} -O3"
W=${W:-$(mktemp -d)}
[ -n "${KEEP:-}" ] || trap 'rm -rf $W' EXIT

# what the compilers write
mkdir -p $W/c
for c in $ROOT/tiny/tests/TinyC_tests/*.c; do
  (cd $(dirname $c) && $TC -S -o $W/c/$(basename $c .c).s $(basename $c)) || { echo "FAIL tiny-cc $c"; exit 1; }
done
for m in Stdlib Char Seq List String; do
  $TML -c -L $W/c -S -o $W/c/$m.s $ROOT/tiny/TinyLibCore/$m.ml || { echo "FAIL tiny-ml $m"; exit 1; }
done

files=0 bad=0
for f in $(cd $ROOT && git ls-files 'tiny/*.s' | sed "s|^|$ROOT/|") $W/c/*.s; do
  files=$((files + 1))
  if $TAS -o $W/a.o $f && $TAS -S $f > $W/p.s && $TAS -o $W/b.o $W/p.s \
     && cmp -s $W/a.o $W/b.o && $TAS -S $W/p.s > $W/q.s && cmp -s $W/p.s $W/q.s
  then :
  else bad=$((bad + 1)); echo "not the same, printed and assembled again: $f"
  fi
done

if [ $bad = 0 ]
then echo "ok TinyAssembler: $files files, each printed (-S) the same object and text"
else echo "FAIL TinyAssembler: $bad of $files files"; exit 1
fi

# the numbers at their edges: their words as -S prints them, and what
# is refused (a number past 31 bits where an int is needed, a word that
# starts as a number and is none); _1 is a label
T=$ROOT/tiny/tests/TinyAssembler_tests
if $TAS -S $T/numbers.s | diff $T/numbers.expected -
then echo "ok TinyAssembler: numbers.s's words, -S as numbers.expected"
else echo "FAIL TinyAssembler: numbers.s"; exit 1
fi
refused() {
  printf '\t%s\n' "$1" > $W/r.s
  [ "$($TAS -S $W/r.s 2>&1 | sed 's|.*r.s:1: ||')" = "$2" ] \
    || { echo "FAIL TinyAssembler: $1, not '$2'"; exit 1; }
}
refused "addi r1, r1, 0x40000000" "number out of range"
refused "/* a comment */" "unexpected character: /"
refused "li r1, 1 /*s: x */" "unexpected character: /"
refused "addi r1, r1, -1073741825" "number out of range"
refused "li r1, 99999999999999999999" "not a number: 99999999999999999999"
refused "li r1, 12a" "not a number: 12a"
refused "li r1, 0x" "not a number: 0x"
refused ".byte foo" ".byte takes numbers"
refused ".space ten" "not a number: ten"
refused ".align x4" "not a number: x4"
[ "$(printf '\tli r1, _1\n' > $W/r.s; $TAS -S $W/r.s)" = "$(printf '\tla\tr1, _1')" ] \
  || { echo "FAIL TinyAssembler: _1 not a label"; exit 1; }
echo "ok TinyAssembler: numbers refused, each with its message; _1 a label"

# syncweb's marks (the literate book's) change nothing in the object
printf '/*s: f */\n\tli r1, 1\n  /*x: f */\n\tli r2, 2\n/*e: f */\n' > $W/m.s
printf '\tli r1, 1\n\tli r2, 2\n' > $W/n.s
if $TAS -o $W/m.o $W/m.s && $TAS -o $W/n.o $W/n.s && cmp $W/m.o $W/n.o
then echo "ok TinyAssembler: syncweb's marks are skipped"
else echo "FAIL TinyAssembler: syncweb's marks"; exit 1
fi
