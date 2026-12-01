#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The test of TinyUtilities.ml: each utility of tiny-utils and its twin
# of m-ix's utilities/ (mini-wc for wc...) run on the same arguments and
# the same input, in a directory made here. Their standard output and
# their exit status must be the same. Standard error is not compared:
# tiny-utils words all its errors as "tool: file: reason" on purpose.
# A case marked "sorted" compares the outputs sorted: du lists in
# name order, where the twin keeps the directory's order (du of two
# directories, d and 'a dir', or du -a). Not tested:
# cat with a file it cannot open before others, as Plan 9's cat stops
# there and tiny-utils's goes on to the next file, as all its filters do;
# mv of a directory
# into another directory, which the twin refuses (a move between two
# directories is a copy and a remove in 9P) and the host's rename does;
# sleep x, which the twin reads as 0 and tiny-utils refuses; sort -n of
# lines with the same number, which the twin leaves in their order and
# tiny-utils orders by their bytes (so its output does not depend on the
# input's order): sort's cases have no such ties.
# Then ln, ps, kill and data2s, checked by themselves, date against the twin's
# seconds since 1970, and tiny-utils run by a link named after a
# utility.
# usage: TinyUtilities_test.sh

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TU=${TU:-$ROOT/_build/default/tiny/TinyUtilities.exe}
MINI=${MINI:-$ROOT/bin}
[ -x $MINI/mini-wc ] || { echo "skip TinyUtilities_test.sh (no m-ix utilities in $MINI)"; exit 0; }
W=$(mktemp -d); trap 'rm -rf $W' EXIT
failures=0 n=0

# a fresh directory for each case, as removing and making change it
setup() {
  rm -rf $W/t; mkdir $W/t; cd $W/t
  printf 'hello world\nsecond line\n\nlast' > f
  printf 'hello' > p; : > empty
  printf 'a\nb\n' > l1; printf 'a\nc\n' > l2
  seq 1 40 > nums
  printf '\001\t\r\n\177 ok' > bin
  printf 'apple 10\nbanana 9\nCherry 100\napple 10\nkiwi -3\n\nlast' > fruits
  printf '10 b\n-2 a\n7 c\n100 d\n0 e\n' > ranked
  printf 'one\ntwo apple\n' > other
  mkdir -p d/e "a dir"; echo x > d/e/g; echo yy > d/h
  head -c 3000 nums > d/big
}

# [same input mode utility args...]: input is what is given on stdin
same() {
  local input=$1 mode=$2 tool=$3; shift 3
  n=$((n + 1))
  local a b
  setup; a=$(printf '%s' "$input" | $TU $tool "$@" 2>/dev/null; echo "status $?"; ls -R)
  setup; b=$(printf '%s' "$input" | $MINI/mini-$tool "$@" 2>/dev/null; echo "status $?"; ls -R)
  if [ "$mode" = sorted ]; then a=$(echo "$a" | sort); b=$(echo "$b" | sort); fi
  if [ "$a" != "$b" ]; then
    failures=$((failures + 1)); echo "FAIL $tool $*"
    diff <(echo "$b") <(echo "$a") | head -10
  fi
}

