# Plan: the web pages faster (m-ix.html, t-ix.html, u-ix.html)

The author (2026-12-22): "what are the plans for making t-IX and u-IX
faster in the browser pages? For the web we don't really want to nest
the emulators, but would be good if m-ix.html and t-ix.html and
u-ix.html are reasonably fast". Then, on this plan: "yes", and "let's
start with the js JIT for tiny-machine, like we did for arm32
recently".

Each page runs one emulator compiled by js_of_ocaml, with nothing
nested inside it:

| page       | emulator                        | what it runs      |
|------------|---------------------------------|-------------------|
| m-ix.html  | mini-qemu (raspberry/web/)      | mini-9pi on a Pi 1 |
| t-ix.html  | tiny-machine (tiny/TinyMachine/web/) | tiny-kernel  |
| u-ix.html  | micro-machine (micro/machine/web/) | the u-IX system |

The aim is the same for the three: translate the guest's code to
JavaScript and let the browser's own JIT compile it, as mini-qemu's
page has done since stage 2 of [plan_web.md](plan_web.md)
(raspberry/web/jit/Jit.ml). The nested work
([done/plan_nested_emulators_speed.md](done/plan_nested_emulators_speed.md))
gave tiny-machine an ARM32 JIT with the same contract
(`TinyMachineDevices.jit`), which the JavaScript one follows.

## What was measured (2026-12-22, Linux on arm64, node 22)

t-ix: `tiny/tests/TinyMachine_bench.sh` (the recorded sessions of
tiny-kernel, natively and by js_of_ocaml under node). A session's time
includes its idle time, the same for the three, and under node about
0.6 s of reading the 64 MB disk.

| session    | native | node  | node, before the JIT: share of the interpreter |
|------------|--------|-------|------------------------------------------------|
| paint      | 1.2 s  | 4.0 s |                                                |
| officedraw | 3.7 s  | 11.0 s |                                               |
| tetris     | 7.3 s  | 21.4 s | `step_in` 44%, about 85% with decode, loads, `ticks` |
| emacs      | 2.1 s  | 6.4 s |                                                |

So under node the machine runs about three times slower than
natively, and the interpreter is most of it: a JIT replaces what is
slow. On officedraw, only about 52 million of the session's 280
million instructions are run (the rest is idle time, which costs
nothing); the interpreter under node takes about 200 ns for one.

m-ix: `raspberry/tests/boot_bench.sh` (mini-9pi booted to its prompt,
then two commands; dune's default profile), and Boot_jit, the same with
the page's JIT: 10.1 million instructions a second natively, 3.0 under
node, 4.4 under node with the JIT (2,778 blocks made).

u-ix: `micro/tests/web_bench.sh` (new; measure.sh's boot of the whole
system and the speed session, 529 million instructions): 19.0 s
natively, 60.8 s under node.

## Steps

### 1. tiny-machine's JavaScript JIT (t-ix.html): done, a first version

`tiny/TinyMachine/web/jit/TinyMachineJitJs.ml` (new, 338 lines
with comments). The ARM32 JIT's design with JavaScript text:

- a block is straight code from a place reached 100 times to a jal or
  jalr, a branch, a sys, or 64 instructions; a taken branch leaves it;
- a block's function compares the memory's words with the words it
  was made from (literals in its text), so a block is shared by every
  place with the same words, and a program loaded again or written
  over makes it stale;
- an access outside the window leaves the block before it; a block
  longer than the budget left is not entered;
- the loop from block to block, the table of blocks and the counts are
  JavaScript (`E.run`), one call from OCaml for a whole stretch.

The page calls `TinyMachineJitJs.start ()` (`?jit=0` turns it off, to
compare). The bench links it with `-jit` and adds a third run.

Two findings along the way:

- A function returned by a callback of `Js.wrap_callback`'s is wrapped
  again as an OCaml closure: each call of a block went through
  `caml_call_gen` and lost its length, so the budget was not checked.
  The block is now left in `E.got`.
- Slots by the place's word index alone made programs whose places are
  256 KB apart share them and reset each other's counts. The high bits
  are folded in now. The ARM32 JIT's `slot` is the same and has not been
  changed.

And one change in `TinyMachineDevices.ticks`, for both JITs: the JIT
is asked only at a stretch's start and after a step that jumped, so a
block starts only where a jump lands. Before, each step of cold code
called the JIT, which counted the place. On officedraw with the web
JIT, 7.1 s became 6.2 s and 3,214 blocks became 1,735. On the toolchain
session with the ARM32 JIT, 6.5 s became 6.4 s and 19,109 blocks
became 7,184.

Results (TinyMachine_bench.sh -jit; every screen the recorded one):

| session    | native | node   | node with the JIT |
|------------|--------|--------|-------------------|
| paint      | 1.3 s  | 4.1 s  | 2.8 s             |
| officedraw | 3.8 s  | 11.2 s | 6.2 s             |
| tetris     | 7.7 s  | 22.3 s | 5.9 s             |
| emacs      | 2.1 s  | 6.6 s  | 4.0 s             |

Checked:
- 22 of tiny-kernel's recorded sessions, run under node with the JIT,
  give their recorded screens. The www sessions need `Unix.pipe`, which
  node's build lacks, with the JIT or without it.
- `tiny/tests/TinyMachineWeb_test.py` passes in Chrome, for tiny-kernel
  and for t6.
- tiny-kernel's `make check` passes, natively.
- The ARM32 JIT's `jit_test.sh toolchain` gives the same consoles.

### 2. What is left on t-ix.html

- On officedraw, the profile still has the interpreter at 20%: the
  places run fewer than 100 times, and those left by a block mid-way.
  Making a block costs about 0.3 ms (its text and `new Function`), so
  `hot` was tried at 25, 50, 200 and 400: no better than 100.
- `E.run`'s own time is about 14%. Letting blocks go on past a branch
  not taken (fewer dispatches) changed nothing measurable.
- The words check at each entry costs about 6%.
- The page's `page_rate` (20 million a second) was set for the
  interpreter. With the JIT, a browser keeps up with more: step 5
  measures it at the start.
- A build in `/src`, in Chrome, reaches about half of step 5's rate
  (8 to 24 million a second, where `www` and the windows keep full
  speed): each program built is new code for the JIT. A profile in
  Chrome during a build would say whether making blocks or the
  dispatch costs it.
- Without the JIT, the interpreter runs 2 to 3 million a second in
  Chrome while busy, where node runs the same code at 22. Only `?jit=0`
  shows it now, but the cause is not known.
- The ARM32 JIT's slot function has the same collisions. To measure
  there.

### 3. u-ix.html: micro-machine's code to JavaScript: done, a first version

`micro/machine/web/jit/MicroMachineJitJs.ml` (new): step 1's JIT for
the stack machine. The stack stays in memory, as Machine.step keeps it,
with sp and fp in locals.

- An instruction that would fail is left to Machine.step, which runs
  it again and says the error: a bad address, the stack's limit, a
  division by zero. So are the devices (IO), HALT, BLIT, FILL and CMP.
- The arithmetic is js_of_ocaml's: ints of 32 bits, words of 31.
- A block's own addresses (a CALL's return address, where it stops)
  are relative to its start, since one function serves every place
  with the same words. The first version had them absolute and pushed
  another place's return address: `MicroMachineBench -check` found it.
  That mode runs the interpreter alone beside the JIT, one block at a
  time, and compares the registers, the live stack and the globals.
