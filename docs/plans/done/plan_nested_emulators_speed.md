# Plan: emulators inside emulators fast enough, u-IX under t-IX under m-IX (`machine/raspberry/`, `tiny/TinyMachine/`, `micro/machine/`, `kernels/9pi/`, `lib_code/`)

The author (2026-12-20): "right now we can't really run u-ix and t-ix,
and it's also very slow to run t-ix under m-ix (qemu or mini-qemu).
mini-qemu seems 10x slower than qemu, so maybe we can improve mini-qemu
by applying similar "JIT" tech used in qemu? to get at least a 5x
speedup in mini-qemu hopefully, and maybe later we can do the same for
tiny-machine, and later micro-machine, so maybe those speedup compound
and we can hope to run u-IX under t-IX running itself under m-IX?".
Then: "I'm asking for a holistic approach, to speedup mini-qemu,
tiny-machine, and micro-machine, so that one can hope to run u-ix under
t-ix under m-ix; any strategy to significantly speedup the current
state is worth exploring! including radically new approach and
cross-layer approaches (and hopefully this can also help when for the
web target which use jsoo on the emulator code)". And, of this plan:
"I like this plan".

The levels, from `tiny/docs/plans/done/plan_tiny_under_mini.md`:

    Linux or macOS
      mini-qemu (machine/raspberry/), a Raspberry Pi in OCaml
        mini-9pi (kernels/9pi/), m-IX's Plan 9 kernel
          tiny-machine, built by mini-ml for Plan 9
            tiny-kernel, t-IX
              micro-machine, built by tiny-ml
                u-IX

This plan is about the speed of all of it together. The existing plans
keep their own parts: `plan_mini_qemu_speed.md` (mini-qemu and
mini-9pi with rio and games), `tiny/docs/plans/done/plan_tiny_under_mini.md`
(t-IX under m-IX working at all) and
`micro/docs/plans/done/plan_micro_under_tiny.md` (u-IX under t-IX).

How the levels run today, and which optimization is in which build:
[notes_nested_emulators.md](../../notes/notes_nested_emulators.md).

