#!/bin/sh
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The tests of TinyShell.ml: each script, of the subset it keeps, runs
# through tiny-shell and through 9base's rc in a fresh directory; what
# they print (stdout, stderr, and the exit status) must be the same.

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TS=${TS:-$ROOT/_build/default/tiny/TinyShell.exe}
RC=${RC:-/usr/lib/plan9/bin/rc}
# the reference is 9base's rc: without it (macOS: no 9base), nothing to compare
[ -x "$RC" ] || { echo "skip TinyShell_test.sh (no 9base rc: $RC)"; exit 0; }
failures=0

run() {
  prog=$1 script=$2
  dir=$(mktemp -d)
  (cd "$dir" && printf "%s\n" "$script" > script &&
   env -i PATH=/usr/bin:/bin HOME="$dir" "$prog" ./script a1 'a 2' 2>&1; echo "[exit $?]") |
    sed -e 's/^rc ([^)]*): /tiny-shell: /' -e 's/^[0-9]*: signal: /pid: signal: /'   # the one name that differs; a child's number
  rm -rf "$dir"
}

# same NAME SCRIPT: tiny-shell prints what rc prints (rc given ours
# 2>file as its >[2]file)
same() {
  expected=$(run "$RC" "$(printf '%s' "$2" | sed 's/ 2>/ >[2]/g')") actual=$(run "$TS" "$2")
  if [ "$expected" = "$actual" ]; then echo "ok   $1"
  else echo "FAIL $1"; echo "--- rc"; echo "$expected"; echo "--- tiny-shell"; echo "$actual"
       failures=$((failures + 1)); fi
}

