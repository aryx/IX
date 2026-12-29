# t-IX under m-IX

**Status: done** (2026-12-22), and this file kept as its record. The
whole stack runs on the author's real Raspberry Pi 2, the main target:
"I also managed to run t-ix -window and then u-ix -window on the
Pi2!! It is very slow, but still it works!". It ran under QEMU and
mini-qemu before (step 5). The board found two bugs on the way: a
kernel fault's message stuck on its first letter, a bug of mini-cc
-O3 (docs/plans/bugs/ix.md, 2026-12-22), and backspaces given to
t-IX's shell in t-ix -window, which TinyMachineMixWindow now keeps as
a terminal does. Left, for plans of
their own if they are wanted:
- rio's session recorded as a check (step 5's "Not done yet");
- the real Pi 1;
- a kernel fault the author saw twice on the Pi 2's card, not seen
  again since the fix that makes it say where it is;
- keys the author felt lost at t-ix -window on the board, not found;
- tiny-kernel's timer near the clock's 31-bit wrap (step 4).

The goal: tiny-machine, built by mini-ml, runs on mini-9pi as an m-IX
program, and tiny-kernel boots inside it, first on mini-9pi's console,
then in a rio window. With `micro/docs/plans/done/plan_micro_under_tiny.md`
(u-IX under t-IX), this gives the whole stack the author asked for on
2026-12-09: u-IX inside t-IX, inside m-IX, inside Linux or macOS:

    Linux or macOS
      mini-qemu (machine/raspberry/), a Raspberry Pi in OCaml
        mini-9pi (kernels/9pi/), m-IX's Plan 9 kernel
          tiny-machine, built by mini-ml for Plan 9
            tiny-kernel, t-IX
              micro-machine, built by tiny-ml
                u-IX

Each level can also stand on a faster one: QEMU or a real Pi 2 or Pi 4
in place of mini-qemu, the host's tiny-machine in place of the one under
mini-9pi.

The facts below come from the sources as of that date, with the file
and line they were read from. No document of ix mentions running one
emulator under another before this one.

## Where it stands

- **tiny-machine is already built by mini-ml**, for arm64 Linux: it is
  in `tiny/mkfile`'s programs (line 21), and `_mk/7/tiny/tiny-machine`
  exists. There is no Plan 9 build: `mini-mk O=5 OS=plan9` makes
  mini-9pi's programs (`mkfiles/mkconfig:45`).
- **Its parts**: `tiny/TinyMachine/`, 4,928 lines with the `.mli`
  files. `TinyMachineCPU.ml` (229) and `TinyMachineDevices.ml` (850)
  hold no host code; `TinyMachineMain.ml` (845) is the console program,
  with the host's I/O and the options; the window is a second process,
  `tiny-machine-window`, over two pipes (`TinyMachineMain.ml:186-197`),
  and the browser has its own front end, `TinyMachineWeb.ml` (694).
