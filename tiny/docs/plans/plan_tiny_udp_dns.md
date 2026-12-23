# Plan: UDP and names by DNS in t-IX (2026-12-16)

The author (2026-12-16), while u-IX got UDP and DNS
(`micro/docs/plans/done/plan_micro_ix.md`, "Names and threads"): "Wonder
also if t-IX kernel was implementing also UDP and DNS lookup", then
"yes write the plan, DNS/UDP first, and maybe add it also to
tiny-kernel". And, once it was done: "I don't think improvements to
t-IX like UDP should be written in the plan_micro_ix.md; this is not
u-IX related", so this plan holds t-IX's part.

## Where things stood

A name was asked over IL: `runtime/c/net.c`'s `reach` dialed
10.0.0.1:53 and wrote the name, and `TinyMachinePeer` answered the
address as text. `KNetwork` knew IP, ICMP and IL, and no UDP.
`plan_tiny_network.md` (in `done/`) left UDP and DNS to m-IX, which
has them (`Udp`, 56 lines, and DNS in `lib_networking/`).

## The design

t-IX stays self-contained: nothing is shared with u-IX's code.

- `KNetwork`: UDP's packets, made and read, and a connected datagram
  descriptor: Plan 9's way, where a UDP connection is dialed like any
  other, each write sends a datagram to the dialed port and each read
  returns one. A system call to dial it, or `dial`'s kind (to settle
  when writing it, by what `KCalls` makes shorter). About 60 lines.
- `TinyMachinePeer`: answers DNS on UDP port 53, as u-IX's peer
  does; the IL port 53 goes. About 40 lines.
- `runtime/c/net.c`'s `reach`: a query sent on a UDP descriptor, the
  answer read (about 40 lines of C), and `TinyLibSystem`'s ML side if
  an ML program dials by name.
- micro-machine on t-IX (`micro/machine/tix/MicroMachineTix.ml`)
  asks names with it, instead of tiny-machine's IL port 53.
- tiny/ must build with mini-ml and tiny-ml (no optional arguments,
  no or-patterns with variables), and `.depend` gets the new unit's
  lines.

Test: `tiny/tests/` runs `get` with a name, tiny-machine answering
from its kept pages; `-net-trace` shows the UDP exchange. `make
self-quick-tix` and `make check` too, since the kernel changes.

## Status

**Done (2026-12-16, 23cb8cc03):** `KNetwork` reads and makes UDP's
packets (`udp_packet`, `udp_read`) and keeps the datagrams that come
in the stack (`ns_datagrams`), as u-IX's `Tcp.stack` does. A program
dials UDP with Plan 9's dial string, `dial("udp!10.0.0.1", 53)`: no
new system call. The descriptor is the echo's `Link`, which gets the
port (0 for the echo); its port on this side is 16384 plus its number,
and the scheduler hands each datagram to the link of its ports.
`TinyMachinePeer` answers a DNS query on port 53 with `-net-out`'s
resolver, and on a wire alone gives every name 10.0.0.1, as
micro-machine's `-net dir` does; the IL port 53 is gone. `reach()`
(`runtime/c/net.c`) asks by DNS, again each second, three times, with
`ready()`; micro-machine on t-IX asks with u-IX's `Dns` over the same
UDP, and its own "every name 10.0.0.1" went, tiny-machine giving it.
About 60 lines in the kernel, 50 in the peer, 80 of C.

Tests: `KNetwork_tests/Host.ml` has six laws more (a datagram kept,
not when damaged or for another, kept with no checksum; a query's
name; the answer; no such name), and tcpdump reads their query and
answer with their UDP checksums right; tiny-kernel's `get` session
ends with `get hello.txt example.com`; micro's `tests/tiny.sh` runs
`Get.ml`, which asks by DNS through both stacks. The Linux test of
`-net-out` (`linux.py`, which runs on the Mac too) still resolves
`localhost` and fails `no-such-name.invalid`. `make self-quick-tix`
is the host's.

The kernel's sessions passed but three: `bigmem` (out of memory),
which failed the same with main's kernel, after tiny-ml's 6506b3062 of
the same day ("big strings out of the copied heap"); `tracedebug` and
`examples`, whose ML stack frames differ, which tiny-ml's inlining of
the same day changes.

## Later: threads in t-IX

The author (2026-12-16): "at this point if we add threads to u-ix,
maybe we should add it to t-ix too?" t-IX has preemptive processes,
pipes and `ready` already, so it has concurrency between programs,
not inside one. Two ways: a library's threads and channels in
TinyLibSystem, the stacks switched in the runtime as u-IX's are (the
kernel unchanged); or the kernel's own threads, processes that share
one address space (Plan 9's rfork), which touches the scheduler and
the memory. Proposed: decided once u-IX's threads and channels are
done (plan_micro_ix.md), with them as the measure of the first way's
cost.

Decided (2026-12-17): not in t-IX, unless a program shows the need.
u-IX's threads (150 lines, without channels) are what its missing
processes would have been. t-IX has processes, and inside a program
one loop over `ready` (TinyWindows.mli, TinyLibSystem.mli), where rio
has a thread per window; its window system, browser and network tools
are each such a loop, so threads would be a second way to do the same
thing. The author asked whether threads are "in the tiny spirit"; the
comparison of the three sizes is in `docs/mini_vs_tiny_vs_micro.md`,
"Doing several things at once".
