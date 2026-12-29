#!/usr/bin/env bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# mini-ml over all of ix's .ml (plan_ml_bootstrap.md, goal 2): each
# compiled (its names resolved, its types checked, its code made, the
# object to /dev/null); the other units found in its own directory,
# then its program's directories (languages/c's, the kernel's...), then
# the libraries several programs use (lib_core, assembler, machine...),
# then the stdlib (lib_core's). Then each kind of first
# error with its count, and the counts by top directory.
# With -v, each file's error. The kinds are the errors with their names
# taken out: "unbound module Fpath" and "unbound module Logs" are one.
# usage: compile_ix.sh [-v] [path...]

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
ML=${ML:-$ROOT/_build/default/languages/ml/Main.exe}
verbose=; [ "${1:-}" = -v ] && { verbose=1; shift; }
cd $ROOT
declare -A all bad kinds incs
# a program's directories: those with a .ml under its root
# (and dune's copy of each, for the Parser and the Lexer it made of a .mly and a .mll)
# (not lib_core/dotnet/: mini-ml -dotnet's units, Unix's and Marshal's in
# lib_core's place, which a native program must not see)
dirs() { for d in $(tests/ix_files.sh "$1" | grep -E '\.ml[ily]?$' | grep -v '/tests/' | grep -v '^lib_core/dotnet/' | xargs -n1 dirname | sort -u); do echo -n "-I $d -I _build/default/$d "; done; }
# lib_core: ix's commons, and the stdlib
shared="$(dirs lib_core) $(dirs lib_code) $(dirs lib_mime) $(dirs lib_compression) $(dirs lib_crypto) $(dirs lib_executable) $(dirs lib_networking) $(dirs lib_graphics) $(dirs assembler) $(dirs machine)"
# not the tests (the author: "let's not compile testing code with mini-ml for now": they
# use Testo and Alcotest), nor the stdlib itself, nor what needs SDL (Tsdl: mini-qemu's
# window, and its Main, which opens it; "it would require too many things"; tiny-machine's
# window the same, the one tiny program over Sdl_display, which tiny/mkfile does not build,
# its SDL module (TinyMachineSDL), tiny/user/sdl/, the tiny programs in a window of it, and their system, tiny/TinyLibSystem/sdl/;
# mini-squeak's window, and lib_playground's platform with one, mini-drscheme's)
# nor tiny-machine's page and mini-qemu's (machine/raspberry/hosts/web, jit/js), which are js_of_ocaml's (Js_of_ocaml: built by dune only)
# nor OCaml 5's domains (mini-netscape's Worker_spawn by OCaml 5: dune's only; mini-ml's is spawn/large_threads.ml)
# nor tiny-kernel's host/kcap/Kcap, its capabilities' types, OCaml's to check alone (< switch : switch_power >):
# mini-ml and tiny-ml compile the kernel's erased Kcap, as lib_core's Cap for xix's;
# mini-9pi's checked/Kcap the same, its erased one core/kcap/Kcap
# mini-singularity's Programs is generated too (its mkfile's PROGRAMS, their names in an array,
# what each is granted): one of no name here, which has its types
W=$(mktemp -d); trap 'rm -rf $W' EXIT
(echo 'let names : string array = [||]'
 echo 'type grant = Registers of int * int | Interrupt of int'
 echo 'let grants : grant list array = [||]') > $W/Programs.ml