**Status: done** (2026-12-22; the author: "I think we reach diminishing
return", then yes to moving it to done/), and this file kept as its
record. u-IX runs under t-IX under m-IX, at the console and in rio
(the author, 2026-12-21: "I was able to run u-ix -window inside t-ix
-window inside m-ix running under qemu ... I was able to middle click
on 1+2 and get the result"). Done: step 1's idle (tiny-kernel tickless
when idle, tiny-machine's window loop skipping sleeps), step 2
(tiny-machine's ARM32 JIT, also inside m-IX on any host, the Mac's
QEMU included), step 3 (micro-machine run by tiny-machine, `microcpu`)
and step 5's `/dev/tinycpu` (mini-qemu runs tiny-cpu; t-ix typed to
ls's answer 334 s to 105 s with the disks' reads below). The Status
below has the measures; the note above is the map. Left, for plans of
their own if they are wanted:
- step 4, the JavaScript back end for the pages (t-ix.html also does
  not link `microcpu`'s MicroCPU yet, a cheap step);
- step 7, the boots' snapshot;
- mini-9pi with tiny-machine-jit on the real Pi 1 (the Pi 2's is
  done: the author, 2026-12-22, "I also managed to run t-ix -window
  and then u-ix -window on the Pi2!! It is very slow, but still it
  works!");
- under mini-qemu, the rest is mini-9pi's own (71%): the card's
  reads, its collector, the divisions of lib_core's Hashtbl (a mod of
  its odd sizes, ocaml-light's 2n+1);
- mini-ml -depend gives a unit's line on another directory's summary
  only for its constants, not its codes (CLI.depend): a function
  added before others in lib_core breaks the link of programs not
  compiled again (Unix.read_bigarray is at the end of Unix.ml for it).

## The problem: the costs multiply

Each level interprets the one above it, so the cost of one u-IX
instruction is the product of three costs:

| level | runs | the cost of one of its instructions | from |
|---|---|---|---|
| mini-qemu | ARM on the host | about 150 host cycles: 14.7 million instructions a second (QEMU: about 80 million) | measured 2026-12-20, below |
| tiny-machine, built by mini-ml | tiny-cpu on ARM | about 410 to 450 ARM instructions | `plan_tiny_under_mini.md`, step 0 and D4 |
| micro-machine, built by tiny-ml | u-IX on tiny-cpu | about 390 tiny-cpu instructions (852 million for 2.19 million steps) | `plan_micro_under_tiny.md` |

That is about 26 million host cycles for one u-IX instruction: **u-IX
runs about 85 instructions a second** on the Linux machine (Ampere
Altra, 2.2 GHz). Making each emulator a few times faster does not
change that picture. What does is to bring the cost of some levels from
hundreds down to a few, and there are two ways to do that: translating
each level's code (a JIT at each level), and letting a lower level run
an upper level's CPU itself (cross-layer).

## What was measured (2026-12-20)

On the Linux machine, mini-qemu built by `dune build --profile release`
in a build directory of its own. The commands are in the appendix.

| what runs | result |
|---|---|
| mini-qemu: mini-9pi (`kernel-pi1-ix.img`, `card.img`) booted to rc's prompt, by `Boot_bench` | 192 million instructions in 13.1 s: 14.7 million a second, about 150 host cycles each. `ls /bin \| wc` after it: 14.6 million a second |
| QEMU's `raspi1ap`: the same kernel, card and command, by `session.py` | 3.0 s of wall time and 2.2 s of CPU, where mini-qemu takes 14.5 s of CPU: 6.5 times more |
| QEMU, CPU-bound: tiny-kernel booting in tiny-machine on mini-9pi (87 to 94 s, commit 6036ca2d) | tiny-kernel's boot is about 16.7 million tiny-cpu instructions (counted natively with tiny-machine's `-prof`, the idle wait included). At 450 ARM instructions each, that is 7 to 8 thousand million ARM instructions: QEMU runs about 80 million a second, 5.5 times mini-qemu |

So mini-qemu is 5 to 6.5 times slower than QEMU on these workloads,
not quite 10. tiny-kernel's boot under mini-qemu was not run; by these
numbers it takes 8 to 9 minutes.

No host profile of mini-qemu could be taken on this machine: callgrind
crashes on the OCaml 5.5 arm64 binary (a jump to an address with its
top bits set), and perf is not allowed (`perf_event_paranoid` is 2).
Read from the code instead (`Board.turn`), each guest instruction pays
for a test of the profiler's switch, two calls to the interrupt
controller (`Intc.fiq`, `Intc.irq`), the decode cache's lookup, a
`try`, the match of `Arm32_fast.execute`, two masked stores (`r15` and
`next`), and a call of the MMU's closure (`st.translate`) for each
memory access.

Two other findings:

- **An idle t-IX keeps m-IX busy.** The loop of
  `tiny/TinyMachine/mix/TinyMachineMix.ml` (as of 6036ca2d) calls
  `TinyMachineDevices.ticks` again and again. When the core sleeps
  after a `wfi`, `ticks` only moves the time forward
  (`TinyMachineDevices.ml`, `ticks`), and nothing waits on mini-9pi. So
  an idle tiny-kernel takes all of mini-9pi's processor, and so all of
  mini-qemu's, and each key typed competes with that loop. Its time is
  also counted in instructions, without the pacing that the Unix front
  end has, so t-IX's clock does not follow the real one.
  micro-machine on t-IX does sleep (`MicroMachineTix.ml`, `wait`).
- **mini-qemu cannot save and resume a board**, where micro-machine
  already has `-save` and `-resume`.

## The ways, from the most radical

### 1. A lower emulator runs an upper level's CPU itself (cross-layer)

All three machines are ix's own OCaml, so mini-qemu can link
`TinyMachineCPU` and run tiny-cpu's instructions at the host's speed.
This is how Linux's KVM works, one level down:

    tiny-machine (on mini-9pi)                    mini-qemu
      registers --> /dev/tinycpu: run ---------->  TinyMachineCPU, natively,
                                                   on tiny-machine's memory
      a device's access, a trap, <--- the exit ---  until an event or N
      N instructions: its own                       instructions
      devices' code, as now

- mini-9pi gets a device, say `/dev/tinycpu`. tiny-machine on Plan 9
  writes its registers there and asks it to run, as a program calls
  `ioctl(KVM_RUN)`. The device asks mini-qemu (a device of the board's)
  to run tiny-cpu natively, until an access to a device, a trap, or a
  batch of N instructions; then it returns, and tiny-machine's own
  devices' code does the rest, as now.
- To make the memory easy for mini-qemu to reach, tiny-machine's 256 MB
  come from a segment that is contiguous in physical memory (Plan 9
  already has physical segments).
- The same can be done one level up: tiny-kernel gets a device that
  hands micro-machine's steps to tiny-machine, which hands them down to
  mini-qemu.

What it gives: with one level, t-IX at the speed of the host's
tiny-machine (about 21 million instructions a second on the Linux
machine), so u-IX at about 50,000 a second. With both levels, u-IX
close to the host's micro-machine, 127 million a second.

The runs stay deterministic, with the same instruction counts, so the
delegated path can be checked against the interpreted one, as
`JIT_CHECK` checks the page's JIT. It works in the web page too, since
the page's mini-qemu can link `TinyMachineCPU`.

The catch: only mini-qemu has the device. QEMU and a real Pi do not,
and keep interpreting. That is close to the "cheats" the author would
rather avoid (`plan_mini_qemu_speed.md`: "ideally we do optimizations
that benefit across all targets"), but it is the general mechanism of
real nested virtualization (IBM's Turtles project, OSDI 2010, runs a
nested guest on the lowest hypervisor), and the device would be a small
lesson on KVM. About 300 to 500 lines over the three levels.

### 2. A JIT at each level, from one shared framework

Three JITs written apart would be three times the code. One framework
in `lib_code/`, as QEMU's TCG, keeps it N + M instead of N times M:
each guest's front end translates its blocks into a small common
intermediate code, and each host's back end makes that code runnable.

Where the code goes. The author: "ideally this new JIT code can be in a
separate dir each time, so the regular code path is still clear and
this is used as an optional opti one can run". So:

- each machine's JIT is a directory of its own, beside its interpreter:
  `machine/raspberry/jit/` (and `machine/raspberry/web/jit/` as now),
  `tiny/TinyMachine/jit/`, `micro/machine/jit/`; the shared front ends'
  common code and the back ends in `lib_code/jit/`;
- the interpreter is untouched and stays the regular path, the one to
  read first. It only offers a hook, as `Board.blocks` does today for
  the page's JIT;
- the JIT is an option one turns on (`-jit`, as mini-dotnet's), off by
  default where it is not yet trusted, and a check runs each block's
  first run again by the interpreter and compares (`JIT_CHECK`). A
  build without the directory is the interpreter alone.

The same holds for 1's device: mini-qemu's part in a directory of its
own (`machine/raspberry/accel/`), tiny-machine's use of it a front end's
option.

| guest's front end | for |
|---|---|
| ARM32 | mini-qemu; `machine/raspberry/web/jit/Jit.ml` already does it for the page, as JavaScript text |
| tiny-cpu | tiny-machine. No flags, RISC-V-like: the easiest front end in ix |
| micro-machine's code | micro-machine. A stack machine of about 60 opcodes, also small |

| host's back end | where | how the code gets to run |
|---|---|---|
| OCaml closures | everywhere: dune, mini-ml, CI's x86, js_of_ocaml | nothing needed |
| JavaScript text | the web page | `Function`, as `Jit.ml` does now |
| arm64 code | the Mac and the Linux machine | mini-ml's build: memfd, as mini-dotnet's `Code_memory`; dune's build: a small C stub (`mmap`; on macOS `MAP_JIT`, `pthread_jit_write_protect_np`, `sys_icache_invalidate`) |
| ARM32 code | mini-9pi | `segattach` and `segflush`, as mini-dotnet's JIT does there |
| tiny-cpu code | t-IX | missing: tiny-ml needs a call of code at an address. tiny-machine's decode cache keys on the instruction's word, so code written at run time is safe |

What each level would cost after its JIT:

- mini-qemu: about QEMU's speed (5 times) with arm64 code; only 2 to 3
  times with closures, which still help CI and the page. ARM32 maps
  well onto arm64: the same NZCV flags and carry convention, shifted
  registers as operands, a condition as a branch or `csel`. The guest's
  registers live in the host's inside a block, and the TLB's fast path
  is inline (as `Jit.ml`'s `TR` and `L32` are in JavaScript).
- tiny-machine: about 8 to 10 ARM instructions a tiny-cpu one, where
  450: some 50 times.
- micro-machine: about 10 to 20 tiny-cpu instructions a u-IX one,
  where 390: some 25 times.

The levels help each other: a JIT above makes straight code, which the
JIT below translates best, where an interpreter, with an indirect jump
at each of its instructions, is its worst case (`Jit.ml`'s blocks end
at every `bx` and `pop {pc}`). So the lower JIT also needs a fast cache
for indirect jumps, as QEMU's.

The web gains most directly: a tiny-cpu to JavaScript back end speeds
up t-ix.html, now about 9 million instructions a second under node.
The page's ARM JIT gave 4 times; several times is to expect here too.

About 4,000 to 5,000 lines in all, of which only the closures' back end
runs everywhere. `tiny/docs/plans/done/plan_tiny_self_speed.md` records
a JIT for tiny-machine as "not in t-IX's spirit": in the shared
framework, outside t-IX's own code, that may no longer hold. It is the
author's decision (below).

### 3. Better compilers, for every program

- mini-ml: locals in registers, not in stack slots (step 0 of
  `plan_tiny_under_mini.md` found every ref and value in one), and
  Int32s unboxed (since D4, the registers' Int32s cost tiny-machine 9
  to 12%). Some 2 to 3 times for tiny-machine, and every m-IX program
  gains.
- tiny-ml: the same registers, and the word read as one load, which
  `plan_micro_under_tiny.md` estimates at about 50 tiny-cpu instructions
  a u-IX one.

General, but they do not help what js_of_ocaml builds.

### 4. Each interpreter's inner loop reshaped

- mini-qemu: the interrupt controller asked when a device changes, a
  flag in between, not at each instruction; no stores of `r15` and
  `next` at each instruction; the memory's path without the MMU's
  closure, once a profile says it costs.
- tiny-machine: `ticks` costs 85 ARM instructions a tiny-cpu one and
  the access's window 51 (step 0). A tight loop over a batch and a fast
  path for memory would take most of that away.

1.3 to 2 times each, and the page gains too.

### 5. The boots skipped

Every level is deterministic, so a snapshot of mini-qemu's board taken
once all the levels has booted (mini-9pi, then t-IX, then u-IX
resumed) starts each later demonstration or test in seconds. mini-qemu
needs to save and resume its board: its RAM, its cores and its
devices.

### 6. Idle time and screens down to the bottom

- tiny-machine on Plan 9 sleeps while its core sleeps after a `wfi`,
  until its next timer or a key, and paces its clock (the finding
  above).
- A screen is copied at each level: u-IX's to t-IX's window, to
  tiny-machine's frame buffer, to `/dev/draw`, to memdraw, to
  mini-qemu's frame buffer, to SDL. The rows that changed, passed at
  each step, keep each copy small.

## What the combinations would give

The Linux machine; the phrase is `1 + 2` at u-IX's console (0.44
million u-IX instructions), the click opens Help.md (23 million).
Estimates from the levels' costs above, not measured:

| what is done | u-IX instructions a second | the phrase | the click |
|---|---:|---:|---:|
| today | 85 | 1.4 h | 3 days |
| 3 and 4 only: the compilers and the loops | about 2,000 | about 4 min | about 3 h |
| 2: arm64 code in mini-qemu and a JIT in tiny-machine | about 20,000 | about 20 s | about 20 min |
| 2: the three JITs | about 500,000 | under 1 s | about 1 min |
| 1: mini-qemu runs tiny-cpu | about 50,000 | about 8 s | about 7 min |
| 1: at both levels | millions | at once | seconds |

The second row is why the compilers and the loops alone are not
enough for u-IX: at least one of the factors of 400 must go, by a JIT
(2) or by a lower level running the CPU (1).

## Steps

Each measured before it is begun, on a small workload first. The
order is D3's (below): t-IX and u-IX fast on the Pi 1 and the Pi 2
first, then the page, then mini-qemu on the Mac.

(old: 2, the shared framework with the closures' and JavaScript's back
ends; 3, mini-qemu's arm64 back end, then ARM32 code for tiny-machine
on mini-9pi; 4, a lower level runs the CPU. Reordered by D3.)

1. **The cheap ones.** tiny-machine on Plan 9 sleeps when idle (6). A
   host profile of mini-qemu (perf with `perf_event_paranoid` lowered
   on the Linux machine, or the Mac's tools), then 4.
2. **The shared framework** (2), its first front end tiny-cpu, and its
   first back end ARM32 (ARMv6's instructions, for the Pi 1):
   tiny-machine's JIT, so t-IX is fast on mini-9pi on the Pi 1, the
   Pi 2, QEMU and mini-qemu. The code is made with `segattach` and
   `segflush`, as mini-dotnet's JIT makes its own there, and the
   generated code is tried natively on the Linux machine, which runs
   ARM32 programs.
3. **micro-machine run by tiny-machine** (1, one level up): a device of
   tiny-kernel's through which micro-machine hands its steps to
   tiny-machine, which runs micro-machine's code natively (ix's own
   OCaml, built by mini-ml for ARM). u-IX fast on every target, the
   Pis included, without a JIT of micro-machine's code.
4. **The JavaScript back end** for tiny-cpu: t-ix.html faster; then
   micro-machine's code to JavaScript for u-IX's page.
5. **mini-qemu on the Mac**, as needed: `/dev/tinycpu` (1, D1), or the
   arm64 back end (ARM32 guests to arm64 code), to QEMU's speed.
6. **The compilers** (3), alongside: every m-IX and t-IX program gains.
7. **The snapshot** (5), when the levels are used for demonstrations and
   tests.

## Decisions to take

- **D1.** Is 1, mini-qemu running tiny-cpu (and micro-machine's code)
  itself, a device only mini-qemu has, on the table?
  Decided (2026-12-20), the author: "yes it's ok for mini-qemu to run
  tiny-cpu, and also this /dev/tinycpu device idea you mentioned
  before if it helps". The two are one mechanism seen from its two
  ends: mini-qemu runs tiny-cpu natively, and `/dev/tinycpu` is how
  tiny-machine on mini-9pi asks it to. Under QEMU or on a Pi the device
  is absent, and tiny-machine interprets as now. Step 4 can begin.
- **D2.** Can a JIT for tiny-machine come in, against "not in t-IX's
  spirit" (`plan_tiny_self_speed.md`), if it lives in the shared
  framework?
  Decided (2026-12-20), the author: "yes it can; if the JIT is optional
  and here really just for allowing to quickly run t-IX under m-IX,
  then it will be in a separate folder anyway and can be skipped for
  make loc, so it's ok". So tiny-machine's JIT is in
  `tiny/TinyMachine/jit/`, off unless asked, and `make loc` counts it
  apart from t-IX, as the other hosts' front ends are.
- **D3.** Which machine-code back end first, ARM32 or arm64?
  Decided (2026-12-20). The author: "given the Pi2 is an arm32, and
  this machine is an arm64 that I think can also execute arm32
  instructions, maybe we should aim to JIT for arm32 ?", "(dunno
  though if it can help for the speed of the web versions)", "ideally
  we would like to run t-ix (and u-ix) from the Pi1 and Pi2 at good
  speed too", "but maybe we can't have it all"; then "yes let's write
  this into the plan". ARM32 first, for these reasons:
  - mini-9pi runs ARM32 programs on every target (the Pi 1, the Pi 2,
    QEMU, mini-qemu), so an ARM32 back end makes tiny-machine's JIT
    work on all of them. On a real Pi 1, t-IX would go from about 1
    million tiny-cpu instructions a second to several tens of
    millions (the Pi 1 about twenty times mini-qemu,
    `docs/notes/notes_audio.md`; 10 to 15 ARM instructions a tiny-cpu
    one), above the 8 million the recorded sessions are paced at.
  - The Linux machine (Neoverse N1) runs ARM32 programs natively: a
    static program of `arm-linux-gnueabihf-gcc` ran there, and no
    `qemu-arm` is registered to run them. So the generated code is
    tried without an emulator.
  - It does not help mini-qemu itself on a host. A 64-bit process
    cannot run 32-bit code, so mini-qemu would have to be a 32-bit
    program (mini-ml's `O=5` for Linux), with `Arm32`'s registers kept
    in 32 bits where mini-ml's ints have 31 (D4 of
    `plan_tiny_under_mini.md` did that for tiny-machine), and only on
    a Linux host whose processor keeps ARM32: not the Mac (Apple's
    processors have none), nor many newer Arm cores. ARM32 code from
    ARM32 is the easiest translation there is (most instructions are
    copied), but the Mac needs the arm64 back end or `/dev/tinycpu`.
  - It does not help the page: a browser runs JavaScript (or
    WebAssembly), never ARM code. The page gains from the same front
    ends with the JavaScript back end.
  - u-IX on the Pis needs no JIT of its own: tiny-machine running
    micro-machine's code natively, through a device of tiny-kernel's,
    works on every target (step 3).

## Status

2026-12-20: the plan, from the measures above. Nothing changed in the
code.

2026-12-20: step 2 begun, tiny-machine's JIT for ARM32, tried natively
on the Linux arm64 machine (tiny/TinyMachine/jit/, tiny-machine-jit,
`-jit`). On tiny-kernel's grep.keys session (33.8 million tiny-cpu
instructions), by the arm32 tiny-machine built by mini-ml:

| tiny-machine                      | seconds | the console |
|-----------------------------------|--------:|-------------|
| before (the interpreter, unbatched) | 12.37 | recorded    |
| the interpreter, `far`            |   3.23  | the same    |
| `-jit`                            |   1.82  | the same    |
| `-jit-check`                      |  25.26  | the same    |

- The first win was a bug, not the JIT: on arm32 0x40000000 is
  min_int, so TinyMachineDevices's ticks never batched (`far`, 74%
  less time). mini-analyze -bugs's int31 check had reported it.
- With `-jit`, 9,991 blocks run 93% of the instructions (44% less time
  than the interpreter). A block is translated after the interpreter
  reaches its place 32 times; blocks chain through a table of the
  physical addresses; each checks its words against memory when
  entered (2,495 found stale: programs loaded where others were).
- The code is arm's words written by the JIT itself, from a small type
  of the forms it uses. The first version wrote Plan 9's text for
  mini-asm's parser and mini-ld's encoder, as mini-dotnet's JIT does,
  but that costs 6 microseconds an instruction here, 1.7 ms a block:
  35 s of translation for the session. The text stays, for
  `-jit-check`, which compares each block's words with mini-asm's (it
  found a rotation that lost a bit on 31-bit ints).

2026-12-21, the next round (the same sessions, and toolchain.keys,
where cc, as, lk and ml run in t-IX: 1.3 billion instructions):

| tiny-machine        | grep, s | toolchain, s | the console |
|---------------------|--------:|-------------:|-------------|
| the interpreter     |   3.24  |   125.7      | the same    |
| `-jit` (above)      |   1.82  |    35.7      | the same    |
| `-jit` now          |   1.33  |    25.5      | the same    |

- One region of 16 MB for the code (Code_memory.region: on Plan 9 one
  segment, not one a block; on Linux one memfd, pwrite64 and arm's
  cacheflush), flushed whole when full (toolchain: 10 times).
- The translation a third cheaper: no Int32 for each word (written as
  two halves), one tail for a block's exits, immediates that arm
  encodes used as they are.
- A block is entered only when the budget covers it. The interpreter
  asks at each step near a stretch's end, with a budget ever smaller,
  and the block's code left at once: of toolchain's 23.1 million
  entries, 19.2 million were these; 5.6 million entries now.

Then:
- A block's code no longer names its physical address (its prologue
  computes it from pc and the window's off), so blocks are also kept
  by their words: a program loaded again at another place reuses its
  code. grep 1.25 s (2,510 of 9,934 blocks reused); toolchain 23.8 s
  (93,492 translations instead of 157,823; 81% less time than the
  interpreter).
- A stale block (its words changed) was forgotten in the wrong slot of
  the table, so it was entered again, to leave at once, until another
  block took its slot: 2.2 million stale entries in toolchain. Now its
  slot is cleared and the next look translates it again: 6,869 stale
  entries, toolchain 22.1 s.
- Div and rem in the code: one routine for all blocks, shared like
  the chain, dividing the magnitudes a bit at a time (the Pi 1's
  arm1176 has no divide) and then fixing the signs; -jit-check also
  compares it with TinyMachineCPU.alu at the edge cases. Entries
  2.67 million instead of 4.47 million: toolchain 19.7 s, grep 1.20 s.
  The address mask is one bic instead of two shifts.
- A block longer than the budget left before a device's event was
  the interpreter's, step by step to the event (17.8 million steps in
  toolchain). Such a block, met so 32 times, gets a second code, its
  counted one: each instruction checks the budget and leaves before
  it when none is left, so that the count stays exact. Toolchain
  17.3 s; grep 1.20 s, as before.
- The window the code sees is clipped by ML to the part that maps
  below the devices without going around memory's end: a load or a
  store checks lo and the size only, 4 instructions fewer (no load of
  top, no second mask), and the chain too. Toolchain 15.8 s, grep
  1.12 s. (Translation: 3.4 s of toolchain's, half generating the
  code, half encoding it; a block's code is about 1.2 KB.)
- Profiled under mini-5i (`-s -prof`, the Plan 9 build, tiny-kernel's
  boot and a line typed; mini-prof charges the JIT's code to the
  map's last symbol, `_modu`): the code ran 14.5 arm instructions a
  tiny-cpu instruction; TinyMachineDevices called the hook, `run j`,
  through mini-ml's stubs of partial application (200 instructions a
  call), now a closure of all the arguments; the chain finds a slot in
  2 instructions instead of 5; the count of instructions run is two
  ints, not a float. 1.35 billion instructions under mini-5i before,
  1.24 billion after the stubs alone; natively toolchain 14.7 s, grep
  1.00 s. Then `rotated` without Int32's polymorphic compares, its
  negative values (the mask's, negative offsets) remembered: 1.17
  billion; toolchain 14.1 s, grep 0.96 s. (An array and loops in
  `assemble` instead of folds was worse: mini-ml's write barrier on
  each element of Array.of_list.) Also tried and dropped: a jump
  back to the block's own start, for a block that stores nothing,
  going on past the prologue without the chain: 26 such jumps in
  grep's 7,481 blocks, one in a block without a store; no change.
- The chain and the entry leave the pc in R0 and its physical address
  in R1, which the prologue used to compute again: 4 instructions
  fewer a block entered. Toolchain 13.8 s, grep 0.95 s; under mini-5i
  the JIT's code 157.0 million instructions before, 153.8 million.
- On Plan 9: tiny-machine-jit for mini-9pi (`mini-mk O=5 OS=plan9` in
  tiny/, then in tiny/TinyMachine/jit/), its front end's `-jit`, run by
  mini-5i on the Linux machine (Plan 9's segattach and segflush there):
  tiny-kernel's boot and a line typed, the same console as the Plan 9
  tiny-machine's, 193 s instead of 447 s under mini-5i. On mini-9pi
  itself, a card of kernels/9pi's make card with tiny-machine-jit as
  its tiny-machine, session-card-tiny's lines with -jit: QEMU's
  raspi1ap 28 s against 37 s, mini-qemu's (dune's release profile)
  272 s against 620 s, mini-9pi's own boot included.

Tried and dropped (measured, then reverted): a block compares its
words with memory once an epoch rather than at each entry, the epoch
new at each entry from ML. With the code's stores to a page of blocks'
words leaving for the interpreter: grep 2.88 s, 2.5 million entries
(data shares pages with code). With those stores done and a new epoch
instead: grep 1.47 s, toolchain 28.6 s. The compare at each entry
(1.33 s, 25.5 s) is cheaper than a page check at each store. Again
after the stale fix, finer: the epoch in each slot of the table (so
that blocks shared by their words compare at each address), a map of
the 64-byte lines with blocks' words, a store to one of them a new
epoch and out: grep 1.35 s against 1.25 s, toolchain 24.7 s against
22.1 s (50,000 more entries on grep, from those stores).

What is left for step 2:
- Mini-9pi on the Pis themselves.
- (done, 2026-12-21) Faster code, by where the time went (timers and
  counts in the code, toolchain.keys, 12.7 s): the translation, 3 s
  (60 microseconds a block: 13.5 arm words a tiny-cpu instruction,
  blocks of 31 on average), and 3.9 million exits back to ML, one per
  330 instructions: a third the ends of the main loop's stretches of
  1,024 instructions (the terminal's look), a quarter at a block not
  yet translated, a fifth at a load or a store outside the window.
  Three changes: r12, r13, r1 and r2 kept in arm's R10, R11, R12 and
  R14 from the entry to the exit (12.7 s to 11.7 s); a block ending at
  its first branch, as QEMU's (10.2 s, 0.70 M instructions translated
  instead of 1.65 M); the main loop's stretches as long as the
  network's looks when no terminal, window or other core needs
  1,024 (6.45 s, 1.5 million exits, 19,000 blocks instead of 57,000).
  The consoles are the interpreter's. make self-jit (make self by the
  JIT, one core): 574 s to 278 s; natively, on 4 cores, about 30
  minutes. Left: the exits at blocks not yet translated (1 million)
  and at accesses outside the window (0.4 million), and the
  translation's own speed.
- (done, 2026-12-21) The entry from ML: 1,900 instructions under
  mini-5i, most of them the copy of the 15 registers in and out (an
  Int32 allocated for each, and the write barrier). The interpreter's
  registers are now a Bigarray of Int32s, unboxed (mini-ml got int32
  Bigarrays for it), copied by the entry's and the exit's own arm
  code. toolchain.keys: the JIT 14.09 s to 12.76 s, native OCaml's
  interpreter 89.0 s to 78.6 s, mini-ml's arm32 interpreter 125.6 s
  to 127.3 s; the web page's machine under node (officedraw) 11.2 s
  to 12.0 s (a Bigarray of chars read by get32 gave 15.0 s).
- (done, 2026-12-21) The window's rate: tiny-machine measured the
  host's speed with its interpreter (8 million instructions a second
  here), so make run-window-jit passed -rate 60. With -jit, the loop of
  that measure is run by the JIT (566 million a second, the blocks
  forgotten before the machine's first), and the rate is 0.2 of it,
  113 here: the recorded window sessions run at 146 to 191 by the JIT
  without a window.
- The interpreter's steps between blocks: sys, the devices, the
  stretches with pages (programs under tiny-kernel's pages have no
  window, so no blocks).

2026-12-21: step 3, micro-machine run by tiny-machine. micro-machine on
t-IX hands u-IX's registers and memory (a string of its process) to
tiny-kernel's microcpu call (30), which hands them to a device of
tiny-machine's (eight words at -112(r0)); tiny-machine runs them by
micro/machine/Machine.ml itself, compiled for it with a Word.ml over
its own memory (tiny/TinyMachine/micro/, MicroCPU), up to an IO, a
HALT or a fault, which micro-machine's Machine.step runs
(Machine.run_by). Machine.ml's memory now goes through Word for that
(Word.mem: bytes for micro/'s hosts). The unit sets its hook when
linked, as the JIT's: dune's tiny-machine and tiny-machine-jit have
it, mini-mk's tiny-machine and TinyMachineMix do not, and there
micro-machine interprets alone (the call gives -1). On
micro/tests/tiny_long.sh, its three checks the same:

| tiny-machine      | the phrase | micro-ml, then the phrase | the window |
|-------------------|-----------:|--------------------------:|-----------:|
| native, before    |     37.7 s |                    88.0 s |     13.8 s |
| native, microcpu  |     11.7 s |                   not run |     13.7 s |
| `-jit`, before    |      2.9 s |                     6.4 s |      1.8 s |
| `-jit`, microcpu  |      1.9 s |                     5.4 s |      1.8 s |

The phrase's run went from 641 million tiny-cpu instructions to 214
million: u-IX's own, 1.5 million run in 115 calls, cost almost
nothing now. Of what is left (tiny-prof), half is the runtime's
copies while micro-machine reads its 6 MB state (copy_bytes, and the
collector's copy of what it read): a resume's fixed cost, apart from
u-IX's speed. The window's run uses the device for 95 instructions:
its time is the screen's conversion and drawing.

Next: /dev/tinycpu, the same for t-IX under m-IX on mini-qemu (1, D1),
and the resume's copies.

2026-12-21: the idle. The author: "ok let's do 1 and 2" (/dev/tinycpu,
and tiny-machine on Plan 9 not busy while t-IX is idle). QEMU's share
of a host core (the Pi 2, a NESTED card, 5 s samples): m-IX idle in
rio, 7 to 8%; t-ix -window idle at its prompt, 60 to 64%; its grey
screen idle after windows, 74%. The cause was t-IX's, not tiny-machine's:
tiny-kernel's idle loop took the timer's trap at each tick (400 a
second of the machine's time) only to count it, 583 instructions, and
under the JIT each trap and device access is an exit to the
interpreter. tiny-kernel's idle now sets its timer to the next alarm,
a second at most, when no connection is open and no other core runs a
process (KScheduler.asleep), as Linux's NO_HZ: the ticks were already
counted by the clock. 4 s of `sleep` natively: 932,800 instructions
before, 4,340 after; tetris -2.6%, grep and pipes +0.3% and +0.2%
(the recount at each wake).
Then tiny-machine's window loop (TinyMachineMix): a core asleep has
its clock moved at once to its next event (TinyMachineDevices.calm),
not 1,024 instructions a step. At t-IX's prompt, QEMU's share: 60 to
64% before, 45 to 47% with the kernel's change, 38 to 40% with both
(m-IX alone 6 to 7%). Left: the loop's own 50 wakes a second (its tick
of 20 ms, a process of its own writing to a pipe) and the look at the
screen once a second while it is still black; windows' grey screen
still 74 to 76%, t-IX's window system's own work.

### /dev/tinycpu: the design

The JIT's hook already has the contract a lower emulator needs
(TinyMachineDevices.jit): run k instructions from the pc in the
stretch's window (lo, hi, off, top), stop before an access outside it,
a system call or an instruction of the machine's own, and say how many
ran. Traps, the pages, the devices and the time stay tiny-machine's.
So /dev/tinycpu is one more implementation of that hook, whose
instructions mini-qemu runs natively:

    tiny-machine on mini-9pi                       mini-qemu
      its memory: 256 MB mapped from  <-------->   a Bigarray, the
      the device's physical range                  device's memory
      registers, pc, lo, hi, off, top, k
        into the control page; a store
        to its "run" word  ------------------->   TinyMachineCPU.step_in
                                                   k times at most, an env
                                                   that raises (Out) for
      ran, registers, pc  <--------------------   anything outside
        back, the store done

- **mini-qemu** (machine/raspberry/accel/): a device at a physical address
  outside the RAM, a control page then tiny-machine's 256 MB, as a
  graphics card's memory behind its BAR. The memory is a Bigarray
  (TinyMachineCPU.memory), which the guest's loads and stores reach
  through the device's functions. The run is synchronous, inside the
  guest's store: a coprocessor's instruction more than a system call,
  so a run costs no trap into mini-9pi. The firmware's mailbox answers
  a tag of its own with the device's address; QEMU's skips a tag it
  does not know.
- **mini-9pi**: a segment class, "tinycpu", whose pages are that
  physical range (Plan 9's physseg), offered when the mailbox gave an
  address. Nothing else: no driver runs in the kernel.
- **mini-ml**: a Bigarray over an address (the runtime's record of
  data, length, element size, its data outside the collector's spaces,
  which leaves such a pointer as is).
- **tiny-machine on Plan 9**: when segattach of "tinycpu" works, its
  memory is the segment, and its JIT hook the device; else its JIT, or
  its interpreter, as now.

The same holds in the page's mini-qemu, which can link
TinyMachineCPU. What it leaves out, as the JIT: a process under
tiny-kernel's pages has no window, so its instructions are still
interpreted.

2026-12-22: it runs. Under mini-qemu -tinycpu (the Pi 2), m-IX's t-ix
says "tiny-machine: the processor run by mini-qemu (Tinycpu)", and t-IX
boots and answers. Three things on the way: on the Pi 2 the device was
first over the RAM's top, which Memory's fast path to the RAM reaches
first (now the Pi 2's RAM ends where the device starts, 257 MB before
the I/O space, the VideoCore's 64 MB below it: m-IX has 687 MB, 751
in all); mini-ml reads and writes a Bigarray's int32 a byte at a time,
which the control page now answers byte by byte (a run at the store of
the run word's last byte); and mini-qemu's copy of TinyMachineCPU took
addresses modulo its default 1 MB until Tinycpu set memsize.

The gain is small so far. From t-ix typed to ls's answer: about 334 s,
against about 429 s by the JIT (m-IX's boot, 23 s, apart). Of those 334
s, the runs took 1.2 s: 20,000 of them, 18.3 million tiny-cpu
instructions. The rest is tiny-machine's own work on m-IX, interpreted
by mini-qemu: its 58 MB of disks read at its start (cat u-ix.img alone
takes 38 s there, nearly all in the kernel), each disk block that
t-IX reads copied a byte at a time into the device's memory (each byte
an access through Memory's list of devices), and the instructions of
t-IX's processes under its pages, which have no window. Next: where the
time goes (mini-qemu's -prof), then the copies by words, or by one
call of the device's.

2026-12-22, the profile (mini-qemu -prof, t-ix typed to ls's answer,
every 1024th instruction; tiny-machine-jit's .map and the kernel's for
the names): 58% in the kernel, 35% in one loop of tiny-machine's, the
disks' 64 KB pieces copied into their images a byte at a time
(TinyMachineCPU.blit_bytes, each byte's two bounds checked). By words
it was no better: mini-ml makes an int32's block for each word, and on
arm moves its bytes one at a time. So the copy is gone instead:
TinyMachineMix's disk_in reads with Unix.read_bigarray (OCaml 5.2's,
new in Plan 9's Unix; the runtime's ml_bigarray_address), the kernel
copying into the image. The instructions fell by 62% (5.23 to 1.96
million samples); t-ix to ls's answer, about 186 s by Tinycpu (from
334) and 276 s by the JIT (from 429). What is left is 82% the kernel's:
the card's reads (memmove 12%, Emmc), its collector (scan_copies,
copy, copy_roots: 13%), div (7%), phys_zero (6%).

Then the disks read as the kernel uses them: the device calls the
disk's [needs] with each block before it moves it, and TinyMachineMix
reads the 64 KB around it at the first use (the file kept open). t-ix
to ls's answer: about 105 s by Tinycpu (from 186), the instructions
39% fewer again (1.96 to 1.19 million samples), 71% the kernel's still:
the card's reads (memmove 7.5%), its collector (10%), div (4.7%: lib_core's
Hashtbl takes a mod of its odd sizes, ocaml-light's 2n+1, and Xv6fs's
get32), phys_zero (4.5%: the pages of faults, not the disks' images,
which a large block's zeros leave untouched: ml_bigarray_data does
not clear what large_alloc gives).

## Appendix: how the numbers were taken

From the root, `B` a build directory outside the tree (mini-qemu and
tiny-machine in dune's release profile):

    dune build --profile release --build-dir $B ./machine/raspberry/tests/Boot_bench.exe ./tiny/TinyMachine/unix/TinyMachineMain.exe

mini-qemu, from `kernels/9pi` (the speeds on the standard output):

    $B/default/machine/raspberry/tests/Boot_bench.exe kernel-pi1-ix.img ../../_make/9pi/card.img -- "ls /bin | wc"

QEMU, from `kernels/9pi` (`L` a file holding the line `ls /bin | wc`):

    /usr/bin/time -f "%e s wall %U user" ../lib_machine/session.py --quiet 0.3 --prompt '% ' --timeout 300 --out q.txt --lines $L -- qemu-system-arm -M raspi1ap -device loader,file=kernel-pi1-ix.img,addr=0x8000,cpu-num=0,force-raw=on -nographic -drive file=../../_make/9pi/card.img,if=sd,format=raw,snapshot=on

tiny-kernel's boot natively, from `tiny/_make`, on copies of its disks
(the instructions are the sum of the profile's last column):

    printf 'echo hello from t-IX\n' | $B/default/tiny/TinyMachine/unix/TinyMachineMain.exe -prof prof.txt -d disk-copy.img -d src-copy.img boot.img
    awk '{s += $NF} END {print s}' prof.txt

tiny-machine's JIT against its interpreter (the Status's table), on an
arm host, from the top (`B` the build directory, `_mk/5` by default):

    (cd tiny && mini-mk O=5); (cd tiny/TinyMachine/jit && mini-mk O=5)
    tiny/TinyMachine/jit/tests/jit_test.sh grep

Whether a Linux arm64 machine runs ARM32 programs natively (D3): it
does when this prints 42 and no `qemu-arm` is in
`/proc/sys/fs/binfmt_misc/`:

    printf 'int main(void) { return 42; }\n' > r.c
    arm-linux-gnueabihf-gcc -static -o r32 r.c; ./r32; echo $?
