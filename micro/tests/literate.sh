#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# u-IX's book and its sources are the same: each file that the book has
# (a chunk named as the file is, <<micro/kernel/Mem.ml>>=) is made again
# from the book, in an empty directory where syncweb has nothing to ask,
# and must be the one of micro/, marks included. A file with syncweb's
# marks that the book does not have fails too. When it fails, mk sync
# in micro/docs/literate/ makes the two the same, after its questions.
# It needs syncweb (SYNCWEB, when it is not in the PATH).
#   micro/tests/literate.sh
SYNCWEB=${SYNCWEB:-syncweb}
. "$(dirname "$0")/../host.sh"
work
command -v $SYNCWEB > /dev/null || { echo "FAIL  no syncweb"; exit 1; }
# copies: syncweb writes its cache beside the book
cp micro/docs/literate/uIX.nw micro/docs/literate/uIX_extra.nw $W
mkdir $W/made
sed -n 's/^<<\([^ ]*\.ml\)>>=.*/\1/p' $W/uIX.nw $W/uIX_extra.nw | sort -u > $W/book
status=0
for f in $(cat $W/book); do
  mkdir -p $W/made/$(dirname $f)
  (cd $W/made && $SYNCWEB -md5sum_in_auxfile -less_marks -lang ocaml \
     ../uIX.nw ../uIX_extra.nw $f) < /dev/null > $W/log 2>&1 ||
    { echo "FAIL  $f: syncweb"; head -5 $W/log; status=1; continue; }
  diff $f $W/made/$f > $W/diff ||
    { echo "FAIL  $f: not the book's (< the file, > the book)"
      head -10 $W/diff; status=1; }
done
for f in $(grep -rl --include='*.ml' '^(\*s: ' micro | sort); do
  grep -qx $f $W/book ||
    { echo "FAIL  $f: it has syncweb's marks and is not in the book"; status=1; }
done
[ $status = 0 ] && echo "ok    the book's sources: $(echo $(wc -l < $W/book)) files"
exit $status