- **mini-9pi has what a window needs**: `/dev/draw`, the mouse and
  keyboard devices and rio, and an OCaml client library, `lib_graphics/`.
  A program that does what tiny-machine's window does already runs
  there: the Smalltalk machine's `languages/smalltalk/hosts/draw/
  Window.ml` loads a frame buffer into a draw image, eight rows a
  message, and polls the mouse and the keys every 20 ms, in a rio
  window (`docs/plans/done/plan_system_squeak.md:647-720`).

## What stops it

1. **A block of mini-ml is at most 16 MB on 32-bit ARM**
   (`languages/ml/runtime/mlvalues.h:39-41`), and mini-9pi runs 32-bit
   programs, on the Pi 4 too. tiny-machine's memory is one `Bytes` of
   256 MB (`TinyMachineDevices.ml:56`), and its disks, files read whole
   into `Bytes`, are 64 MB each when it runs tiny-kernel. This is known
   already: "the emulators built by mini-ml do not run: on arm their
   memory, one Bytes, is past a 32-bit block's size (tiny-machine,
   mini-5i: Bytes.create)" (`docs/plans/plan_ml_speed.md:542-544`).
   Large blocks were also disabled in the runtime on Plan 9
   (`gc.c:14-46`). Done: a Bigarray (D1), and its data a large block
   on Plan 9 too (below).
2. **Plan 9's `Unix` of mini-ml has no `select` and no
   `set_nonblock`** (`lib_core/system/plan9/Unix.ml`, 532 lines;
   sockets raise ENOSYS). tiny-machine waits on its console, its window
   and its network peers with `Unix.select` (`TinyMachineMain.ml:116, 237,
   300, 669`).
3. **The speed.** mini-qemu runs about 20 million ARM instructions a
   second (`docs/plans/plan_mini_qemu_speed.md:48-57`), about twenty
   times slower than a Pi 1 (`docs/notes/notes_audio.md:75`), while
   tiny-kernel expects its machine at 8 to 20 million tiny-cpu
   instructions a second. With a tiny-cpu instruction costing tens to a
   hundred ARM ones, tiny-machine under mini-qemu would run well under
   a million: tiny-kernel would boot, slowly, and its window would be
   a slide show. The Smalltalk machine under QEMU's Pi 1 took twenty
   seconds to draw its first screen (`plan_system_squeak.md:647-652`).

## The decisions to take first

**D1. The 16 MB blocks.** Three ways, the first the general one:

- **The runtime: large `Bytes` on 32-bit** (recommended, as the cause is
  there). A block past the header's 22 bits of size is allocated
  outside the collected heap, as a large block already is on other
  targets, with its size kept in a word before it. mini-5i gains the
  same, and any program with a large buffer. Bounded by mini-9pi's 512
  MB of address space a process and 352 MB of user pages on the Pi 1
  under mini-qemu (`kernels/9pi/processes/Exec.ml:12-14`,
  `kernels/lib_machine/pi1/Arch.ml:26-35`).
- **tiny-machine's memory in pieces**: an array of 1 MB `Bytes`, the
  address split into a piece and an offset. Simple, but an extra load
  on every access of the machine, on every host, unless the piece size
  is the host's choice.
- **A smaller tiny-machine**: memory and disks under 16 MB each. Only
  if tiny-kernel's layout allows it; its processes are placed from
  `0x2000000` to `0x7ff0000` (`tiny/docs/manuals/t-ix.md:631`), which
  wants 128 MB of memory, so this changes tiny-kernel too.

**D2. Waiting without `select`.** tiny-machine needs to wait for the
first of: a key on the console, an event of the window, a timer. On
Plan 9 the idiom is a process (or a mini-ml thread) per source, and a
channel; `lib_graphics`' `Event.select` does this for the mouse and the
keyboard. Two ways: a front end of its own for Plan 9 (recommended,
beside `TinyMachineWeb.ml`, which also has no `select`), or a `select`
in lib_core's Plan 9 Unix built on processes, which every program could
use but which is harder to make right. The network is left out under
mini-9pi.

**D3. Where it runs.** mini-qemu keeps all of the stack IX's own;
QEMU's raspi2 is many times faster; a real Pi 2 or Pi 4 faster again.
The plan aims at all three, and the speed decides which one the
demonstration and the tests use.

## Steps

0. **Measure**, before any change: tiny-machine built by mini-ml for
   arm32 Linux, run under mini-5i or QEMU user mode, boots tiny-kernel
   (if D1 allows) and its rate is measured, in tiny-cpu instructions a
   second; the same for the arm64 build that exists. This gives the
   cost of a tiny instruction in ARM ones, hence the speed to expect
   under mini-qemu, QEMU and a Pi.
   Done (2026-12-18), see "Step 0: measured" below: D1 stops the arm32
   tiny-machine, so arm32 was measured on tiny-cpu alone. QEMU's raspi2
   (`qemu-system-arm`, which `make self-quick-mix` runs mini-9pi on) was
   not measured; QEMU's user mode is not installed.
1. **D1** (the runtime's large blocks, or the pieces), with
   `tests/lite.sh`'s jobs for mini-ml and a test of a 64 MB `Bytes` on
   arm32.
2. **The Plan 9 front end**: `TinyMachineMix.ml`, using
   `TinyMachineCPU` and `TinyMachineDevices` as the other front ends
   do. The console through `/dev/cons`; the disks as files read whole
   and written back by blocks; the screen as a draw image in a rio
   window, its rows loaded as Window.ml does for Smalltalk; the mouse
   and the keys through `Event`; the ticks from a timer thread. About
   300 lines, between `TinyMachineMain.ml`'s console part and
   `TinyMachineWeb.ml`.
   Begun (2026-12-20): the console and the disks, see "Step 2: the
   console's front end" below; the window and the ticks' timer are
   step 4's.
3. **The card.** Done (2026-12-20), see "Step 3: the card" below.
   tiny-machine for Plan 9 (`mini-mk O=5 OS=plan9`), and
   t-IX's boot image and two disks, on mini-9pi's card (its `CARD_*`
   lists, `kernels/9pi/Makefile:1125-1170`). Smaller disks than the
   host's 64 MB ones, copies of `disk.img` (12 MB) and `src.img` (8
   MB), so the card's 256 MB holds them. Then: `./mini-pi mini-9pi`,
   and at its prompt, `tiny-machine boot.img`.
4. **The window**: `tiny-machine -window` in rio, then tiny-windows
   inside it.
   Begun (2026-12-20), see "Step 4: the window" below: square runs on
   the screen and in rio, tiny-windows and its mouse too, under QEMU;
   the arrows move square (2026-12-21, once the clock's wrap was
   fixed: see the step's "Settled" paragraph). Recorded in test-long
   (`check-card-tiny-window`), and the network and the speaker added
   (see "Step 4's rest" below).
5. **The whole stack**, with the other plan's micro-machine.texe on
   t-IX's disk: u-IX's console, then its screen, in a tiny-windows
   window, in a rio window.
   Done (2026-12-21), by plan_nested_emulators_speed.md's work: see
   "Step 5: the whole stack" below; checked by make -C kernels/9pi
   check-card-nested, in test-long.

## Step 0: measured (2026-12-18)

On the author's Mac (M3 Pro). tiny-machine and tiny-cpu were built by
mini-ml (`mini-mk O=7` and `O=5`, `-O3`) and run in two ways: under
mini-5i, which counts their ARM instructions, and in a Linux arm64
container (Docker), which times them on the Mac's own cores. The
session is tiny-kernel's `grep.keys` (`KernelSpeed_test.sh`'s: the
kernel booted, then six command lines), 33.9 million tiny-cpu
instructions. The benchmark is tiny-ml's `interp.ml`, run by `tiny-cpu
-m 8 -s`, 178 million. Both builds give the host's output.

| what runs | tiny-cpu instr. | ARM instr. | ARM a tiny-cpu one | time on the M3 |
|---|---:|---:|---:|---:|
| tiny-machine, the session, arm64 | 33.9 M | 14.5 G | 428 | 0.99 s (host's OCaml: 0.52 s) |
| tiny-cpu, interp, arm64 | 178 M | 66.5 G | 373 | 4.3 s (host's OCaml: 2.88 s) |
| tiny-cpu, interp, arm32 | 178 M | 70.4 G | 395 | (no arm32 on the M3) |

A tiny-cpu instruction costs about 430 ARM ones, not the "tens to a
hundred" estimated above. On the M3 this hardly shows: it retires some
four instructions a cycle, and mini-ml's tiny-machine runs 34 million
tiny-cpu instructions a second, half the speed of OCaml's build. An
emulator pays for every instruction, so under mini-qemu the count is
what matters. arm32 costs 6% more than arm64 on tiny-cpu; the arm32
tiny-machine, once D1 allows it, should be about 450.

Where the 428 go (`mini-5i -prof`, then `mini-prof`):

| function | ARM instr. a tiny-cpu one | % |
|---|---:|---:|
| `TinyMachineCPU.step_in` | 123 | 29 |
| `TinyMachineDevices.ticks`, the loop around `step_in` | 85 | 20 |
| `load` (1.25 a step) | 73 | 17 |
| `inside`, the access's window (1.5 a step) | 51 | 12 |
| `decode_kept` | 47 | 11 |
| `store`, `alu`, the rest | 49 | 11 |

Start-up (the 256 MB memory filled, the disk read) is under 2%. The
cost is mostly mini-ml's code. In the loop of `ticks`, one iteration
is 81 instructions for `pc := m.pc`, `c.(time) <- m32 (c.(time) + 1)`,
`decr k`, the test of `mc.touched` and the call. Every ref and value
lives in a stack slot, loaded and stored again, and its seven
arguments are each loaded from one; each `c.(time)` checks its bounds
twice. And `step_in`, a function of another unit, is called through
its closure: its global loaded, its first field compared with the
curry function of 7 (`calls_whole`, `languages/ml/simple/Lower.ml`),
then its code called indirectly, some 8 instructions where a direct
call is one. mini-ml calls a known function directly only in its own
unit (`tick`, called by `ticks`, is a `bl`); of another unit's, it
inlines the small ones (`Lower.ml`, "inline, across units") and calls
the others as unknown. tiny-ml does more here: its `known`
(`tiny/TinyML/Opti.mli`) calls another unit's function directly, by
its interface. Registers for locals, bounds checks hoisted and direct
calls across units are general targets for mini-ml
(`docs/plans/plan_mini_toolchain_optimization.md`), and every m-IX
program would gain from them, not only tiny-machine; the slots are by
far the biggest part.

Done (2026-12-18), the author: "let's fix mini-ml to better handle
calls to known function": a toplevel function's code is a symbol of the
program (`TinyMachineCPU.f15_step_in`), given by its unit's summary with
its arity, and called directly from another unit, as tiny-ml does
(`Lower.ml`'s var_label and codes). The session: 14.48 G to 14.14 G
ARM instructions (2.4% fewer), `ticks` 85 to 75 a tiny-cpu instruction,
418 in all; on the M3, about 2% faster.

Done (2026-12-18), the author: "let's compile && and || as jumps in
mini-ml": a condition's `&&`, `||` and `not` are jumps (`Lower.ml`'s
jump, tiny-ml's jump_when), in an `if`, a `while`, a guard and an
`assert`, their boolean no longer made then tested again. The session:
14.14 G to 13.84 G ARM instructions (2.1% fewer), 408 a tiny-cpu
instruction.

What it gives under mini-qemu (about 20 million ARM instructions a
second, `docs/plans/plan_mini_qemu_speed.md`; mini-9pi's own time left
out, the machine being busy computing): some 47,000 tiny-cpu
instructions a second, 170 times slower than the 8 million the
recorded sessions are paced at. The session above would take about 12
minutes, and the u-IX phrase of `plan_micro_under_tiny.md` (764 M
tiny-cpu instructions, u-IX resumed) about 4.5 hours. A Pi 1 is about
twenty times faster than mini-qemu (`docs/notes/notes_audio.md:75`): a
million tiny-cpu instructions a second, the phrase in a quarter of an
hour. A Pi 2 or 4, or QEMU's raspi2 (installed: `make self-quick-mix`
uses it), should be faster again; none was measured.

## D1: a Bigarray, prototyped (2026-12-20)

The author asked how OCaml deals with the limit: it has the same one
on 32 bits (`Sys.max_string_length` is 16 MB there), and its answer is
`Bigarray`, a small block holding its length and a pointer to memory
from malloc, read by ocamlopt's inline code (`%caml_bigstring_get32`,
which Cstruct declares). So a fourth way for D1, taken over the three
above: "yes, prototype Bigbytes and measure tiny-machine".

- **mini-ml's stdlib**: `lib_core/base/Bigarray`, OCaml's names, an
  `Array1` of chars only (create, dim, get, set, fill): a record of its
  data and its length.
- **The runtime**: `bigarray.c`. The data is a large block (gc.c's
  `large_alloc`), its header's size the largest when the real one does
  not fit, the real one in the word large blocks keep before it.
- **The compiler**: Ir's `BigGet` and `BigSet` (1 or 4 bytes), for
  `%caml_ba_ref_1`, `%caml_ba_set_1` and `%caml_bigstring_get32`/`set32`:
  in ssa's code the same load or store as `BytesGet`, the index checked
  against the record's field 1, the bytes those of its field 0; the
  runtime's `ml_bigstring_get32`... in simple's code.
- **tiny-machine**: `TinyMachineCPU.memory`, a Bigarray, with the
  blits its devices need; OCaml, js_of_ocaml and mini-ml build the same
  code.
- **Tested**: `languages/ml/tests/runtime/bigstring.ml`, a 64 MB array
  on arm64 and arm (qemu-arm), at -O3 and -O0, against OCaml's output;
  `make test` passes.

Measured on the Linux machine (Ampere Altra), the `grep.keys` session
of step 0, both builds by the same mini-ml (the tree's, HEAD's
tiny-machine in a copy), the output the same bytes as OCaml's:

| | ARM instr. (mini-5i) | `load` a call | `store` a call | native time |
|---|---:|---:|---:|---:|
| Bytes (HEAD) | 15,542,887,537 | 57.9 | 58.8 | 3.22 s |
| Bigarray | 15,551,220,560 (+0.05%) | 53.9 | 54.8 | 3.21 s |
| OCaml's build, Bytes / Bigarray | | | | 2.06 / 2.08 s user |

An access costs 4 instructions fewer than a Bytes': its length is a
field, where a Bytes' is the header's words less the last byte's
padding. What the accesses gain, the blits lose: `disk_command`'s copies
are now loops of a byte (317 M instructions, 2%), where `Bytes.blit` was
memcpy. A blit of the runtime's (memcpy between a Bigarray and a
Bytes) would make the whole about 2% faster than HEAD; OCaml's stdlib
has none, so it would be an external of ours on both sides.

Not done: Plan 9 has no large blocks (`gc.c`, LARGE), so a Bigarray
there is still a block in the half, at most 16 MB: the large blocks
must come to Plan 9 (sbrk's memory, kept for the next one) before
step 3.

**What the arm32 build showed next.** tiny-machine built for arm runs
under qemu-arm and boots tiny-kernel from its 256 MB Bigarray (a disk
of 64 MB still fails: it is read whole into a Bytes; the 12 MB
`disk.img` itself works). But the session goes wrong: the kernel's
characters come out with their high bit set and it stops on an uncaught
exception. Not the Bigarray: Bytes and Bigarray give the same words on
arm. tiny-cpu's registers are OCaml ints holding 32-bit words (`m32 v =
v land 0xffffffff`); on 64 bits they fit, under js_of_ocaml an int is
exactly 32 bits and wraps the same, but mini-ml's int on arm has 31
bits, and bit 31 is lost. Step 0's tiny-cpu on arm gave the host's
output by luck (interp's values never reach bit 31). This is **D4**,
to decide before step 2: the registers as Int32 (a block each on arm,
unless mini-ml keeps them unboxed in a register), or a 32-bit word
split in two ints, or 32-bit ints in mini-ml for arm. Any of them
costs tiny-machine on arm; none was tried.

## D4: the registers as Int32, step 1 (2026-12-20)

The author: "shouldn't TinyMachineCPU use Int32 instead of int from the
start?", then, of keeping the registers in 64 bytes read in place,
"would be more elegant to use Int32.t array". The CPU's registers are
now an `int32 array`, and `alu`, `compare` and the direct loads and
stores work on Int32s (typed comparisons, which OCaml compiles as the
processor's). Values that cross `env` (devices, CSRs) are converted to
an unsigned int at the boundary, by `reg`/`set_reg` and `u`.

Measured on the Linux machine. Three columns use tiny-kernel's
`grep.keys` session (user seconds, best of 3 to 5). The two `tetris`
columns use `TinyMachine_bench.sh tetris`, in millions of tiny-cpu
instructions a second. Every run's output and screen were the recorded
ones.

| registers | OCaml native | native tetris | node tetris | mini-ml arm64 |
|---|---:|---:|---:|---:|
| `int array` (HEAD) | 2.08 s | 28.7 | 9.4 | 2.91 s |
| 64 bytes, `Bytes.get_int32_le` | 2.34 s (+12.5%) | 26.0 (−9%) | 7.6 (−19%) | 3.26 s (+12%) |
| `int32 array` | 2.56 s (+23%) | 23.1 (−20%) | 9.2 (−2%) | 3.26 s (+12%) |

- **mini-ml:** both forms cost the same, 12%, because every Int32
  result is a block of its own. Unboxing Int32s in ssa, as `Unbox`
  does for floats, is the way to get this back (plan_ml_speed.md, 4a's
  next step). With an array, each register write still makes a block.
- **ocamlopt:** it unboxes Int32s inside a function, but not in an
  array's element. So the array allocates at each register write.
- **js_of_ocaml:** an Int32 is a plain number, so the array costs
  almost nothing. Bytes are read a byte at a time, which costs 19%.
- `TinyMachine_bench.sh` had not run since a14249ce, which took
  `ix_core` out of tiny/'s libraries; its list is now `tiny_lib_core`,
  and `tiny_machine_unix` was added.

On arm32 (mini-ml, under qemu-arm), the session still goes wrong, now
earlier: tiny-kernel stops on its own uncaught `Invalid_argument("option
is None")` before printing anything. The CPU's words are right, but the
devices still keep their words in ints. The CSRs (`satp`'s top bit
turns the pages on, `time` and `timecmp` count to 2^32), the console's
`0xffffffff`, and the values that `env`'s load and store pass all lose
bit 31 at `reg` and `u`. Step 2 of D4 is TinyMachineDevices' CSRs and
`env`'s values as Int32s, addresses staying ints (all are under
tiny-machine's 2^28 bytes, once translated).

## D4, step 2: the devices' words (2026-12-20)

The author chose the CSRs as an `int32 array` with the time taken out
of it. TinyMachineDevices' `csr` is now an `int32 array`, read as an
unsigned int by `csr` for the flags, small numbers and addresses, and
tested as an Int32 where bit 31 matters: `paged` for `satp`'s top bit,
and `timecmp` all ones for no timer. The time is the machine's
`mutable now : int`, counted at each instruction as before, and csrr
gives it as an Int32. `env`'s load and store pass Int32 words, so a
word in memory reaches a register whole, and a device's value is an
int converted once. The console's ends of input are -2 and -1, the
words 0xfffffffe and 0xffffffff on every host.

**On arm32, the session is the host's.** tiny-machine built by mini-ml
for arm32 and run under qemu-arm (1 min 44 s) boots tiny-kernel, runs
the `grep.keys` session, and gives the same output and the same disk,
byte for byte, as OCaml's native tiny-machine (on the 12 MB disk; the
64 MB one is still read whole into a Bytes).