same "" - cat f
same "" - cat f p nosuch
same "from stdin" - cat
same "" - echo hello   world
same "" - echo -n no newline
same "" - echo
same "" - wc f
same "" - wc f p d/h
same "" - wc -l nums
same "" - wc -w -c f
same "  two  words
and three more " - wc
same "" - wc nosuch
same "" - tail nums
same "" - tail -3 nums
same "" - tail -n 1 f
same "" - tail -2 f
same "" - tail +38 nums
same "a
b
c
" - tail -2
same "tee'd" - tee out1 out2
same "" - xd f
same "" - xd -b f
same "" - xd -c f
same "" - xd -c bin
same "" - xd nums
same "ab" - xd
same "" - ls
same "" - ls d
same "" - ls d/ f
same "" - ls .
same "" - ls d/h
same "" - ls nosuch
same "" - walk
same "" - walk d
same "" - walk d/h
same "" sorted du
same "" - du d
same "" - du d/h
same "" sorted du -a d
same "" - rm f
same "" - rm d
same "" - rm nosuch
same "" - rm -r d
same "" - rm -f nosuch
same "" - rm -f f nosuch
same "" - rm -rf d nosuch
same "" - mkdir x y
same "" - mkdir d
same "" - mkdir -p d/e/f/g
same "" - mkdir q/r
same "" - seq 3
same "" - seq 0
same "" - seq 2 5
same "" - seq 1 3 10
same "" - seq 10 -3 1
same "" - basename /a/b.c
same "" - basename /a/b.c .c
same "" - basename b.c b.c
same "" - basename a/b/
same "" - basename -d a/b
same "" - basename -d b
same "" - cmp f f
same "" - cmp f p
same "" - cmp p f
same "" - cmp l1 l2
same "" - cmp -s l1 l2
same "" - cmp f nosuch
same "" - grep apple fruits
same "" - grep apple fruits other
same "" - grep -n 'an+a' fruits
same "" - grep -n apple fruits other
same "" - grep -c a fruits other
same "" - grep -l apple fruits other f
same "" - grep -v a fruits
same "" - grep -i cherry fruits
same "" - grep zzz fruits
same "" - grep apple nosuch
same "" - grep '(' fruits
same "" - grep 'a)' fruits
same "" - grep '*a' fruits
same "" - grep 'st$' fruits
same "" - grep '^$' fruits
same "" - grep '^(apple|kiwi) ' fruits
same "" - grep '[0-9][0-9]+$' fruits
same "" - grep '[^a-z ]' fruits
same "" - grep 'b?an(an)*a' fruits
same "" - grep '\.' f
same "" - grep 'x|' fruits
same "" - grep '' fruits
same "" - grep '[]a]' fruits
same "" - grep '|x' fruits
same "" - grep '()' fruits
same "" - grep 'a||b' fruits
same "" - grep '[a-]' fruits
same "" - grep '[a-z' fruits
same "" - grep '[-a]' ranked
same "" - grep 'e[ln]' f fruits
same "" - grep 3 nums
same "" - grep -c '' nums
same "a b
c d
a
" - grep a
same "" - sort fruits
same "" - sort -r fruits
same "" - sort -u fruits
same "" - sort fruits other
same "" - sort -n ranked
same "" - sort -rn ranked
same "" - sort +1 ranked
same "" - sort -n nums
same "" - sort -nr nums
same "" - sort nosuch
same "c
a
b
" - sort
same "" - cp f g
same "" - cp f d
same "" - cp f p d/e
same "" - cp f p l1
same "" - cp nosuch g
same "" - cp d g
same "" - cp f f
same "" - cp f ./f
same "" - cp
same "" - mv f g
same "" - mv f d
same "" - mv f p d/e
same "" - mv d dd
same "" - mv d/e d/ee
same "" - mv nosuch g
same "" - mv f p l1
same "" - touch f new
same "" - touch d/e/new2
same "" - touch nosuch/x
same "" - pwd
same "" - sleep 0
same "" - sleep .1
same "" - test
same "" - test -f f
same "" - test -f d
same "" - test -d d
same "" - test -e nosuch
same "" - test -s f
same "" - test -s empty
same "" - test -n ""
same "" - test -z ""
same "" - test abc
same "" - test ""
same "" - test a = a
same "" - test a != a
same "" - test 3 -lt 10
same "" - test 10 -le 3
same "" - test 4 -eq 4 -a 5 -gt 6
same "" - test ! -f f
same "" - test -f nosuch -o -d d
same "" - test ! -f f -o -d d
same "" - test "(" -f f -a -d nosuch ")" -o a = a
same "" - test -f f -a "(" -d nosuch -o -e p ")"
same "" - test "(" -f f
same "" - test -f
same "" - test a b