same "words and quotes" "echo a   b 'c  d' 'it''s' ''
echo 'a
b'"
same "lists" 'x=(a b c); echo $x $#x; y=(); echo $#y; z=one; echo $#z'
same "arguments" 'echo $#* $1; echo $2; echo $*; shift; echo $*; shift 5; echo $#*'
same "concatenation" 'x=(a b c); echo $x.o pre$x a^b pre^$x^.c
y=(1 2 3); echo $x$y; echo $x^-^$y'
same "concatenation with a backquote" 'f=/a/b/c.o; echo lib/^`{basename $f}; x=(1 2); echo $x^`{echo y}; y=d/^`{echo z}; echo $y; echo `{echo x}^.o'
same "concatenation errors" 'x=(a b); y=(1 2 3); echo $x$y'
same "an empty list joined" 'echo x$nothing'
same "globs" "touch a.c b.c c.h .hidden; mkdir d; touch d/e.c
echo *.c; echo *.[ch]; echo ?.c; echo [~a].c; echo nomatch* *; echo d/*.c */*.c
echo '*.c'; x='*.c'; echo \$x"
same "redirections" 'echo one > f; echo two >> f; cat < f; cat f 2> err; wc -l < f
ls nonexistent 2> e; cat e | wc -l
{ echo a; ls nonexistent } > g 2> h; cat g; wc -l < h; echo a2>f2; cat f2'
same "a pipe" 'echo hello | tr a-z A-Z | sed s/L/l/g; printf "x\ny\n" | sort -r | head -1'
same "statuses" "false; echo \$status; true; echo \$status; true | false; echo \$status
sh -c 'exit 3'; echo \$status; ! true; echo \$status; ! false; echo \$status"
same "and, or" 'true && echo t1; false && echo f1; false || echo f2; true || echo t2
test -f nope && echo yes || echo no'
same "if, while" 'if(true) echo yes; if(false) echo no
x=(a b c); while(! ~ $#x 0) { echo $x; x=() }
i=(); while(! ~ $#i 3) { i=($i 1); echo $#i }'
same "for" 'for(i in 1 2 3) echo $i; for(f in $*) echo arg $f; for(i in) echo never'
same "braces and subshells" '{ echo a; echo b } | wc -l; x=1; @{ x=2; cd /; echo $x }; echo $x; pwd | grep -c /tmp'
same "functions" 'fn f { echo f: $#* $*; }; f a b; f; fn g { f in g $1 }; g x y
fn h { test $1 -eq 1 }; h 2; echo $status; h 1; echo $status'
same "backquote" 'x=`{echo a b; echo c}; echo $#x $x; for(w in `{echo 1 2}) echo $w
y=`{false}; echo $status $#y'
same "match" "~ abc a*; echo \$status; ~ abc x* y*; echo \$status; x=(a b); ~ \$x b && echo some
~ a.c '*.c' || echo quoted; ~ '*' '*' && echo lit; ~ \$#nothing 0 && echo empty"
same "local assignment" "x=old; x=new sh -c 'echo \$x'; echo \$x; y=a z=b env | grep -c '^[yz]='"
same "background" 'sleep 0.1 && echo later & echo now; wait; echo done'
same "cd" 'mkdir sub; cd sub; pwd | sed s,.*/,,; cd; pwd | grep -c /tmp; cd /nonexistent; echo $status'
same "exit" 'echo a; exit 3; echo b'
same "a builtin with too many arguments" 'cd a b; echo $status; shift 1 2; echo $status; echo after'
same "exit status of a pipe" "sh -c 'exit 3' | sh -c 'exit 4'; echo \$status; sh -c 'exit 3' | sh -c 'exit 4'"
same "a glob, then a name: only the files there" 'mkdir d e; touch d/g; echo */g; echo */zz'
same "a long pipe, and its status" "seq 30 | grep 1 | sort -rn | tail -3 | cat | wc -l
sh -c 'exit 3' | cat | sh -c 'exit 4' | true; echo \$status
{ echo b; echo a } | sort | @{ cat; echo c } | sed s/a/x/ | cat -n"
same "continued lines and comments" 'echo a \
  b # a comment
# alone
echo c#d'
same "the environment" "x=(a b); sh -c 'printenv x' | od -c | sed 1q"
same "a missing program" 'nonexistent_program; echo $status'

same "a signal's status" 'sh -c '"'"'kill -INT $$'"'"'; echo $status; sh -c '"'"'kill -TERM $$'"'"'; echo $status
sh -c '"'"'kill -HUP $$'"'"'; echo $status; sh -c '"'"'kill -KILL $$'"'"'; echo $status; sh -c '"'"'kill -ALRM $$'"'"' || echo $status'
same "a line ended by | && ||" 'echo a |
cat
false ||

echo b && echo c &&
true | ; echo e'   # not echo d |: whether it writes before its reader, nothing, is gone is a race (SIGPIPE said or not)

# the text ended by a | or a &&: an error (rc's names the line and the token)
for s in 'echo a |' 'echo a &&' 'echo a ||
'; do
  got=$($TS -c "$s" 2>&1; echo "[exit $?]")
  if [ "$got" = "tiny-shell: syntax error
[exit 1]" ]; then echo "ok   ended by an operator: $(echo $s)"; else echo "FAIL ended by an operator: $s: $got"; failures=$((failures + 1)); fi
done
# and typed, a line to continue (-i: the commands of a terminal; the prompts are stderr's)
got=$(printf 'echo a |\ntr a b\ntrue &&\n\necho c\n' | $TS -i 2>/dev/null)
if [ "$got" = "b
c" ]; then echo "ok   typed, a line ended by an operator is continued"; else echo "FAIL typed, continued: $got"; failures=$((failures + 1)); fi

# -e, and -c, as mk runs its shell
e_expected=$($RC -e -c 'echo a; false; echo b' 2>&1; echo "[exit $?]")
e_actual=$($TS -e -c 'echo a; false; echo b' 2>&1; echo "[exit $?]")
if [ "$e_expected" = "$e_actual" ]; then echo "ok   -e"; else echo "FAIL -e"; failures=$((failures + 1)); fi
e_expected=$($RC -e -c 'if(false) echo no; false || echo or; ! true; echo still' 2>&1; echo "[exit $?]")
e_actual=$($TS -e -c 'if(false) echo no; false || echo or; ! true; echo still' 2>&1; echo "[exit $?]")
if [ "$e_expected" = "$e_actual" ]; then echo "ok   -e, not in conditions"
else echo "FAIL -e, not in conditions"; echo "$e_expected"; echo "---"; echo "$e_actual"; failures=$((failures + 1)); fi
# a function's body is no condition, even when the function is called from one
e_script='fn f { false; echo after }; if(f) echo y; echo end'
e_expected=$($RC -e -c "$e_script" 2>&1; echo "[exit $?]")
e_actual=$($TS -e -c "$e_script" 2>&1; echo "[exit $?]")
if [ "$e_expected" = "$e_actual" ]; then echo "ok   -e, in a function called from a condition"
else echo "FAIL -e, in a function called from a condition"; echo "$e_expected"; echo "---"; echo "$e_actual"; failures=$((failures + 1)); fi

[ $failures -eq 0 ] && echo "all passed" || { echo "$failures failed"; exit 1; }
