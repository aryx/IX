#!/bin/sh
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The tests of TinyBuildSystem.ml: each scenario runs tiny-build in a
# fresh directory and compares what it printed with what it should.

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TB=${TB:-$ROOT/_build/default/tiny/TinyBuildSystem.exe}
# (a recipe is rc's, run by tiny-shell from the PATH: the one beside the
# tiny-build tested, m-ix's tools', or bin/'s, dune's)
export PATH=$(dirname $TB):$ROOT/bin:$PATH
failures=0

# check NAME EXPECTED CMD...: run CMD, compare its output (stdout and
# stderr, and "[exit N]" when not 0) with EXPECTED
check() {
  name=$1 expected=$2; shift 2
  actual=$("$@" 2>&1; st=$?; [ $st -ne 0 ] && echo "[exit $st]")
  if [ "$actual" = "$expected" ]; then echo "ok   $name"
  else echo "FAIL $name"; echo "--- expected"; echo "$expected"; echo "--- got"; echo "$actual"
       failures=$((failures + 1)); fi
}
fresh() { dir=$(mktemp -d); cd "$dir" || exit 1; }

# the recipes fake a compiler: an object is its source, a program the
# concatenation of its objects
hello() {
  cat > Buildfile <<'EOF'
OBJS = hello.o world.o
hello: $OBJS
	echo link; cat $prereq > $target
%.o: %.c
	echo cc $stem; cp $stem.c $target
clean:
	rm -f *.o hello
EOF
  echo 'hello' > hello.c; echo 'world' > world.c
}

fresh; hello
check "from scratch" "echo cc hello; cp hello.c hello.o
cc hello
echo cc world; cp world.c world.o
cc world
echo link; cat hello.o world.o > hello
link" "$TB"
check "idempotent" "tiny-build: hello is up to date" "$TB"
touch hello.c world.c
check "new times, same contents" "tiny-build: hello is up to date" "$TB"
echo 'world!' > world.c
check "minimal: one source edited" "echo cc world; cp world.c world.o
cc world
echo link; cat hello.o world.o > hello
link" "$TB"
check "the result" "hello
world!" cat hello
# a file of the same size and date as recorded is not read again: made
# unreadable after a build a second later (its digest recorded), it is
# still up to date; a second later, rewritten at the same size, read
sleep 1; $TB > /dev/null; chmod 000 world.c
check "a file not read again when its size and date are the same" "tiny-build: hello is up to date" "$TB"
chmod 644 world.c; sleep 1; echo 'world?' > world.c
check "read again when its date changed" "echo cc world; cp world.c world.o
cc world
echo link; cat hello.o world.o > hello
link" "$TB"
check "a virtual target always runs" "rm -f *.o hello" "$TB" clean
check "and again" "rm -f *.o hello" "$TB" clean
check "-n runs nothing" "echo cc hello; cp hello.c hello.o
echo cc world; cp world.c world.o
echo link; cat hello.o world.o > hello" "$TB" -n
check "nothing was made" "no hello.o" sh -c '[ -f hello.o ] || echo no hello.o'
check "-g" 'digraph G {
  "hello.o" -> "hello.c";
  "world.o" -> "world.c";
  "hello" -> "hello.o";
  "hello" -> "world.o";
}' "$TB" -g

# early cutoff: config.h is regenerated identically, foo.o is not rebuilt
fresh
cat > Buildfile <<'EOF'
foo.o: config.h
	echo cc; cp config.h foo.o
config.h: config.in
	echo gen; cut -d' ' -f1 config.in > config.h
EOF
echo 'v1 a comment' > config.in
"$TB" > /dev/null
echo 'v1 another comment' > config.in
check "early cutoff" "echo gen; cut -d' ' -f1 config.in > config.h
gen" "$TB"

# a recipe is in its target's stamp, its variables' values too: a
# changed recipe, or a changed variable in it, remakes the target
fresh
printf 'FLAGS = one\nout: in\n\techo $FLAGS > out\n' > Buildfile
echo in > in
"$TB" > /dev/null
printf 'FLAGS = one\nout: in\n\techo $FLAGS  > out\n' > Buildfile
check "a recipe edited" "echo one  > out" "$TB"
printf 'FLAGS = two\nout: in\n\techo $FLAGS  > out\n' > Buildfile
check "a variable of the recipe changed" "echo two  > out" "$TB"

# -j 2: two one-second recipes in about a second
fresh
cat > Buildfile <<'EOF'
all: a b
a:
	sleep 1; touch a
b:
	sleep 1; touch b
EOF
# (in milliseconds: with whole seconds, 1.1 s begun at x.95 counted 2;
# by perl where date has no %N, macOS's, as tests/lite.sh)
if [ "$(date +%3N)" = 3N ]; then now() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
else now() { date +%s%3N; }; fi
start=$(now)
"$TB" -j 2 > /dev/null
check "-j 2 runs both at once" "yes" sh -c "[ $(( $(now) - start )) -lt 1900 ] && echo yes || echo no"