The cost against step 1: none. The session by OCaml native 2.50 s
(step 1: 2.56), by mini-ml arm64 3.18 s (3.26); `TinyMachine_bench.sh
tetris` 23.5 million instructions a second native (23.1) and 9.2 under
node (9.2). Against HEAD before D4, the registers' Int32s still cost
OCaml native 20% and mini-ml 9%; unboxing Int32s in mini-ml's ssa is
what would win that back.

What 31 bits still bound, from mini-analyze -bugs' int31 reports
(tiny/tests/checks/bugs.txt):
- `now` is an int: on arm32 it goes round at 2^31, not 2^32, and a
  time's distance past 2^30 (`from_now`, `calm`'s `until`) is taken
  for a time passed. A kernel that reads the time and sets `timecmp`
  sees the difference after about 2^30 instructions, two minutes of
  tiny-machine at 8 million a second.
- The page tables' `lsl 12` and the profiler's key (`lsl 32`) assume
  more than 31 bits; the physical pages are under 2^28 and the
  profile is a host's tool.

## D1 on Plan 9: out-of-heap blocks (2026-12-20)

On Plan 9 a Bigarray's data was a block in the heap's half, at most
16 MB. Now it is a large block there too (`gc.c`'s `large_alloc`, from
the break, a dead one kept on a free list to make the next in); a
large `Bytes` still stays in the half (`LARGE_BYTES`, not defined on
Plan 9), so mini-ld's doubling buffers, which ran out of memory on the
card when large blocks were on, do not come back.

