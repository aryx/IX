#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# t-IX and u-IX alone: tiny/ and micro/ copied to a directory of their
# own with ix's dune-project and nothing else of ix but what BORROWED
# names, then built there by OCaml and dune (stage 0) and by their own
# tools (stage 1: tiny/'s programs by tiny-build, micro/'s boot image).
# It fails when tiny/ or micro/ come to use more of ix, a library of
# m-IX's or a file at the top, which would keep them from being a
# repository of their own. micro/ comes with tiny/: its stage 1 is
# built by t-IX's tools (micro/Buildfile's T).
#
# The ties left, each on purpose:
#  - lib_core/parallel: tiny-machine's cores (Parallel), by domains or
#    not depending on the compiler, as m-IX's programs have them;
#  - ix's mini-ml on the PATH: dune's preprocessor (mini-ml -pp) of
#    type t = [%mli] and [%s], which tiny-ml does inside itself only;
#  - tiny/tests/TinyLibRegex_tests, left out: a differential test of
#    TinyLibRegex against m-IX's Regex.
# tiny-machine-fetch and Mkfont, m-IX's programs in tiny/ (lib_networking's
# TLS, lib_graphics' fonts), are not built in dune's profile alone, this
# script's: tiny-machine runs without pictures and Internet, and the
# fonts are kept ones.
#
# Usage: standalone.sh [dir]   (default: a temporary directory, removed)

top=$(cd "$(dirname "$0")/.." && pwd)
BORROWED="lib_core/parallel"
LEFT_OUT="tiny/tests/TinyLibRegex_tests"

if [ -n "$1" ]; then
  W=$1; mkdir -p "$W"
else
  W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fi
# (the sources, files git knows or would know, a new one too, not what
# a build made beside them, tiny-build's .o: ../.gitignore's; a tree
# without its .git asked through an empty one, as tiny/Makefile's
# SOURCES)
sources() {
  if git rev-parse --git-dir > /dev/null 2>&1; then
    git ls-files -co --exclude-standard -- "$@"; git ls-files -d -- "$@"
  else
    local g; g=$(mktemp -d) && git init -q "$g" &&
      GIT_DIR=$g/.git GIT_WORK_TREE=$(pwd) \
        git ls-files -o --exclude-standard -- "$@"
    rm -rf "$g"
  fi | LC_ALL=C sort | uniq -u
}
(cd "$top" && sources tiny micro $BORROWED | grep -v "^$LEFT_OUT/" |
  tar -cf - -T -) | tar -C "$W" -xf - || exit 1
cp "$top/dune-project" "$W" || exit 1
# (the top's dune file, the part for tiny/ and micro/: dune not to go
# into bin, ix's mini-ml's host/, and js_of_ocaml's warning off, as ix's
# dune file says why)
cat > "$W/dune" <<'END'
(dirs :standard \ bin host)
(env (_ (js_of_ocaml (flags (:standard -w no-integer-overflow)))))
END
# (bin, as ix's: the tools' links, which tiny/Makefile and
# micro/Makefile run by ../bin)
ln -sfn _build/install/default/bin "$W/bin"
mkdir -p "$W/host"
ln -sf "$top/bin/mini-ml" "$W/host/mini-ml"
export PATH=$W/host:$PATH DUNE_PROFILE=alone

cd "$W" || exit 1
built() {
  "$@" > "$W/out.log" 2>&1 ||
    { echo "$* failed:"; tail -20 "$W/out.log"; exit 1; }
}
built dune build
built make -C tiny
built make -C micro
echo "tiny/ and micro/ built alone in $W"