# a build killed midway keeps what it made: its stamps written after
# each recipe
fresh
cat > Buildfile <<'EOF'
all: a b
a:
	touch a
b:
	sleep 3; touch b
EOF
"$TB" > /dev/null 2>&1 & pid=$!
sleep 1; kill $pid; wait $pid 2> /dev/null
check "a build killed midway keeps what it made" "sleep 3; touch b
tiny-build: a is up to date" sh -c "\"$TB\" -n b; \"$TB\" -n a"

# the checks
fresh
printf 'a: b\n\ttouch a\nb: c\n\ttouch b\nc: a\n\ttouch c\n' > Buildfile
check "cycle" "tiny-build: cycle: a -> b -> c -> a
[exit 1]" "$TB"
fresh
printf '%%.o: %%.c\n\techo cc\n%%.o: %%.s\n\techo as\n' > Buildfile; touch x.c x.s y.c
check "ambiguous" "tiny-build: ambiguous: several patterns make x.o
[exit 1]" "$TB" x.o
check "a pattern whose prerequisite can't be made is not a candidate" "echo cc
cc" "$TB" y.o
fresh
printf 'a: nothere\n\ttouch a\n' > Buildfile
check "don't know how" "tiny-build: don't know how to make nothere
[exit 1]" "$TB"
fresh
printf '%%: %%.gz\n\tgunzip -k $stem.gz\n' > Buildfile; touch foo.gz.gz
check "a pattern once per path: no foo.gz.gz.gz..." "tiny-build: don't know how to make foo
[exit 1]" "$TB" foo
# mk's &: a stem with no / or ., so &.o is the top's x.o alone, and
# sub/x.o is sub/&.o's (with % the two would be ambiguous)
fresh
mkdir sub
printf '&.o: &.c\n\techo top $stem\nsub/&.o: sub/&.c\n\techo sub $stem\n' > Buildfile; touch x.c sub/x.c
check "&: a directory's files" "echo top x
top x" "$TB" x.o
check "&: not another directory's" "echo sub x
sub x" "$TB" sub/x.o

# mk's substitution, ${X:from=to}: each word of X, the pattern's % its
# stem; a word that does not match unchanged (mini-mk prints the same);
# in a rule's line, its : and = inside the braces not the line's
fresh
printf 'CORE = Stdlib List Logs\nLIB = ${CORE:%%=lib/%%.tmi}\nODD = ${CORE:%%t=%%T} ${CORE:L%%=l%%.ml}\nshow:\n\techo $LIB; echo $ODD\nx: ${CORE:%%=%%.c}\n\techo x\n' > Buildfile
check "substitution" "echo lib/Stdlib.tmi lib/List.tmi lib/Logs.tmi; echo Stdlib LisT Logs Stdlib list.ml logs.ml
lib/Stdlib.tmi lib/List.tmi lib/Logs.tmi
Stdlib LisT Logs Stdlib list.ml logs.ml" "$TB" show
check "substitution in a rule" "tiny-build: don't know how to make Stdlib.c
[exit 1]" "$TB" x
printf 'X = a b\nY = ${X:a=b}\n' > Buildfile
check "a substitution with no %" "tiny-build: Buildfile:2: \${...:a=...}: no % in the pattern
[exit 1]" "$TB"
# an error at its file and line: in an included file, its own; after a
# line continued by a backslash, the lines counted
printf 'A = 1\n<inc.mk\n' > Buildfile
printf '# included\nB = ${A\n' > inc.mk
check "an error in an included file, at its line" "tiny-build: inc.mk:2: \${A: no closing brace
[exit 1]" "$TB"
rm inc.mk
printf 'A = x \\\n  y\nB = $Z\n' > Buildfile
check "an error after a continued line, at its line" "tiny-build: Buildfile:3: undefined variable \$Z
[exit 1]" "$TB"

# NAME=value on the command line, over the Buildfile's (mk's): a
# variable of the file set before the lines are read, its own
# assignment left, what is made of it too (TINY=tiny-, the host's tools)
fresh
printf 'TINY =\nML = ${TINY}ml\nshow:\n\techo $ML\n' > Buildfile
check "a variable of the file" "echo ml
ml" "$TB" show
check "and given on the command line" "echo tiny-ml
tiny-ml" "$TB" TINY=tiny- show

# a failing recipe: what depends on it does not run
fresh
printf 'all: bad good\n\techo all\nbad:\n\tfalse\ngood:\n\techo good\n' > Buildfile
check "failure" "false
tiny-build: bad failed
[exit 1]" "$TB"

echo "$failures failure(s)"
[ $failures -eq 0 ]