The room: a mini-9pi process had 512 MB of addresses (`Exec.ustktop`
0x20000000), and a mini-ml program's two halves are 384 MB of its bss,
which left about 110 MB for tiny-machine's 256. The stack's top is now
0x3ff00000, under 1 GB: the user's page tables map those addresses
already, and 2^30 itself would be negative in the kernel's 31-bit
ints. Addresses cost nothing until a page is touched.

Why 256 MB and not 128: the self build with `tiny-build -j 4` on four
cores (plan_tiny_multicore.md), four tiny-ml at 32 MB each; one core
would fit in 128 (`TinyMachineDevices.ml`'s `memsize`). What it costs
here is RAM, not addresses: `TinyMachineCPU.memory` fills the
Bigarray with zeros, since OCaml's `Bigarray.Array1.create` does not
clear it, and so touches all 256 MB, of the Pi 1's 350 or so for the
processes. mini-ml's data is zeros already; skipping the fill there
would leave only the pages tiny-kernel touches.

Checked: make test; make self-quick-mix on the new kernel; the
Bigarray tests as Plan 9 programs under mini-5i (`OS=plan9
languages/ml/tests/run.sh 5`), also with `ML_HEAP=64`. Not yet:
tiny-machine itself on mini-9pi (mini-5i's stack is at 2 GB, so it does
not try the 1 GB layout).

## Step 2: the console's front end (2026-12-20)

`TinyMachine/mix/TinyMachineMix.ml` (about 150 lines) is tiny-machine on
Plan 9: `mini-mk O=5 OS=plan9` links it as `tiny-machine` (tiny/mkfile's
`FRONT`; its link now takes `$LDH`, `-H2` there). It has the console,
the disks (`-d`, read whole, each block written back) and `-cores` in
turns; no window, speaker or network. D2 became a reader process: it
waits on the console and copies the keys into a pipe, and the machine
looks at the pipe's length every 16K instructions, reading only when
it is not 0. Plan 9's pipestat gives the bytes waiting as an end's
length; mini-9pi's Devpipe gave 0, and now gives them too.

On the way:
- lib_core's Plan 9 `Unix` lacked `chmod`, `rename` and `link`, which
  TinyLibSystem names: the first two are a wstat now (rename within a
  directory, EXDEV across, as Plan 9 renames), link fails with ENOSYS
  as the sockets do (`languages/ml/tests/plan9/unix_calls.ml`).
- The zero fill of the memory is skipped where the backend's
  Bigarray starts as zeros: lib_core's `Sys` gains OCaml's
  `backend_type`, `Other "mini-ml"` (js_of_ocaml's is `Other
  "js_of_ocaml"`, its typed arrays zeros too). Under mini-5i the echo
  test's machine starts in 0.7 s: its 256 MB are not touched.

Checked: the Plan 9 tiny-machine under mini-5i runs
`TinyMachine_tests/echo.s` with its input (the console read whole, the
halt); the front end built by OCaml (dune's TinyMachineMix.exe) runs
a tiny-kernel session with two disks as TinyMachineMain.exe does; the
mini-ml arm64 tiny-machine, now without the fill, gives the same
session and the same disks, byte for byte, as OCaml's. And the Plan 9
tiny-machine under mini-5i boots tiny-kernel with its two disks
(`boot.img`, `disk.img`, `src.img`), runs `echo hello from Plan 9`
typed on its console, and halts: the same lines as the host's
tiny-machine, in about 40 minutes at mini-5i's 6 million ARM
instructions a second on this Linux machine.
Not yet then: the console's pipe on mini-9pi itself (step 3, below).

## Step 3: the card (2026-12-20)

t-IX now runs in m-IX. The top mkfile builds tiny/ on Plan 9 too, where
tiny/mkfile's `PROGS` is tiny-machine alone (7 s). mini-9pi's card has
it in `/bin` (`CARD_tiny`), and t-IX's image and disks, as tiny/'s
`make images` made them, in `/usr/pad/tiny` (`CARD_TINY`, 22 MB; the
disks at their smallest, 12 MB and 8, written back there). The web
page's card leaves them out. At the card's rc:

    % cd /usr/pad/tiny
    % tiny-machine -d disk.img -d src.img boot.img
    tiny-kernel: TinyKernel.ml, 223 MB for 16 processes, 1 core
    tiny-kernel: / on a disk of 12288 KB, 1 snapshots in /dump; /src on a disk of 8192 KB
    $ echo hello from t-IX
    hello from t-IX

Under QEMU on this Linux machine, tiny-kernel's banner comes 87 s after
QEMU starts on the Pi 2 (1 GB) and 94 s on the Pi 1 (512 MB, which is
enough: the machine's 256 MB are touched only as tiny-kernel uses
them). The keys typed at t-IX's prompt went through the reader process
and the pipe, so Devpipe's length works on the real kernel.
`make -C kernels/9pi check-card-tiny` runs that session under QEMU and
compares the console with `kernels/9pi/tests/session-card-tiny`; make
test-long runs it.

## Step 4: the window (2026-12-20)

`tiny-machine -window` shows the machine's screen in m-IX
(`TinyMachineMixWindow`, by lib_graphics). Every 0.1 s it compares
the machine's 1024x768 screen with what it last showed, in bands of 8
rows. Each band that changed goes through the 256 colours into an
r8g8b8 image, a `load_sub` for each band, and the image is then drawn
in the window. The loop waits on the mouse, the keys and a 20 ms tick
from `Source.timer`, because mini-ml's threads read the mouse and the
keys only while the program waits. Between two waits the machine runs
what its rate (`-rate`, millions a second) owes since the last one,
with at most 0.25 s owed and at most 20 ms run. The window's keys are
the console's: the arrows are bytes 128 to 131, as on the other hosts.
Console output still goes to the console, and makes the next frame
redraw all the bands.

lib_graphics stands on m-IX's lib_core, while dune's tiny programs
stand on tiny_lib_core, and both define the same modules (`Exit`...).
So plan9/ has no dune file, and only mini-mk builds it (`mini-mk O=5
OS=plan9`). tiny/mkfile compiles the six lib_graphics units it needs
into `$D/graphics`, as Smalltalk's window does for its program. The
Plan 9 tiny-machine went from 689,792 bytes to 821,040 (+19.0%).

Under QEMU (Pi 2), on the card, `tiny-machine -window -d disk.img -d
src.img boot.img` boots. `echo hi` typed through the serial line is
answered on the console, and `square` draws its game at the screen's
top left, with its clock running. Notes:

- `square &` does not give the prompt back: t-IX's shell keeps the
  program in the foreground, which a first try took for a hang.
- mini-rio's attach has no "new" spec, so the screen is the current
  window's (here the whole screen: no rio was running).

2026-12-21, in rio (graphics.py's steps under QEMU, Pi 1): a window
swept, tiny-machine run in it, then `windows` at t-IX's prompt, a
tiny-windows window made with the mouse (its menu, a sweep), and
square in it. The window works with rio's mouse and keys. Found and
fixed on the way:

- The colours: r8g8b8 is a 24-bit word from its high byte down, so a
  pixel's bytes in memory are blue, green, red; red and blue were
  swapped (square's blue bar showed red).
- The frame's cost, measured: comparing the 786 KB takes about 32 ms;
  a frame that changed took 260-930 ms, because the whole picture was
  drawn, which the draw device converts pixel by pixel (about 2 s for
  all of it). Only the rows from the first changed band to the last
  are drawn now: 47-110 ms. A comparison by 32-bit words was 3 times
  slower under mini-ml (95 ms: the int32s boxed), so it stays by
  bytes. A store's range check in the CPU would avoid the comparison,
  but it would cost every host on tiny-cpu's hot path.
- Rio repaints a window's text when its program writes there, and the
  picture then comes back only where it changes: tiny-machine's own
  stderr must stay quiet with -window (the console's output already
  redraws all).

Not settled: square's arrows. Their bytes reach tiny-machine right
(239,128,146 for right, 239,160,128 for down: lib_graphics' runes), but
square was not seen to move. Under QEMU's Pi 1, square shows some 9
minutes after tiny-machine starts, and the sessions' arrows came before
it, or once in tiny-windows right after it. A longer session, QEMU's Pi
2 or a real Pi should tell.

Settled (2026-12-21): the machine stopped for good 134 s into its own
time. tiny-machine -keys file (with -window) writes the key bytes the
window gave the console and those the machine read, once a second when
they change; with -keys '#c/cons' they reach QEMU's serial line. In rio
on QEMU's Pi 1, square's arrows were given and never read, and square's
clock stood at 133 s. Under mini-ml on arm an int has 31 bits, so the
machine's clock mc.now, a count of instructions, wraps at 2^30: 134 s at
8 million a second. The window's loop ran the machine while
mc.now < mc.now + due, which is false for good once mc.now + due
wraps. It now counts down the instructions it is due, each step's
measured by the clock's difference cut to 32 bits
(TinyMachineMix.ml). The same session then read all 10 key bytes and
the arrows moved square, its clock past 449 s. The console's loop
compares no times and was not affected. tiny-kernel's timer, though,
compares mc.now with its timecmp (TinyMachineDevices, ult): it may
misfire at the wrap on 31 bits, for D4's Int32 work to settle.
- The recorded check came later (2026-12-21, below).

## Step 4's rest: the check, the network, the speaker (2026-12-21)

The window's check, `make -C kernels/9pi check-card-tiny-window`, in
test-long: graphics.py's session of rio, a window swept, tiny-machine
-window -keys '#c/cons' in it, square and three arrows. It wants the
last "keys:" line "10 given, 10 read", and square's window, but its
clock, as recorded: an MD5 of that rectangle of the last screen only
(kernels/9pi/tests/region_md5.py), since square's clock and
tiny-machine's lines in the rio window change from run to run. About
25 minutes under QEMU's Pi 1.

-net dir: the wire's other end on m-IX, TinyMachinePeer with its
documents dir's files, as on Unix. The code that answers from a
directory (the files, Gopher's menu, kept pages, put's files) was in
TinyMachineMain.ml's run; it is now host/TinyMachineFiles.ml, for both
front ends. m-IX has no -net-out, -net-forward or pictures: their
helper (tiny-machine-fetch, tiny-machine-socket) is a Unix program. The
card has /usr/pad/tiny/www (hello.txt, il.txt of tiny/tests/www), and
check-card-tiny runs tiny-machine -net www and gets both.

The speaker: the machine's samples (a signed byte each, 8,000 a second)
go to mini-9pi's /dev/audio (16 bits, two ears, 44,100 a second), each
byte as 5 or 6 pairs. /dev/volume's speed could be 8,000 instead, but
it is the board's, for every program. /dev/audio opens on the Pi 1 only,
and not under QEMU (no PWM): there the machine plays to no one. So no
check hears it: mini-qemu has the PWM and records a WAV, but runs
tiny-machine some 25 times slower than QEMU. A real Pi 1 should.

## Step 5: the whole stack (2026-12-21)

u-IX runs inside t-IX inside m-IX, at the console and in rio. It was
done by docs/plans/done/plan_nested_emulators_speed.md's session, whose
note, docs/notes/notes_nested_emulators.md, is the map of the levels,
their builds and their commands; this plan keeps only what it adds to
the steps above.

- The card (`make card NESTED=1` in kernels/9pi, or `make run-nested`
  and `make run-window-nested` at the top) has tiny-machine-jit, `t-ix`
  (tiny/TinyMachine/mix/t-ix.rc: t-IX booted by tiny-machine-jit -jit,
  -nojit for the interpreter, its other options tiny-machine's) and
  u-ix.img, t-IX's root disk with u-IX on it (micro/tix_disk.sh):
  micro-machine.texe, u-IX booted natively and saved at its console
  and at its screen, and `u-ix` in t-IX's home, which resumes one.
  u-IX is not booted on t-IX: that takes hours there.
- Two speed-ups make it usable, both of the other plan: tiny-machine's
  JIT (tiny/TinyMachine/jit/), which runs tiny-cpu's code as arm's,
  and micro-cpu (tiny/TinyMachine/micro/), tiny-kernel's microcpu
  system call, by which tiny-machine runs u-IX's code itself with
  micro's Machine.ml instead of micro-machine interpreting it on
  tiny-cpu. A u-IX phrase on t-IX on mini-9pi under QEMU's Pi 1: 84 s
  without micro-cpu, 29 s with it.
- From mini-9pi's prompt on the Pi 1: `t-ix`, then `u-ix`, then
  `1 + 2`: 43, 22 and 16 s under QEMU; 280, 285 and 366 s under
  mini-qemu. In rio, `t-ix -window` and then `u-ix -window` draw
  u-IX's screen in t-IX's, in a rio window: seen under QEMU, not
  recorded.

Checked by `make -C kernels/9pi check-card-nested` (test-long): on the
NESTED card under QEMU's Pi 1, rc's `t-ix`, then `u-ix` at t-IX's
prompt and `1 + 2` at u-IX's, the console as recorded
(tests/session-card-nested), u-IX answering `- : int = 3`: about 2
minutes once the card is built, 3 with its build.

Not done yet:
- The same in rio (`t-ix -window`, `u-ix -window`), recorded as
  check-card-tiny-window is of step 4.
- The real Pis (the other plan's step 2), and the JIT on the Pi 2's
  card, the main target ("mix running under a pi2").
- tiny-kernel's timer near the clock's 31-bit wrap (step 4's
  "Settled" paragraph), for D4.

## How it is tested

- Step 1: the existing tests of mini-ml, and a program allocating a 64
  MB `Bytes` run under mini-9pi.
- Step 3: in `make test-long`, `make -C kernels/9pi check-card-tiny`:
  mini-9pi under QEMU runs tiny-machine -net www to tiny-kernel's
  prompt, then `echo` and two `get`s; the console is compared with a
  recorded one. About 2 minutes, too slow for the lite tests.
- Step 4: in `make test-long`, `check-card-tiny-window` (above), about
  25 minutes. The speaker is not checked.
- The host's front ends and the browser's are unchanged; their tests
  prove it.

## What to expect of the whole stack

Both steps 0 are now measured. Each level of interpretation costs
hundreds of times: under mini-qemu, tiny-machine runs about 47,000
tiny-cpu instructions a second, and micro-machine under it about 200
of its own (some 240 tiny-cpu instructions each). A u-IX phrase would
take hours, a boot from source (411 M u-IX instructions) weeks. So
the whole stack is a demonstration of the console, on a saved u-IX
image (the other plan's D4), and on QEMU or a real Pi rather than
mini-qemu, where the same stack would be some tens of times faster.
On the host's tiny-machine, u-IX under t-IX is usable; under m-IX, it
shows that it works.

(2026-12-21: this was the estimate with every level interpreting the
next. With tiny-machine's JIT and micro-cpu, a u-IX phrase on t-IX on
m-IX takes 16 s under QEMU's Pi 1 and about 6 minutes under mini-qemu,
on a saved u-IX: see "Step 5: the whole stack".)
