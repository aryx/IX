#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The tests of TinyML.ml: each program of languages/ml/tests/tiny/
# compiled by tiny-ml, linked by tiny-cpu with the runtime (ml.c and
# a main giving it tiny-cpu's memory, by tiny-cc), run by tiny-cpu, and
# its output and exit status compared with the recorded ones (prog.out,
# or prog.tiny-ml.out where tiny-ml's own behavior is another: the order
# of a.(i) <- v's operands,
# max_int of 31 bits). They were ocaml-light's ocamlopt's; RECORD=1
# records them again, from the ocamlfind ocamlopt in the PATH (OCaml's:
# what TinyML_fuzz.py's programs need, make test-vs-ocaml-light). Then the
# collector's law: each program again with a heap of 64 words, where it
# collects all the time, the same output. Not gc (its lists are deeper
# than tiny-cpu's memory holds). A program with an integer beyond 31
# bits is refused (TinyCPU is 32 bits), and said so. Then what tiny-ml
# reads and erases (TinyML_tests/forgotten.ml: a capability's type, a
# coercion to one): the same functions' code as a program without it.
# Last, units compiled apart and linked, and the compiler's errors.
# All compiled with OPT, -O3 as tiny/'s Buildfiles, or OPT=-O0: the
# simple compiler (TinyML/Opti.mli), the programs alone, since the
# links check what static closures make (a unit's unused code left out).
# usage: [OPT=-O0] TinyML_test.sh [prog.ml...]

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TML=${TML:-$ROOT/_build/default/tiny/TinyML/TinyML.exe}
OPT=${OPT:--O3}
TML="$TML $OPT"
TC="${TC:-$ROOT/_build/default/tiny/TinyC/TinyC.exe} -O3"
CPU=${CPU:-$ROOT/_build/default/tiny/TinyCPU.exe}
. $ROOT/tiny/tests/link.sh
W=${W:-$(mktemp -d)}; mkdir -p $W
[ -n "${KEEP:-}" ] || trap 'rm -rf $W' EXIT
progs=("$@")

# the runtime: ml.c, its memory a main's (the heap from 64 words,
# or from 4096, with an area of 160 KB for the big strings too, taken
# from its halves: bigs.ml has them both ways, and with 4096 nothing is
# collected before bigs_live.ml's, which moves what is live twice), exit
# tiny-cpu's call. The value stack has its limit, as mlsys.c's, said at
# the next allocation past it. A program runs in 2 MB (tiny-cpu -m 2),
# its machine stack above the image. (old: a value
# stack of 32768 words, no limit, in 1 MB: exceptions.ml's deep 10000,
# 50000 words and 160 KB of the machine stack, wrote over the heap's
# first blocks and the image's strings, unseen while -O3's code did not
# use them again)
L=$ROOT/tiny/runtime/c
for h in 4096 64; do
  cat > $W/main$h.c <<EOC
#include "$ROOT/tiny/runtime/ml/ml.c"
static value vstack[65536];
static value space[131072];
void main(void) {
  ml_vlimit = vstack + 65536 - 1024;
  $([ $h = 4096 ] && echo 'ml_bigs = 40000;')
  ml_run(vstack, space, space + 65536, 65536, $h); flush(); exit(0);
}
EOC
  $TC -o $W/main$h.o $W/main$h.c || { echo "FAIL the runtime: tiny-cc"; exit 1; }
done
printf 'exit:\n\tldw\tr1, 0(sp)\n\tsys\t0\n' > $W/exit.s
ml_lib $W/lib || { echo "FAIL the library: tiny-ml"; exit 1; }