- The JIT knows no Machine.t, since each host makes its own
  Machine.ml: the host's loop (`slice`, in the page and the bench)
  passes pc, sp, fp and the limit in an int array, and asks the JIT
  only after a jump, as `ticks` does.

The page starts it, unless `?jit=0`. `micro/machine/web/bench/` is the
node program of `micro/tests/web_bench.sh`.

Results (web_bench.sh): 60.8 s under node became 23.1 s (native
19.0 s). The 529,057,789 instructions are the same, and so are the
console and the last screen; 97% of the instructions are run by the
2,578 blocks. In Chrome, `MicroMachineWeb_test.py` passes and the page
says 39 million instructions a second.

What is left, by node's profile of the JIT's run: the blocks 29%, the
words of the stack loaded and stored (`L`, `W`) 20%, the dispatch
(`E.run`) 18%, the host's loop and the call into JavaScript
(`slice`, `run`) 12%, the interpreter (`step`) about 7%, making
blocks 4%. So the next gain is the stack kept in JavaScript locals
within a block: the values pushed and popped at once would never reach
memory, which then needs to be written at each exit.

### 4. m-ix.html

mini-qemu's page already has its JIT (4.4 against 3.0 million
instructions a second under node, in the dev profile). What is left
is in [plan_web.md](plan_web.md) and
[plan_mini_qemu_speed.md](plan_mini_qemu_speed.md). Measure the
release build in a browser before choosing.

### 5. Both pages: the browser's speed measured at the start: done

The native `tiny-machine -window` already chose its rate from the
host's speed (`host_speed`: a loop of five run by the CPU alone, the
best 20 ms slice in 150 ms). It moved to TinyMachineDevices, so
t-ix.html measures the same way; the page's JIT runs the CPU alone too
(`jit_alone`). u-ix.html's `MicroMachineWeb.host_speed` is the same
loop for the stack machine.

- t-ix.html, with the JIT: the rate is 15% of the loop's speed
  (`jit_share`; the native window takes 20%). Under node the loop runs
  190 million a second and the recorded sessions 43 to 46; in Chrome
  here the loop runs 183, so the rate is 27 million.
- A rate too high costs no speed: the machine runs as fast as it can
  and only its clock is slower than the browser's, which the status
  line says. A rate too low makes it sleep. So the share leans high.
- Without the JIT the page keeps 20 million: the interpreter's loop
  under JavaScript says 7 million a second, where its sessions run 22.
- u-ix.html needs no rate: its clock is the browser's and a frame runs
  what fits in 12 ms. The measure is only said.
- Both pages say the measure at the start ("This browser: the CPU's
  loop alone at ... million instructions a second"); t-ix's status
  line then keeps its rate.

In Chrome: u-ix.html runs 49 million instructions a second with the
JIT, 9 without (`MicroMachineWeb_test.py`, busy, `?jit=0`).

## Status

2026-12-22: the plan; step 1 done (the JavaScript JIT of t-ix.html,
and the change in `ticks` that helps both JITs); step 3 done, a first
version (u-ix.html's JIT); step 5 done (the speed measured at the
start), both pages published with it. Next: u-ix's stack in
JavaScript locals within a block (step 3's profile), then step 4.
