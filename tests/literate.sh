#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# A literate book of ix and its sources are the same: each file that the
# book has (a chunk named as the file is, <<micro/kernel/Mem.ml>>=) is
# made again from the book, in an empty directory where syncweb has
# nothing to ask, and must be the one of the repository, marks included.
# A file with syncweb's marks that the book does not have fails too.
# When it fails, mk sync in dir/docs/literate/ makes the two the same,
# after its questions. It needs syncweb (SYNCWEB, when it is not in the
# PATH).
#   tests/literate.sh dir book      (micro uIX, tiny tIX)
SYNCWEB=${SYNCWEB:-syncweb}
dir=$1 book=$2
cd "$(dirname "$0")/.."
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
command -v $SYNCWEB > /dev/null || { echo "FAIL  no syncweb"; exit 1; }
# copies: syncweb writes its cache beside the book
cp $dir/docs/literate/$book.nw $dir/docs/literate/${book}_extra.nw $W
mkdir $W/made
sed -n 's/^<<\([^ ]*\/[^ ]*\.[a-z]*\)>>=.*/\1/p' $W/$book.nw \
  $W/${book}_extra.nw | sort -u > $W/book
status=0
for f in $(cat $W/book); do
  mkdir -p $W/made/$(dirname $f)
  (cd $W/made && $SYNCWEB -md5sum_in_auxfile -less_marks -lang ocaml \
     ../$book.nw ../${book}_extra.nw $f) < /dev/null > $W/log 2>&1 ||
    { echo "FAIL  $f: syncweb"; head -5 $W/log; status=1; continue; }
  diff $f $W/made/$f > $W/diff ||
    { echo "FAIL  $f: not the book's (< the file, > the book)"
      head -10 $W/diff; status=1; }
done
for f in $(grep -rl --include='*.ml' --include='*.mli' '^(\*s: ' $dir | sort); do
  grep -qx $f $W/book ||
    { echo "FAIL  $f: it has syncweb's marks and is not in the book"; status=1; }
done
[ $status = 0 ] && echo "ok    the sources of $book.nw: $(echo $(wc -l < $W/book)) files"
exit $status
