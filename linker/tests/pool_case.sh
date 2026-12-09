#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# arm64's literal pool is never flushed inside a CASE's table. The pool
# reaches 1 MB; a program loads a literal, then skips about 1 MB of
# words, so that the reach runs out in the middle of a 64-entry table
# (7l, and mini-ld before the fix, flushed there: the entries after the
# pool's B were its words, and a match jumped into data). Checked in
# the bytes: the 64 words after the table's BR are offsets, not a B;
# on an arm64 Linux host the program also runs, to exit with the
# literal's low byte (0x9a, 154). Not a golden test: 7l has the bug.
# Linked -nofollow, as mini-ml links: otherwise the words, never
# reached, are dropped.

DIR=$(cd $(dirname $0) && pwd)
IX=${IX:-$(cd $DIR/../.. && pwd)/_build/default}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT

# the first table entry past the reach: the 32nd (see Arm64's check)
N=64 F=262100
{
  printf 'TEXT _start(SB), $0\n\tMOV\t$0x123456789a, R2\n\tMOV\t$%d, R16\n\tB\tswitch\n' $((N - 1))
  yes "$(printf '\tWORD\t$0')" | head -$F
  printf 'switch:\n\tCASE\tR16, R1\n'
  yes "$(printf '\tBCASE\tbad')" | head -$((N - 1))
  printf '\tBCASE\tgood\n'
  printf 'bad:\n\tMOV\t$1, R0\n\tMOV\t$93, R8\n\tSVC\t$0\n'
  printf 'good:\n\tMOV\tR2, R0\n\tMOV\t$93, R8\n\tSVC\t$0\n'
} > $W/t.s

$IX/assembler/Main.exe -m 7 -o $W/t.7 $W/t.s && $IX/linker/Main.exe -m 7 -H7 -nofollow -E _start -o $W/t.exe $W/t.7 || {
  echo "FAIL pool_case: not built"; exit 1; }

# the table: the words after BR R17 (0xd61f0220)
words=$(od -A n -v -t x4 $W/t.exe | tr -s ' ' '\n' | grep .)
table=$(echo "$words" | grep -A $N -m1 '^d61f0220$' | tail -$N)
bad=$(echo "$table" | grep -c '^14')
if [ $(echo "$table" | wc -l) != $N ] || [ $bad != 0 ]; then
  echo "FAIL pool_case: a B among the table's $N entries ($bad)"; exit 1
fi
if [ "$(uname -s)-$(uname -m)" = Linux-aarch64 ]; then
  chmod +x $W/t.exe; $W/t.exe; status=$?
  [ $status = 154 ] || { echo "FAIL pool_case: exit $status, not 154"; exit 1; }
fi
echo "pool_case: the pool flushed before the table, not inside it"
