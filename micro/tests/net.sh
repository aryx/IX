#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The tests of micro/net/ (plan_micro_ix.md, "The network", step 1),
# with no machine of u-IX's and no host's end: tests/net/Laws.ml, two
# stacks over a wire in memory,
# 1. run by OCaml: its laws, a line each, against net/laws.expected
#    (RECORD=1 records it);
# 2. compiled by micro-ml and run by micro-machine: the same lines and
#    the same packets as OCaml's, with the machine's ints of 30 bits;
# 3. compiled by tiny-ml (not run): the files stay in its language;
# 4. its packets (a ping, a conversation, a DNS query and its answer)
#    as a capture that tcpdump reads, when there is one: code that is
#    not ours says whether the checksums are right, and reads the DNS
#    messages;
# 5. u-IX booted on the console, the shell's lines of net/lines typed
#    (ping, get), micro-machine the other end of the wire with -net
#    net/www (pages kept, no Internet): the answers against
#    net/session.expected (RECORD=1 records it too);
# 6. net/Get.ml, a program alone with -net, against net/get.expected,
#    which tiny.sh compares t-IX's run with.
# It reads a build: micro-ml and micro-machine.
# usage: micro/tests/net.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=$ROOT/micro/tests/net
E=$T/laws.expected
ML=${ML:-$ROOT/_build/default/micro/compiler/unix/MicroML.exe}
MM=${MM:-$ROOT/_build/default/micro/machine/unix/MicroMachine.exe}
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
fails=0
fail() { echo "FAIL  $1"; fails=$((fails + 1)); }
FILES="$ROOT/micro/net/Ip.ml $ROOT/micro/net/Tcp.ml $ROOT/micro/net/Udp.ml $ROOT/micro/net/Dns.ml $T/Laws.ml"

cp $FILES $T/Pcap.ml $W/
(cd $W && ocamlfind ocamlopt -o laws Ip.ml Tcp.ml Udp.ml Dns.ml Laws.ml &&
   ocamlfind ocamlopt -o pcap Pcap.ml) > $W/build.out 2>&1 ||
  { cat $W/build.out; fail "OCaml: the build"; }
$W/laws > $W/ocaml.out 2>&1 || fail "OCaml: the run"
grep -v '^packet' $W/ocaml.out > $W/laws.out
[ -n "${RECORD:-}" ] && cp $W/laws.out $E
if grep -q '^FAIL' $W/laws.out; then fail "OCaml: $(grep -c '^FAIL' $W/laws.out) laws"; grep '^FAIL' $W/laws.out; fi
if cmp -s $W/laws.out $E; then echo "ok    OCaml: $(grep -c '^ok' $W/laws.out) laws, their lines"
else fail "OCaml: their lines"; diff $E $W/laws.out | head -10; fi

if $ML -L $ROOT/micro/lib -L $ROOT/micro/kernel -o $W/laws.img $FILES &&
   timeout 120 $MM $W/laws.img > $W/micro.out 2>&1 &&
   cmp -s $W/ocaml.out $W/micro.out; then
  echo "ok    micro-ml and micro-machine: OCaml's lines and packets"
else fail "micro-machine"; diff $W/ocaml.out $W/micro.out | head -10; fi

if (ROOT=$ROOT; . $ROOT/tiny/tests/link.sh; TML=$ROOT/bin/tiny-ml ml_lib $W/lib > /dev/null &&
    $ROOT/bin/tiny-ml -L $W/lib -o $W/laws.o $FILES); then
  echo "ok    tiny-ml: the files compiled"
else fail "tiny-ml"; fi

if command -v tcpdump > /dev/null; then
  $W/pcap $W/cap.pcap < $W/ocaml.out
  tcpdump -vvnr $W/cap.pcap > $W/tcpdump.out 2>&1
  n=$(grep -c 'cksum .* (correct)' $W/tcpdump.out)
  if [ "$(grep -c 'ICMP echo' $W/tcpdump.out)" = 2 ] && [ $n -gt 10 ] &&
     [ "$(grep -c 'udp sum ok' $W/tcpdump.out)" = 2 ] &&
     grep -q 'A? en.wikipedia.org' $W/tcpdump.out &&
     grep -q 'CNAME dyna.wikimedia.org., dyna.wikimedia.org. A 198.35.26.96' $W/tcpdump.out &&
     ! grep -qi 'incorrect\|bad\|truncated' $W/tcpdump.out; then
    echo "ok    tcpdump: a ping and its echo, $n segments of TCP, a DNS query and its answer, every checksum correct"
  else fail "tcpdump"; cat $W/tcpdump.out | head -20; fi
else echo "--    tcpdump: not here, not checked"; fi
(cd $ROOT && . micro/host.sh && boot_image $W/boot.img) || fail "the boot image"
init=$(cd $ROOT && . micro/host.sh && system Console)
(cd $ROOT && . micro/host.sh && { files $init $SYSTEM_FILES; list init $init; echo; cat $T/lines; }) > $W/input
(cd $ROOT && timeout 300 $MM -m 64 -d $W/disk -net $T/www $W/boot.img) < $W/input > $W/session 2>&1
[ -n "${RECORD:-}" ] && cp $W/session $T/session.expected
if cmp -s $W/session $T/session.expected; then
  echo "ok    u-IX's shell with -net: $(wc -l < $T/lines | tr -d ' ') lines typed, the answers recorded"
else fail "u-IX's shell with -net"; diff $T/session.expected $W/session | head -20; fi
# a program alone, which tiny.sh runs on t-IX too, its output the same
$ML -L $ROOT/micro/lib -L $ROOT/micro/kernel -L $ROOT/micro/net -o $W/get.img \
  $T/Get.ml && $MM -net $T/www $W/get.img > $W/get.out 2>&1
if cmp -s $W/get.out $T/get.expected; then
  echo "ok    a program's pages with -net (tests/net/Get.ml), as on t-IX"
else fail "Get.ml"; diff $T/get.expected $W/get.out | head -10; fi
[ $fails = 0 ]