# (SLOW: tiny-cpu's seconds for a program, 120 under make test's load;
# more for tiny-cpu built by mini-ml, whose code is slower: SLOW=300)
T=$ROOT/languages/ml/tests/tiny
# (and string_patterns.ml, let_ops.ml and mlpp's views.ml, [%s], OCaml's
# let* and [%view] in tiny-ml, not among ocaml-light's programs, which
# has none of them)
[ ${#progs[@]} = 0 ] && progs=($T/*.ml $ROOT/tiny/tests/TinyML_tests/string_patterns.ml $ROOT/tiny/tests/TinyML_tests/let_ops.ml $ROOT/languages/ml/tests/pp/views.ml)
# a program a job, all at once; its lines in $W/$b.log, printed after,
# in the programs' order
one() {
  local ml=$1 b out want got h
  ml=$(realpath $ml); b=$(basename $ml .ml)
  [ $b = gc ] && return
  out=${ml%.ml}.out
  if [ -n "${RECORD:-}" ]; then
    (cd $W && mkdir -p $b.ref && cp $ml $b.ref/$b.ml && cd $b.ref && ocamlfind ocamlopt -pp "$ROOT/_build/default/languages/ml/Main.exe -pp" -o $b $b.ml 2>/dev/null) || { echo "FAIL $b: ocamlopt"; return; }
    (cd $W/$b.ref && timeout 10 ./$b 2>&1; echo "exit $?") > $out
  fi
  if ! $TML -L $W/lib -o $W/$b.o $ml 2> $W/$b.err; then
    if grep -q "beyond 31 bits" $W/$b.err; then echo "refused $b"; else echo "FAIL $b: $(cat $W/$b.err)"; fi
    return
  fi
  [ -f ${ml%.ml}.tiny-ml.out ] && out=${ml%.ml}.tiny-ml.out
  want=$(cat $out)
  for h in 4096 64; do
    # the program before main.o, whose arrays a jal would not jump over
    link_tm $W/$b.$h $L/start.s $L/udivmod.s $W/exit.s $W/$b.o $W/main$h.o $LIB_O || { echo "FAIL $b: linking"; return; }
    got=$(timeout ${SLOW:-120} $CPU -m 2 $W/$b.$h 2>&1; echo "exit $?")
    local tag=; [ $h = 64 ] && tag=" heap 64"
    if [ "$want" = "$got" ]; then echo "ok $b$tag"; else echo "FAIL $b$tag"; /usr/bin/diff <(echo "$want") <(echo "$got") | /usr/bin/head -10; fi
  done
}
for ml in "${progs[@]}"; do one $ml > $W/$(basename $ml .ml).log 2>&1 & done
wait
for ml in "${progs[@]}"; do cat $W/$(basename $ml .ml).log; done
failures=$(cat $W/*.log | grep -c '^FAIL')
refused=($(cat $W/*.log | sed -n 's/^refused //p' | sort))
# what is read and erased (ix's capabilities; TinyML_tests/forgotten.ml
# says what): under -O3 (Opti's erase), the same functions' code as
# without it. Compared without the closures' pieces, a label's ending
# in .c, and their code for calls through a closure, _w
# (Opti.erasing_entry()), which a closure of plain.ml does not need;
# tiny-lk drops both when nothing uses them
F=$ROOT/tiny/tests/TinyML_tests
# (each as x.ml: a unit's name is in its symbols)
mkdir -p $W/f $W/p; cp $F/forgotten.ml $W/f/x.ml; cp $F/plain.ml $W/p/x.ml
functions() {
  sed 's/_w\.c/.c/g' "$1" | awk '
    { piece = piece $0 "\n" }
    /^[^ \t].*(_w|\.c):$/ { closure = 1 }
    /^\t\.piece$/ { if (!closure) printf "%s", piece; piece = ""; closure = 0 }
    END { if (!closure) printf "%s", piece }'
}
if $TML -O3 -L $W/lib -S $W/f/x.ml > $W/forgotten.s && $TML -O3 -L $W/lib -S $W/p/x.ml > $W/plain.s &&
   [ "$(functions $W/forgotten.s)" = "$(functions $W/plain.s)" ]
then echo "ok erased: the functions' code of plain.ml"; else echo "FAIL erased"; failures=$((failures + 1)); fi
if [ "$OPT" = -O0 ]; then echo "$failures failure(s)"; [ $failures = 0 ]; exit; fi
# a program of units compiled apart (TinyML_tests/units/: Shapes, with
# its .mli, then Main, which finds Shapes.tmi by -I), each by tiny-ml
# -c; its start made of the files it links (TinyML/Link.mli: each
# unit's interface beside its object), the library's first (OCaml's
# rule); linked: Main.out's output, as when compiled whole; and
# Shapes's unused function left out by tiny-lk (the start prog_main.o,
# not main.o, which is Main.o on macOS's file system, blind to case)
UT=$F/units; mkdir -p $W/units
if $TML -L $W/lib -c -o $W/units/Shapes.o $UT/Shapes.ml && $TML -L $W/lib -c -I $W/units -o $W/units/Main.o $UT/Main.ml \
   && $TML -o $W/units/prog_main.o $LIB_O $W/units/Shapes.o $W/units/Main.o \
   && link_tm $W/units/prog $L/start.s $L/udivmod.s $W/exit.s $W/units/prog_main.o $W/units/Shapes.o $W/units/Main.o $W/main4096.o $LIB_O \
   && [ "$(timeout 60 $CPU $W/units/prog 2>&1; echo "exit $?")" = "$(cat $UT/Main.out)" ] \
   && $TML -L $W/lib -o $W/units/whole.o $UT/Shapes.ml $UT/Main.ml && link_tm $W/units/whole $L/start.s $L/udivmod.s $W/exit.s $W/units/whole.o $W/main4096.o $LIB_O \
   && [ "$(timeout 60 $CPU $W/units/whole 2>&1; echo "exit $?")" = "$(cat $UT/Main.out)" ]
then echo "ok units: Shapes and Main compiled apart, and whole, Main.out's output"; else echo "FAIL units"; failures=$((failures + 1)); fi
# type t = [%mli] (TinyML_tests/mli/: Kinds.ml's types its .mli's)
MT=$F/mli; mkdir -p $W/mli
if $TML -L $W/lib -o $W/mli/Kinds.o $MT/Kinds.ml && link_tm $W/mli/kinds $L/start.s $L/udivmod.s $W/exit.s $W/mli/Kinds.o $W/main4096.o $LIB_O \
   && [ "$(timeout 60 $CPU $W/mli/kinds 2>&1; echo "exit $?")" = "$(cat $MT/Kinds.out)" ]
then echo "ok [%mli]: a variant, a record, a second name, the .mli's"; else echo "FAIL [%mli]"; failures=$((failures + 1)); fi
# a .tmi given is not taken: interfaces are -I's
if [ "$($TML -L $W/lib -c -o $W/units/X.o $W/units/Shapes.tmi $UT/Main.ml 2>&1 | head -1)" = "usage: tiny-ml [-L dir] [-S] [-o out.o] file.ml..." ]
then echo "ok units: a .tmi given, the usage"; else echo "FAIL units: a .tmi given"; failures=$((failures + 1)); fi
# a unit's names are M.x in the units after it, x after open M only
printf 'let () = print_int (Shapes.area Dot)\n' > $W/units/Q.ml; printf 'let d = Shapes.Dot\nlet () = print_int (area d)\n' > $W/units/U.ml
if $TML -L $W/lib -c -I $W/units -o $W/units/Q.o $W/units/Q.ml && [ "$($TML -L $W/lib -c -I $W/units -o $W/units/U.o $W/units/U.ml 2>&1)" = "$W/units/U.ml: line 2: unbound area" ]
then echo "ok units: Shapes.area, and area unbound without open Shapes"; else echo "FAIL units: the scopes"; failures=$((failures + 1)); fi
# -I: the interfaces found by the modules a unit names, through an
# alias (module S = Shapes) and an open (open Shapes) too: both
# compiled, Shapes's area bound in each
printf 'module S = Shapes\nlet () = print_int (S.area Dot)\n' > $W/units/A.ml; printf 'open Shapes\nlet () = print_int (area Dot)\n' > $W/units/O.ml
if $TML -L $W/lib -c -I $W/units -o $W/units/A2.o $W/units/A.ml && $TML -L $W/lib -c -I $W/units -o $W/units/O2.o $W/units/O.ml
then echo "ok units: -I, an alias's and an open's interfaces found"; else echo "FAIL units: -I"; failures=$((failures + 1)); fi
# -depend: a unit's line, the interfaces of the units it names (their
# sources in -I's directories) and its .mli; a file's own alias not a
# unit (module Shapes2 = Shapes names Shapes alone); a file tiny-ml
# cannot read said and left out
mkdir -p $W/dep; cp $UT/Shapes.ml $UT/Main.ml $W/dep/; printf 'module Shapes2 = Shapes\nlet () = print_int (Shapes2.area Dot)\n' > $W/dep/B.ml
printf 'let x = 1e6\n' > $W/dep/F.ml
if [ "$(cd $W/dep && $TML -depend -I . Main.ml B.ml F.ml 2> $W/dep/err)" = "Main.o: Shapes.tmi
B.o: Shapes.tmi" ] && [ "$(cat $W/dep/err)" = "tiny-ml -depend: F.ml: line 1: bad integer 1e6, left out" ]
then echo "ok units: -depend, the units named, an alias not one, a file not read left out"; else echo "FAIL units: -depend"; failures=$((failures + 1)); fi
# open M: M's constructors shadow the library's before them (Common's
# exception Error over Logs's level Error, a constant), as M.C does
printf 'open Common\nlet f () = try error "x" with Error m -> m\n' > $W/units/E1.ml
printf 'let f () = try Common.error "x" with Common.Error m -> m\n' > $W/units/E2.ml
if $TML -L $W/lib -c -o $W/units/E1.o $W/units/E1.ml && $TML -L $W/lib -c -o $W/units/E2.o $W/units/E2.ml
then echo "ok units: open Common, its Error the one a bare Error names"; else echo "FAIL units: open's constructors"; failures=$((failures + 1)); fi
# two units' exceptions of one name, beside Common's: three exceptions,
# linked together, B's handler not catching A's
printf 'exception Error of string\nlet f () = raise (Error "a")\n' > $W/units/ExA.ml
printf 'exception Error of string\nlet g () = raise (Error "b")\n' > $W/units/ExB.ml
printf 'let () = print_endline (try ExA.f () with ExB.Error _ -> "B" | ExA.Error m -> m)\n' > $W/units/ExM.ml
if $TML -L $W/lib -o $W/units/ex.o $W/units/ExA.ml $W/units/ExB.ml $W/units/ExM.ml \
   && link_tm $W/units/ex $L/start.s $L/udivmod.s $W/exit.s $W/units/ex.o $W/main4096.o $LIB_O \
   && [ "$(timeout 60 $CPU $W/units/ex 2>&1; echo "exit $?")" = "a
exit 0" ]
then echo "ok units: two units' Error, two exceptions"; else echo "FAIL units: two units' Error"; failures=$((failures + 1)); fi
# a string the file ends inside, after a backslash or not: an error
# that names the file, not a read past its end
printf 'let x = "abc\n' > $W/dep/S1.ml; printf 'let y = "ab\\' > $W/dep/S2.ml
if [ "$($TML -c -o $W/dep/S1.o $W/dep/S1.ml 2>&1; echo "exit $?")" = "$W/dep/S1.ml: unterminated string
exit 1" ] && [ "$($TML -c -o $W/dep/S2.o $W/dep/S2.ml 2>&1; echo "exit $?")" = "$W/dep/S2.ml: unterminated string
exit 1" ]
then echo "ok lexer: an unterminated string"; else echo "FAIL lexer: an unterminated string"; failures=$((failures + 1)); fi
# a match that misses a case, a case never used, a let whose pattern can
# fail: errors, each with its definition's line (the accepted matches are
# ../../languages/ml/tests/tiny/exhaustive.ml). The last is a match not
# in parentheses that takes the case after it.
miss() {
  printf "type t = A | B of int\n$1\n" > $W/dep/M.ml
  [ "$($TML -c -o $W/dep/M.o $W/dep/M.ml 2>&1)" = "$W/dep/M.ml: line 2: $2" ]
}
if miss 'let f v = match v with A -> 0' "a match that misses a case" \
   && miss 'let f l = match l with [] -> 0 | [ x ] -> x' "a match that misses a case" \
   && miss 'let f b v = match v with A -> 0 | B n when b -> n' "a match that misses a case" \
   && miss 'let f n = match n with 0 -> 1 | 1 -> 2' "a match that misses a case" \
   && miss 'let f p = match p with (true, _) -> 1 | (_, true) -> 2' "a match that misses a case" \
   && miss 'let f v = match v with A -> 0 | B _ -> 1 | _ -> 2' "a case that is never used" \
   && miss 'let f p = match p with (true, _) -> 1 | _ -> 2 | (false, true) -> 3' "a case that is never used" \
   && miss 'let f v = let (B n) = v in n' "a let whose pattern misses a case" \
   && miss 'let f l = match l with [ q ] -> match q with A -> 1 | B _ -> 2 | _ -> 0' "a case that is never used"
then echo "ok types: matches that miss a case, cases never used"; else echo "FAIL types: matches that miss a case, cases never used"; failures=$((failures + 1)); fi
# a unit's .mli against its .ml: a val the .ml does not define, a type
# not the .ml's or more general than it, errors; a type less general
# than the .ml's, an abstract type, a name the .mli leaves out, taken
printf 'let f x = x + 1\nlet id x = x\nlet g = 3\n' > $W/dep/I.ml
mli() {
  printf "$1\n" > $W/dep/I.mli
  [ "$($TML -L $W/lib -c -o $W/dep/I.o $W/dep/I.ml 2>&1)" = "$2" ]
}
if mli 'val f : int -> string' "$W/dep/I.mli: f: the .mli says (int -> string), the .ml (int -> int)" \
   && mli 'val h : int' "$W/dep/I.mli: h: in the .mli, not defined" \
   && mli "val id : 'a -> 'b" "$W/dep/I.mli: id: the .mli says ('a -> 'b), the .ml ('a -> 'a)" \
   && mli "type t\nval id : int -> int\nval f : int -> int" ""
then echo "ok types: a .mli against its .ml"; else echo "FAIL types: a .mli against its .ml"; failures=$((failures + 1)); fi
rm -f $W/dep/I.mli
# a number or an escape tiny-ml cannot read: an error with its line (old:
# int_of_string's Failure said as the error; \999 an uncaught
# Invalid_argument, and '\999' a char of code 999)
printf 'let x = 1\nlet y = 99999999999999999999999\n' > $W/dep/N1.ml; printf 'let s = "\\9zz"\n' > $W/dep/N2.ml
printf 'let s = "\\999"\n' > $W/dep/N3.ml; printf "let c = '\\\\999'\n" > $W/dep/N4.ml
lexed() { $TML -c -o $W/dep/N.o $W/dep/$1 2>&1; echo "exit $?"; }
if [ "$(lexed N1.ml)" = "$W/dep/N1.ml: line 2: bad integer 99999999999999999999999
exit 1" ] && [ "$(lexed N2.ml)" = "$W/dep/N2.ml: line 1: bad escape \\9zz
exit 1" ] && [ "$(lexed N3.ml)" = "$W/dep/N3.ml: line 1: bad escape \\999
exit 1" ] && [ "$(lexed N4.ml)" = "$W/dep/N4.ml: line 1: bad escape \\999
exit 1" ]
then echo "ok lexer: a number and escapes too big"; else echo "FAIL lexer: a number and escapes too big"; failures=$((failures + 1)); fi
# a name defined twice, the later is the one the units after see
printf 'let f x = x + 1\nlet f x = x * 10\n' > $W/units/Twice.ml; printf 'let () = print_int (Twice.f 3)\n' > $W/units/R.ml
if $TML -L $W/lib -c -o $W/units/Twice.o $W/units/Twice.ml && $TML -L $W/lib -c -I $W/units -o $W/units/R.o $W/units/R.ml \
   && $TML -o $W/units/rmain.o $LIB_O $W/units/Twice.o $W/units/R.o \
   && link_tm $W/units/twice $L/start.s $L/udivmod.s $W/exit.s $W/units/rmain.o $W/units/Twice.o $W/units/R.o $W/main4096.o $LIB_O \
   && [ "$(timeout 60 $CPU $W/units/twice 2>&1)" = 30 ]
then echo "ok units: a name defined twice, the later"; else echo "FAIL units: a name defined twice"; failures=$((failures + 1)); fi
# two units' constructors of one name, told apart where qualified, an
# alias's too (A.Add, I.Mul), an unqualified one the opened unit's
# (open Isa), and an error when neither unit is open (Tree's names; old:
# the latest read, whichever the order of reading made it); and a
# constructor's tag its own type's (old: the second unit's Add was both,
# a type error, so tiny-cc could not use TinyMachineISA's types)
printf 'type arith = Add | Sub\nlet show = function Add -> "add" | Sub -> "sub"\n' > $W/units/A.ml
printf 'type alu = Sub | Add | Mul\nlet show = function Add -> "ADD" | Sub -> "SUB" | Mul -> "MUL"\n' > $W/units/Isa.ml
printf 'module I = Isa\nlet () = print_string (A.show A.Add ^ " " ^ I.show I.Mul ^ " " ^ A.show A.Sub ^ " " ^ Isa.show Isa.Add)\n' > $W/units/C.ml
printf 'open Isa\nlet () = print_string (A.show A.Add ^ show Add)\n' > $W/units/C2.ml
printf 'let () = print_string (A.show A.Add ^ Isa.show Add)\n' > $W/units/C3.ml
if $TML -L $W/lib -c -o $W/units/A.o $W/units/A.ml && $TML -L $W/lib -c -o $W/units/Isa.o $W/units/Isa.ml \
   && $TML -L $W/lib -c -I $W/units -o $W/units/C.o $W/units/C.ml \
   && $TML -o $W/units/cmain.o $LIB_O $W/units/A.o $W/units/Isa.o $W/units/C.o \
   && link_tm $W/units/clash $L/start.s $L/udivmod.s $W/exit.s $W/units/cmain.o $W/units/A.o $W/units/Isa.o $W/units/C.o $W/main4096.o $LIB_O \
   && [ "$(timeout 60 $CPU $W/units/clash 2>&1)" = "add MUL sub ADD" ] \
   && $TML -L $W/lib -c -I $W/units -o $W/units/C2.o $W/units/C2.ml \
   && [ "$($TML -L $W/lib -c -I $W/units -o $W/units/C3.o $W/units/C3.ml 2>&1)" = "$W/units/C3.ml: constructor Add of several units (A.Add, Isa.Add): say which, M.Add, or open M" ]
then echo "ok units: two units' constructors of one name, qualified, opened, or said ambiguous"; else echo "FAIL units: two units' constructors of one name"; failures=$((failures + 1)); fi
# a unit's operator named M.( op ), and through an alias (old: M taken
# for a constructor)
printf 'let ( +++ ) a b = (a * 10) + b\n' > $W/units/Ops.ml
printf 'module O = Ops\nlet () = print_int (Ops.( +++ ) 1 2); print_int (O.( +++ ) 3 4)\n' > $W/units/D.ml
if $TML -L $W/lib -c -o $W/units/Ops.o $W/units/Ops.ml && $TML -L $W/lib -c -I $W/units -o $W/units/D.o $W/units/D.ml \
   && $TML -o $W/units/dmain.o $LIB_O $W/units/Ops.o $W/units/D.o \
   && link_tm $W/units/ops $L/start.s $L/udivmod.s $W/exit.s $W/units/dmain.o $W/units/Ops.o $W/units/D.o $W/main4096.o $LIB_O \
   && [ "$(timeout 60 $CPU $W/units/ops 2>&1)" = "1234" ]
then echo "ok units: a unit's operator, M.( op )"; else echo "FAIL units: a unit's operator, M.( op )"; failures=$((failures + 1)); fi
# (the sources beside the objects, as the Buildfile has them, for the
# manifest below)
cp $UT/Shapes.ml $UT/Main.ml $W/units/
TL="$TL -map" link_tm $W/units/prog $L/start.s $L/udivmod.s $W/exit.s $W/units/prog_main.o $W/units/Shapes.o $W/units/Main.o $W/main4096.o $LIB_O
if grep -q "Shapes.f[0-9]*_area$" $W/units/prog.map && ! grep -q "_unused" $W/units/prog.map; then echo "ok units: what nothing uses left out"
else echo "FAIL units: the sweep"; failures=$((failures + 1)); fi
# (its manifest, marshalled: the sources' paths are in its bytes as
# they are; mini-analyze reads it whole)
if head -c 16 $W/units/prog.manifest | grep -q '^tiny-manifest 3$' \
   && grep -aq "$W/units/Shapes.ml" $W/units/prog.manifest \
   && grep -aq "$W/units/Main.ml" $W/units/prog.manifest
then echo "ok units: tiny-lk -map's manifest names each unit's .ml"
else echo "FAIL units: tiny-lk -map's manifest"; failures=$((failures + 1)); fi
[ ${#refused[@]} = 0 ] || echo "refused (an integer beyond 31 bits): ${refused[*]}"
echo "$failures failure(s)"
[ $failures = 0 ]