# ln, which has no twin (Plan 9 has no hard links), and ls -l: checked by
# themselves.
# [check NAME COMMANDS]: COMMANDS succeed, in a fresh directory
check() {
  n=$((n + 1)); setup
  if ! (eval "$2") > $W/check.out 2>&1; then failures=$((failures + 1)); echo "FAIL $1"; cat $W/check.out | head -5; fi
}
check "ln: the same bytes by a second name" '$TU ln f g && cmp -s f g'
check "ln: a write by one name seen by the other" '$TU ln f g && echo more >> g && tail -1 f | grep -q more'
check "ln: the file kept when its first name goes" '$TU ln f g && rm f && [ "$(head -1 g)" = "hello world" ]'
check "ln: into a directory, under its own name" '$TU ln f p d && cmp -s f d/f && cmp -s p d/p'
check "ln: a directory refused" '! $TU ln d dd 2>/dev/null && [ ! -e dd ]'
check "ln: a file that is not there refused" '! $TU ln nosuch g 2>/dev/null'
check "ln: a name already there refused" '! $TU ln f p 2>/dev/null && [ "$(cat p)" = hello ]'
# ls -l, which has no twin either (the twin's has owners, modes, times)
check "ls -l: a file's kind, links and size" '[ "$($TU ls -l p)" = "-   1        5 p" ]'
check "ls -l: two names, two links each" '$TU ln f g && $TU ls -l f g | grep -c "^-   2 " | grep -q 2'
check "ls -l: one link again when a name goes" '$TU ln f g && rm g && $TU ls -l f | grep -q "^-   1 "'
check "ls -l: a directory" '$TU ls -l . | grep -q "^d.* ./d$"'

# date, against the twin's seconds since 1970: the days of the leap
# years, the months' ends, the last second tiny-ml's 31 bits hold
for s in 0 86399 5097600 5184000 31535999 31622400 1077840000 1073741823; do
  n=$((n + 1))
  [ "$($TU date $s)" = "$($MINI/mini-date $((s + 946684800)))" ] || { failures=$((failures + 1)); echo "FAIL date $s: $($TU date $s)"; }
done
check "date -n: the seconds given" '[ "$($TU date -n 100)" = 100 ]'
# ps and kill, which have no twin (mini-ps reads Plan 9's /proc): ps on
# a copy of tiny-kernel's /dev/ps
printf '12 1 running 0 32768 /bin/ps -a\n1 0 waiting - 1024 sh\n' > $W/ps
check "ps: by pid, in columns, the program's name" '[ "$($TU ps $W/ps)" = "$(printf "PID PARENT STATE   CORE    KB CMD\n  1      0 waiting    -  1024 sh\n 12      1 running    0 32768 ps")" ]'
check "ps -a: the whole command line" '$TU ps -a $W/ps | grep -q " /bin/ps -a$"'
check "ps: nothing printed when there is no /dev/ps" '! $TU ps $W/nosuch > out 2>/dev/null && [ ! -s out ]'
check "kill: a process ended" 'sleep 30 & p=$!; $TU kill $p; wait $p; [ $? = 137 ]'
check "kill: no such process refused" '! $TU kill 999999 2>/dev/null'
# data2s, whose twin is principia's (DATA lines for Plan 9's assemblers):
# the bytes, 16 a line, between the label and its _end; tiny-as reading
# them is KGraphics_test.sh's and the kernel's
setup
check "data2s: the bytes under the label" '[ "$($TU data2s x < bin)" = "$(printf "x:\n\t.byte\t1, 9, 13, 10, 127, 32, 111, 107\nx_end:\n\t.align\t4")" ]'
check "data2s: 16 bytes a line" '[ "$(head -c 17 nums | $TU data2s n | sed -n 3p)" = "$(printf "\t.byte\t57")" ]'
check "data2s: nothing, the two labels" '[ "$($TU data2s e < empty)" = "$(printf "e:\ne_end:\n\t.align\t4")" ]'
check "data2s: a name needed" '! $TU data2s < f 2>/dev/null'

# by a link named after the utility
setup
ln -s $TU wc
n=$((n + 1))
[ "$(./wc -l nums)" = "     40 nums" ] || { failures=$((failures + 1)); echo "FAIL wc by a link: $(./wc -l nums)"; }
# and [, which is test with a ] at the end
ln -s $TU [
n=$((n + 1))
[ "$(./[ -f f ]; echo $?; ./[ -d f ]; echo $?; ./[ -f f 2>/dev/null; echo $?)" = "$(printf '0\n1\n1')" ] || { failures=$((failures + 1)); echo "FAIL [ by a link"; }

if [ $failures = 0 ]; then echo "ok $n cases: the same as the twins, and ln, ps, kill and data2s as they should"; else echo "FAIL $failures of $n cases"; exit 1; fi
