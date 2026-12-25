#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The tests of KNetwork.ml (plan_tiny_network.md):
# 1. on the host, with no machine: KNetwork_tests/Host.ml, its laws
#    a line each (addresses, the checksum on known values, a packet
#    read, damaged, cut; an echo asked, answered, heard; IL: its
#    header, a conversation's packets with nothing lost and with one
#    lost, a port nobody listens on, nobody there; and two machines
#    over a wire that loses 0, 2, 10, 30 and 50 packets in a hundred,
#    by five seeds: every message once and in order, all of them up to
#    10, as many as arrived before one end gave up beyond; UDP: a
#    datagram kept by whom it is for, not when damaged, a DNS query's
#    name and the peer's answer), against host.expected; RECORD=1
#    records it;
# 2. a ping's two packets, IL's conversation and a DNS query and its
#    answer as a capture, read by tcpdump when there is one: code that
#    is not ours says whether IP's checksums are right, the echo's and
#    UDP's (it has no word on IL's: "ip-proto-40"), and reads the DNS
#    messages;
# 3. on tiny-machine, in tiny-kernel (tiny-ml's build of the same
#    file): ping and get answered by tiny-machine's end of the wire
#    (-net tests/www), a packet lost (-net-lose), the packets as
#    -net-trace says them; that is tiny/TinyKernel's make check, not
#    run here;
# 4. tiny-kernel's network and this machine's programs (below).
# usage: KNetwork_test.sh

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
HOST=${HOST:-$ROOT/_build/default/tiny/tests/KNetwork_tests/Host.exe}
E=$ROOT/tiny/tests/KNetwork_tests/host.expected
W=$(mktemp -d)
trap 'rm -rf $W' EXIT
failures=0
fail() { echo "FAIL $1"; failures=$((failures + 1)); }

$HOST $W/ping.pcap > $W/host.out 2>&1 || fail "host: the run"
[ -n "${RECORD:-}" ] && cp $W/host.out $E
if grep -q '^FAIL' $W/host.out; then fail "host: $(grep -c '^FAIL' $W/host.out) laws"; grep '^FAIL' $W/host.out; fi
if cmp -s $W/host.out $E; then echo "ok host: $(grep -c '^ok' $W/host.out) laws, its lines"; else fail "host: its lines"; diff $E $W/host.out | head -10; fi

if command -v tcpdump > /dev/null; then
  tcpdump -vvnr $W/ping.pcap > $W/tcpdump.out 2>&1
  if [ "$(grep -c 'ICMP echo' $W/tcpdump.out)" = 2 ] && ! grep -qi 'bad\|wrong\|truncated' $W/tcpdump.out &&
     [ "$(grep -c 'udp sum ok' $W/tcpdump.out)" = 2 ] && grep -q 'A? example.com. 1/0/0 example.com. A 10.0.0.1' $W/tcpdump.out; then
    echo "ok tcpdump: a question, an answer, $(grep -c 'ip-proto-40' $W/tcpdump.out) packets of IL's and a DNS query and its answer, no checksum called bad"
  else fail "tcpdump: $(cat $W/tcpdump.out)"; fi
else echo "-- tcpdump: not here, not checked"; fi

# 4. On Linux (KNetwork_tests/linux.py says what): tiny-kernel's get
#    reaching a web server of this machine through tiny-machine
#    -net-out, and its httpd read through -net-forward; when
#    tiny-kernel's image is built (make -C tiny images) and Python
#    is there. No Internet, no root.
# (IMAGE and DISK: others, as make test's own: the sessions rebuild
# these; the disk, the system's, used on a copy)
IMAGE=${IMAGE:-$ROOT/tiny/_make/boot.img}
DISK=${DISK:-$ROOT/tiny/_make/disk.img}
MACHINE=${MACHINE:-$ROOT/_build/default/tiny/TinyMachine/hosts/unix/TinyMachineMain.exe}
if [ -f $IMAGE ] && [ -f $DISK ] && [ -x $MACHINE ] && command -v python3 > /dev/null; then
  cp $DISK $W/disk.img; truncate -s 64M $W/disk.img
  if timeout 200 python3 $ROOT/tiny/tests/KNetwork_tests/linux.py $MACHINE $IMAGE $W/disk.img $ROOT/tiny/tests/www > $W/linux.out 2>&1; then
    echo "ok linux: $(grep -c '^ok' $W/linux.out) checks (out, in, the capture)"
  else fail "linux"; grep -v '^ok' $W/linux.out | head -10; fi
else echo "-- linux: no image of tiny-kernel's (make -C tiny images), or no python3: not run"; fi

echo "KNetwork_test: $failures failures"
exit $((failures > 0))