# and what mini-singml makes (its mkfile's MADE and g_%.given): the contracts' modules of
# their declarations, and each program's Given of its manifest (none: nothing)
SINGML=$ROOT/_build/default/kernels/singularity/singml/Main.exe
S=kernels/singularity
mkdir -p $W/contracts
for c in $S/contracts/*.contract; do $SINGML -o $W/contracts $c > /dev/null; done
for f in $(tests/ix_files.sh "$@" | grep -E '\.ml$' | grep -vE '/tests/|^lib_core/(core|base|collections|printing|parsing|system)/|^machine/raspberry/hosts/(sdl/Sdl_display|unix/Main)\.ml$|^machine/raspberry/(hosts/web|jit/js|accel/draw)/|^tiny/TinyMachine/(hosts/(sdl|web)|jit/js)/|^tiny/user/sdl/|^tiny/TinyLibSystem/sdl/|^tiny/TinyLibCore/|^tiny/TinyLibSystem/tinykernel/TinyLibSystem\.ml$|^tiny/user/emacs\.ml$|^languages/smalltalk/hosts/sdl/|^lib_playground/platforms/sdl/|^editors/turbopascal/hosts/sdl/|^lib_terminal/hosts/sdl/|^editors/emacs/hosts/sdl/|^browsers/netscape/spawn/domains\.ml$|^tiny/TinyKernel/host/kcap/|^kernels/9pi/checked/Kcap\.ml$'); do
  d=${f%%/*}; all[$d]=$((${all[$d]:-0} + 1))
  # the program's root: languages/c, languages/ml, or the top directory
  root=$d; [ $d = languages ] && root=$(echo $f | cut -d/ -f1-2)
  # (the kernels' host tools are programs of their own: lib_core's Chan, not mini-9pi's)
  # (and mini-oberon a kernel of its own: its Files and its Display, not the others')
  case $f in kernels/oberon/*) root=kernels/oberon;; kernels/squeak/*) root=kernels/squeak;; kernels/tools/*) root=kernels/tools;; kernels/9pi/filesystems/user/*|kernels/9pi/devices/storage/user/*|kernels/9pi/buses/user/*) root=$(dirname $f);; esac
  # (mini-singularity's programs: each its own, with its Given, the contracts and lib/, as
  # its mkfile's PMLI; the contracts' Console before lib_core's)
  # (mini-singml: over mini-ml's parser and its Ast)
  case $f in
  $S/programs/*)
    root=$(dirname $f); g=$W/g_$(basename $root); m=$root/Main.app; [ -f $m ] || m=/dev/null
    [ -d $g ] || { mkdir -p $g; $SINGML -given -o $g $m > /dev/null; }
    incs[$root]="-I $g -I $W/contracts -I $S/lib -I $S/contracts";;
  $S/singml/*) root=$S/singml; incs[$root]="$(dirs $S/singml) $(dirs languages/ml)";;
  # (the playground's netcode: over lib_networking's Udp, shared's; Sim_net
  # draws its numbers from Lehmer)
  lib_playground/netcode/*) root=lib_playground/netcode; incs[$root]="-I lib_playground/netcode -I lib_playground/random";;
  # (the playground: its library before lib_core, whose commons/ has a Cmd of its own; a
  # platform's Playground_platform, the one without a window, for the games)
  # (and what stands on it that is no game: lib_gui, the playground's programs of apps/
  # and lib_gui/examples/, with the language and the kits they are linked with: games/mkgames's WITH;
  # mini-pim's window, and so all of apps/pim, browsers/html its HTML mail)
  games/*|apps/music/rebirth/*|lib_playground/*|lib_gui/*|editors/drscheme/*|apps/office/*|apps/page/*|apps/pim/*) root=games; incs[$root]="$(dirs apps/pim) -I browsers/html -I lib_gui/examples -I lib_gui/examples/gui4 -I apps/office/document -I apps/office/richtext -I apps/office/paint -I apps/office/draw -I apps/office/shapes -I apps/office/parts -I apps/office/file_menu -I apps/office/suite -I apps/office/sheet -I apps/office/formula -I apps/office -I lib_gui -I languages/scheme -I lib_playground/platforms/ppm -I lib_playground/platforms -I lib_playground -I lib_playground/core -I lib_playground/random -I lib_playground/layers -I lib_playground/apis -I lib_playground/ways $(dirs lib_audio) $(dirs lib_playground/ai) -I lib_playground/juice -I lib_playground/netcode -I games/shmup/kit -I games/fps/doom -I apps/music/rebirth -I lib_playground/physics -I lib_graphics/core -I lib_graphics/geometry -I lib_graphics/images -I lib_graphics/software -I lib_graphics";;
  # (mini-play: over lib_audio, and Lehmer under it; its window as mini-files')
  apps/files/*) root=apps/files; incs[$root]="-I apps/files $(dirs lib_mime) -I lib_gui -I lib_playground/platforms/ppm -I lib_playground/platforms -I lib_playground -I lib_playground/core -I lib_playground/random -I lib_playground/layers -I lib_graphics/core -I lib_graphics/geometry -I lib_graphics/images -I lib_graphics/software -I lib_graphics";;
  apps/maps/*) root=apps/maps; incs[$root]="-I apps/maps -I browsers/netscape -I lib_gui -I lib_playground/platforms/ppm -I lib_playground/platforms -I lib_playground -I lib_playground/core -I lib_playground/random -I lib_playground/layers -I lib_graphics/core -I lib_graphics/geometry -I lib_graphics/images -I lib_graphics/software -I lib_graphics";;
  apps/media/play/*) root=apps/media/play; incs[$root]="-I apps/media/play $(dirs lib_audio) -I lib_graphics/videos -I lib_playground/apis $(dirs lib_mime) -I lib_gui -I lib_playground/platforms/ppm -I lib_playground/platforms -I lib_playground -I lib_playground/core -I lib_playground/random -I lib_playground/layers -I lib_graphics/core -I lib_graphics/geometry -I lib_graphics/images -I lib_graphics/software -I lib_graphics";;
  apps/music/*) root=apps/music; incs[$root]="$(dirs apps/music) $(dirs lib_audio) -I lib_playground/random";;
  # (mini-tiger: over languages/dotnet's Writer)
  languages/tiger/*) root=languages/tiger; incs[$root]="$(dirs languages/tiger) -I languages/dotnet/assembly";;
  # (mini-turbopascal: a Tui program of lib_terminal's, over mini-pascal)
  editors/turbopascal/*) root=editors/turbopascal; incs[$root]="$(dirs editors/turbopascal) $(dirs lib_terminal) $(dirs languages/pascal) -I lib_playground/random";;
  # (mini-emacs: a Tui program of lib_terminal's too)
  editors/emacs/*) root=editors/emacs; incs[$root]="$(dirs editors/emacs) $(dirs lib_terminal) -I lib_playground/random $(dirs languages/ml/highlight) -I languages/ml -I _build/default/languages/ml $(dirs languages/c/highlight) $(dirs assembler/highlight) $(dirs languages/smalltalk/highlight) $(dirs languages/scheme/highlight) $(dirs languages/pascal/highlight) $(dirs languages/prolog/highlight)";;
  # (the tiny programs against lib_core, as tiny/mkfile; tiny-ml's prelude is a unit the
  # build makes, TinyMLPrelude.ml: dune's)
  # (tiny/ and TinyLibSystem/, the interfaces, then its unix/: tiny-shell's TinyLibSystem is the Unix one, TinyLibSystem/tinykernel/'s is tiny-ml's)
  # (not TinyLibCore/: tiny-ml's standard library, whose List would be lib_core's;
  # nor its host/, dune's copies of its Exit, Chan..., which would hide lib_core's)
  # (nor the directories of parts by short names, TinyML/ TinyC/ TinyOffice/ TinyBrowser/:
  # each program's own, below, as tiny/Buildfile's X_INCLUDES; TinyBrowser/'s Http
  # would be lib_networking's for tiny-machine-fetch; nor tiny-kernel's host/,
  # whose KRaw and Kcap would hide machine/'s, the kernel's)
  tiny/*) incs[$root]="-I tiny -I tiny/TinyLibSystem -I tiny/TinyLibSystem/unix $(dirs tiny | sed -E 's#-I [^ ]*tiny/(TinyLibCore(/host)?|TinyML|TinyC|TinyOffice|TinyBrowser|TinyKernel/host(/kcap)?) ##g') -I _build/default/tiny";;
  esac
  [ -z "${incs[$root]:-}" ] && incs[$root]=$(dirs $root)
  # (mini-9pi's checked/: OCaml's Kcap, not the kernel's, core/kcap/)
  [ $root = kernels ] && incs[$root]="$(echo "${incs[$root]}" | sed -E 's#-I [^ ]*kernels/9pi/checked ##g') -I $W"
  # (mini-usbd: with the kernel's lib_usb, which it shares)
  [ $root = kernels/9pi/buses/user/usbd ] && incs[$root]="$(dirs kernels/9pi/buses/user/usbd) $(dirs kernels/9pi/buses/lib_usb)"
  # (mini-doom, mini-quake and mini-virtuaracing: their modules in folders, each game's before
  # the games' and the others' (Bsp, View, Sound, Render twice); their tools too: mini-light,
  # mini-mkwad2)
  case $f in games/fps/doom/*|games/fps/quake/*|games/racing/virtua/*) root=$(echo $f | cut -d/ -f1-3); incs[$root]="$(dirs $root) ${incs[games]}";; esac
  # (mini-mkfs: with the kernel's lib_xv6fs)
  [ $root = kernels/tools ] && incs[$root]="$(dirs kernels/tools) $(dirs kernels/9pi/filesystems/lib_xv6fs)"
  # (mini-squeak: with Smalltalk, which is languages/smalltalk's; its Which is made by its mkfile)
  # (mini-pascal: with lib_terminal's Talk, and Lehmer under it; lib_terminal the same)
  # (the browser: Lehmer for Math.random, the playground for its shapes)
  [ $root = browsers ] && incs[$root]="$(dirs browsers) -I lib_playground -I lib_playground/core -I lib_playground/random -I lib_networking/http $(dirs lib_graphics)"
  # (mini-nm: the linker's objects and libraries)
  [ $root = debuggers ] && incs[$root]="$(dirs debuggers) $(dirs linker)"
  # (mini-dotnet: its JIT's encoders are the linker's)
  [ $root = languages/dotnet ] && incs[$root]="$(dirs languages/dotnet) $(dirs linker)"
  # (mini-datalog: over mini-prolog's terms and its reader)
  [ $root = languages/datalog ] && incs[$root]="$(dirs languages/datalog) $(dirs languages/prolog)"
  [ $root = languages/pascal ] && incs[$root]="$(dirs languages/pascal) -I lib_terminal -I lib_playground/random"
  # (lib_audio: Sfx draws its numbers from Lehmer)
  [ $root = lib_audio ] && incs[$root]="$(dirs lib_audio) -I lib_playground/random"
  [ $root = lib_terminal ] && incs[$root]="-I lib_terminal -I lib_terminal/hosts/tty -I lib_terminal/hosts -I lib_terminal/hosts/draw -I lib_playground/random $(dirs lib_graphics)"
  [ $root = kernels/squeak ] && { mkdir -p $W/squeak; echo 'let system = Squeak.Squeak let depth = 16' > $W/squeak/Which.ml; incs[$root]="$(dirs kernels/squeak) $(dirs languages/smalltalk) -I $W/squeak"; }
  [ $root = kernels/9pi/filesystems/user/dossrv ] && incs[$root]="$(dirs kernels/9pi/filesystems/user/dossrv) $(dirs kernels/9pi/filesystems/lib_fat)"
  # (lib_core/dotnet/: mini-ml -dotnet's runtime unit, whose externals
  # name .NET's members: compiled as -dotnet compiles it)
  # (a tiny/ program's -I's, its parts' directory: a part finds its own first;
  # user/office.ml and user/www.ml too, their module in that directory)
  own=
  case $f in
  tiny/TinyTroff.ml|tiny/user/office.ml) own="-I tiny/TinyOffice";;
  tiny/TinyMachine/hosts/unix/TinyMachineMain.ml|tiny/TinyMachine/peer/TinyMachinePeer.ml|tiny/TinyMachine/peer/TinyMachineFiles.ml|tiny/TinyMachine/hosts/mix/TinyMachineMix.ml|tiny/user/www.ml) own="-I tiny/TinyBrowser";;
  # (tiny-machine's JIT: mini-asm's parser and mini-ld's encoder, for
  # -jit-check, and lib_code/jit's Code_memory)
  tiny/TinyMachine/jit/arm32/*) own="-I assembler -I linker -I lib_executable -I lib_code/jit";;
  # (micro-cpu in tiny-machine: micro/'s Opcode; its Machine is the one
  # dune makes there, with tiny-machine's Word in it)
  tiny/TinyMachine/accel/*) own="-I micro/machine";;
  esac
  case $f in
  lib_core/dotnet/*) err=$($ML -dotnet -L lib_core -o $W/dotnet.dll $f 2>&1 >/dev/null | head -1);;
  *) err=$($ML -m 7 -o /dev/null ${incs[$root]} $own $shared $f 2>&1 >/dev/null | head -1);;
  esac
  [ -z "$err" ] && continue
  bad[$d]=$((${bad[$d]:-0} + 1))
  # the message without its file and line, its names and numbers out
  kind=$(echo "$err" | sed -E 's/^[^ ]*:[0-9]+: //; s/^[^ ]*: //' \
    | sed -E 's/(unbound (module|value|constructor|type|label)) .*/\1/; s/, [~a-zA-Z_.0-9]+:?( \.\( \))?:/:/; s/[0-9]+/N/g' | cut -c1-70)
  kinds[$kind]=$((${kinds[$kind]:-0} + 1))
  [ -n "$verbose" ] && echo "$f: $(echo "$err" | sed -E 's/^[^ ]*:([0-9]+): /\1: /' | cut -c1-140)"
done
for k in "${!kinds[@]}"; do printf "%5d  %s\n" ${kinds[$k]} "$k"; done | sort -rn
total=0; failed=0
for d in $(echo "${!all[@]}" | tr ' ' '\n' | sort); do
  printf "%-18s %4d files, %4d fail\n" $d ${all[$d]} ${bad[$d]:-0}
  total=$((total + ${all[$d]})); failed=$((failed + ${bad[$d]:-0}))
done
echo "$((total - failed)) of $total compile"
