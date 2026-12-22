# Stage 8: u-IX under t-IX

The goal: micro-machine, built by tiny-ml, runs on tiny-kernel, and u-IX
boots inside it, on the console and then in a window of tiny-windows.
One system is shown running inside the other. It is the first step of a
longer stack, Linux, then mini-qemu, mini-9pi, tiny-machine, tiny-kernel,
micro-machine and u-IX, whose second step, t-IX under m-IX, has its own
plan: `tiny/docs/plans/done/plan_tiny_under_mini.md`. "Under t-IX" is stage
8 of `plan_micro_ix.md`, optional there; the author asked for it on
2026-12-09.

The facts below come from the sources as of that date, with the file
and line they were read from.

## What has to change, and why

micro-machine is 727 lines of OCaml in four files: `Machine.ml` (423,
the machine), `MicroMachine.ml` (145, the command line), `Display.ml`
(107, the window and the events) and `Opcode.ml` (52). It is written
for the host's OCaml, and five things in it are beyond tiny-ml or
t-IX's library:

1. **The words are 32 bits, tiny-ml's ints are 31.** A word of the
   machine is kept in a host int, sign-extended from 32 bits
   (`Machine.ml`, `get`, `set`, `of_int`), so u-ML's int is 31 bits
   (n is the word 2n+1). tiny-ml's int is 31 bits itself (`max_int` is
   1073741823, `tiny/TinyLibCore/Stdlib.ml:84`) and refuses wider
   constants, such as the `0x7fffffff` of `Lsr` (`Machine.ml:335`). A
   word does not fit in a tiny-ml int.
2. **Memory accesses use Int32 and compiler primitives.** `get32` and
   `set32` are `%caml_bytes_get32u` externals; tiny-ml's Int32 is made
   of 16-bit pieces and has no multiplication (`Int32.mli:1-8`), and
   its Bytes has no int32 accessors and no `fill`.
3. **The host is reached through Unix.** Display.ml runs
   tiny-machine-window over pipes and waits with `Unix.select`;
   MicroMachine.ml reads `Sys.argv`; Machine.ml uses channels
   (`open_in_bin`, `seek_out`, `input_char stdin`) and `Sys.file_exists`.
   t-IX has none of these: its programs use `TinyLibSystem` (files,
   console, `ready fds timeout`, `millis`, the draw and mouse files,
   `tiny/TinyLibSystem.mli:144-310`).
4. **A few constructs tiny-ml lacks**: a label (`~cloexec`), an
   or-pattern that binds a name (`Failure m | Sys_error m`,
   `MicroMachine.ml:126`), `Queue`, `List.concat_map`,
   `int_of_string_opt`.
5. **The screen's pixels are not t-IX's.** u-IX draws RGB 3-3-2
   (`micro/docs/machine.md:156`); a t-IX image indexes Plan 9's 256
   colours (`tiny/docs/manuals/t-ix.md:363,898`). And u-IX's screen is
   1024 by 768, the whole of tiny-machine's.

What does not change: u-IX itself. Its boot image, its disk and its
programs are the same bytes on both hosts, which is how the tests will
check this stage (below).

## The author's decisions (2026-12-09)

"D1: ok. D2: ok. D3: count apart. D4: ok", and: "let's focus on u-IX
under t-IX for now [...] (we can do t-IX under m-IX later)", "let's
write just the plan and measure for now; no code yet".

So: u-ML's int becomes 30 bits (D1); the host's boot image first, then
micro-ml.texe (D2); each host's front end counted apart from u-IX's
7,000 (D3); a saved image (D4). The decisions as they were proposed:


**D1. The width of a word (the one that matters).** Two ways:

- **u-ML's int becomes 30 bits** (recommended). The machine keeps words
  to 31 bits, sign-extended, so a word fits a tiny-ml int as it fits
  an OCaml one, and both hosts run the same machine. u-IX's own code
  barely notices: Snake's random numbers stay under 65,537, Hashtbl
  masks with `0x3fffffff`, Files reads lengths and sector numbers
  byte by byte (`micro/kernel/Files.ml:24`, all small). What changes:
  `machine.md`, `language.md` ("an int is 31 bits"), the `Lsr`
  constant, the corpus' test of max_int (`tests/corpus/garbage.ml`),
  and any expected output that prints a large int. A few lines, and
  an audit of u-IX for products that overflow 30 bits.
- **The machine emulates 32-bit words on a 31-bit host**, as two ints
  or through tiny's Int32. u-ML keeps its 31 bits, but every
  arithmetic instruction gets slower and the machine has two
  implementations of its words.

**D2. Where the boot image is made.** The boot image is micro-ml's
output (`micro/host.sh`, `boot_image`). Either the host makes it and
the image goes to t-IX's disk (simplest), or micro-ml is built by
tiny-ml too, and t-IX makes u-IX from its sources (`micro-ml.texe`).
The second is the stronger demonstration, and micro-ml is u-ML,
already a tiny-ml subset (`plan_micro_ix.md`'s rule that every u-ML
file is also a tiny-ml file). Recommended: the host's image first, then
micro-ml.texe as a step of its own.

**D3. Do the t-IX front end's lines count in u-IX's 7,000?** The
machine is already over its 500 (793 lines). The front end for t-IX is
a port, as tiny-machine's `TinyMachineWeb.ml` is to the browser. My
proposal: the machine's core is u-IX's and counts; each host's front
end (Unix, t-IX) lives in its own file and counts apart, as `make loc`
shows today for the machine's tests.
(2026-12-20: changed with the rest of ix, one target counted for each
system: Unix's front ends count, `unix/` and `host/`; t-IX's and the
web page's stay apart. See docs/loc.md's row of that day.)

**D4. A saved image, to skip the boot's compiling.** u-IX boots by
compiling every module from source (the image holds only micro-ml, the
loader and the toplevel). That costs a few seconds natively, but under
t-IX the cost is about a thousand times more (t-IX building itself is
about 1000 times slower than the same tools on the host,
`tiny/docs/plans/plan_tiny_self_speed.md:53`): close to an hour. And
inside m-IX, a hundred times more again. The fix is general and small:
micro-machine writes its memory and registers to a file when told
(`-save f`, or an instruction u-IX calls once its init is loaded), and
starts from such a file (`-resume f`), as a Smalltalk image does. The
booted state is then a file, made once by any host. Needed for the
stack of the other plan, useful here. Proposed as step 5, with the
author's agreement: it is a new feature of the machine (about 30
lines), not only a port.

## Step 0: measured (2026-12-09)

On the author's Mac (Apple silicon), with a counter added to
micro-machine's run loop for the measure and taken out after (no code
kept, as asked):

| what u-IX does | micro-machine instructions | native time |
|---|---:|---:|
| boot to the console (the library, the kernel's drivers, graphics, interface, applications, compiled from source) | 411 M | 3.2 s |
| the phrase `1 + 2` at the console | 0.44 M | 3.5 ms |
| boot to the screen (System, Tool and Log drawn) | 452 M | 3.6 s |
| one click opening Help.md in a viewer | 23 M | 0.18 s |

So micro-machine runs about 127 million instructions a second natively.
The same boot and phrase give the same counts with `-m 8` as with `-m
64`: u-IX's boot does not fill 8 MB, and the collector never runs. A
`tiny-lk -a 12` is enough for micro-machine.texe (8 MB of u-IX's memory,
the 2 MB disk, the machine's own data).

tiny-machine's rate, by the benchmark closest to micro-machine
(`languages/ml/tests/bench/interp.ml`, an interpreter's loop, built by
tiny-ml as `languages/ml/tests/speed.sh` does and run by `tiny-cpu -m
16 -s`): 193 million tiny-cpu instructions in 2.96 s, so 65 million a
second when tiny-cpu runs alone. tiny-kernel's tiny-machine paces it at
8 million a second, 20 with a window, unless `-rate` raises it
(`TinyMachine.ml:389`). (The native build of the same benchmark runs in
under 3 ms, process start included, too short for a ratio.)

The cost of one micro-machine instruction in tiny-cpu ones, from what
`Machine.step` does (`Machine.ml:248`): two words read to fetch the
opcode and its operand, and two or three more for the operands and the
stack; plus the dispatch. A word read byte by byte in tiny-ml (four
`Bytes.get`s with their checks, the shifts and the sign) costs some 25
to 30 tiny-cpu instructions, so a step about 150 to 200. With a word
read as one load (a primitive of tiny-ml's, see "Making it faster"),
about 50.

## What to expect

At tiny-cpu's full rate (65 million a second, `-rate` raised):

| | words read byte by byte (~170 a step) | a word in one load (~50 a step) |
|---|---:|---:|
| micro-machine's rate | 0.4 M a second | 1.3 M a second |
| boot to the console from source | 18 minutes | 5 minutes |
| `1 + 2` | 1.1 s | 0.3 s |
| boot to the screen | 19 minutes | 6 minutes |
| a click opening a page | 60 s | 18 s |

At tiny-machine's paced rate (8 or 20 million), three to eight times
slower. The console is usable once booted; the boot needs the saved
image (D4); the window is a demonstration, not a place to work, unless
the machine gets faster. (Estimates of 2026-12-09; the times measured
after tiny-ml's changes are at the end of "Making it faster".)

## Making it faster

Each is general, and helps more than u-IX:

- **A word of a Bytes in one load**: tiny-ml has no `Bytes.get_int32_le`;
  a primitive reading 4 bytes as a 31-bit int (tiny-cpu loads words)
  in TinyLibCore and tiny-ml, used by micro-machine, and by any t-IX
  program that reads a binary format (tiny-machine's own disks,
  tiny-ar, tiny-lk). About three times faster here.
- **The saved image** (D4): the boot's 411 M instructions once, on the
  host, not at each start.
- **Fewer redraws in u-IX**: a click redraws whole viewers; 23 M
  instructions is mostly drawing. Worth measuring natively first.
- **tiny-arm64** (`tiny/TinyMachine/compat/`) already runs tiny-ml's
  images on the host at about 1.7 arm64 instructions per tiny-cpu one,
  but outside tiny-kernel: a measure of the code, not this demonstration.

Done (2026-12-11 and 12), each in tiny-ml or its runtime, so every t-IX
program gains. The measure: u-IX's fact.img run by the same
micro-machine (its sources of 2026-12-11, frozen, before the classic
machine's steps) on tiny-kernel, `tiny-machine -prof`, in tiny-cpu
instructions, the kernel's included:

| change | where it saved | all instructions |
|---|---|---:|
| before | | 579.1 M |
| `Bytes.set` inline, as `s.[i]` (Opti's index, 06fd3633d) | the stores of words, byte by byte | 494.9 M |
| `Bytes.make` filling a word at a time (runtime's `ml_string_make`, c5f460127) | the 6 MB of u-IX's memory: 33.6 M to 8.4 M | 467.2 M |
| a match on 4 or more constructors through a table (Opti's switch, a041d9206) | `Machine.step`: 96.0 M to 52.8 M; the kernel 59.7 M to 55.5 M | 420.0 M |

Then the word primitive above, on the classic machine of step 2
(5d5ec3e8f, whose untagged ints made the same run 509.0 M): tiny-ml's
runtime's `ml_bytes_get_word` and `ml_bytes_set_word`, one load or
store inline, declared as externals by `micro/machine/tiny/Word.ml`
(not in `Bytes`, which stays OCaml's subset), so inline in `get` and
`set`. `load`, `store` and `word`, 202.3 M, gone; `get` and `set` 87.8 M
to 99.4 M: 509.0 M to 302.0 M.

Then, the author: "lets do it" to tiny-ml's code made cheaper, on the
same frozen machine and fact.img (2026-12-12):

| change | where it saved | all instructions |
|---|---|---:|
| the word primitive (above) | `load`, `store`, `word` gone | 302.0 M |
| a condition as jumps, a clause's constructor not tested again (Opti's branch, a11e7d23e, eadeedd21) | a bool made then tested, 5 instructions a comparison | 277.6 M |
| an annotated parameter its own slot (4a7aeb18e) | a copy of `m` and `a` at each word | 261.4 M |
| the load unchecked when the caller checked (ef1872624) | `get`'s second bounds check | 249.2 M |
| a match's clauses sharing their slots, `Array.length` inline (a4facbc87) | `step`'s 59 slots zeroed at each call: 59.4 M to 43.0 M | 221.7 M |
| a call's arguments moved, not spilled and loaded (678818fb0) | 6 memory accesses a call | 212.0 M |
| small functions made where they are called (Opti's inline, e85970f62) | `get`, `set`, `push`, `pop` inside `step`; micro-machine.texe 230 KB to 281 KB | 164.9 M |
| an inlined call's name arguments not stored (83fd8fd85) | a store and a load an argument | 157.3 M |

From 509.0 M, 69% fewer, for about 420 lines of tiny-ml (4,715 to
5,130) and 50 of its runtime. A u-IX instruction, 680 tiny-cpu ones
in the morning, is about 340. t-IX gains too: tiny-kernel's recorded
sessions 11% to 12% fewer instructions, tiny-ml's benchmarks (built
by tiny-ml, `tiny-cpu -s`) interp 49% fewer, fib and tak 18%, sched
12%, maps 9%, matrix 4%. Then the author stopped there: what is left
in the code needs a register allocator (a computed argument still
stored and loaded once, the bounds checks), against tiny-ml's budget.

Measured after, on the machine of the classic-machine plan's end
(aff4e97c0, not the frozen one), on tiny-kernel at tiny-machine's
full rate (no window: about 20 M instructions a second on the
author's Mac), the states saved natively as `tiny_long.sh` saves them:

| session | u-IX instructions | tiny-cpu instructions | time |
|---|---:|---:|---:|
| tiny-kernel's shell, alone | | 18 M | 1 s |
| the console resumed, `Utils.wc (Utils.cat "micro/tests/corpus/hello.ml")` answered | 12.8 M (0.1 s natively) | 6,575 M (the pipe's: see below) | 319 s |
| the window resumed and drawn | | 1,368 M | 61 s |

With a window, tiny-machine is paced at 20 M a second, so about as
fast: the screen in a minute, a phrase of 13 M u-IX instructions in
five. Of the console's 6,575 M: `step` 3,523 M (275 a u-IX
instruction), tiny-ml's collector copying (`mlsys.copy`) 1,636 M, 25%,
the kernel 535 M. The collector is the next thing to look at, and
t-IX's own: it copies its live data at each collection, u-IX's 6 MB
of memory with it; a block that big kept out of the copied heap, or
fewer collections, would help any t-IX program with a big buffer.

Then the author: "let's look at the collector copying u-IX's memory".
First the measure, which was wrong: the console above was typed into
tiny-kernel's shell through the host's pipe, so its length depended
on the host's timing (the same run 858 M, then 4,578 M), and so did
the 6,575 M. Typed from an events file at 20 M instructions instead,
as the window's session is, it gives the same count every time. With
the u-IX of 2026-12-13 (641471885's micro/) for all, and tiny/ at
each step, the phrase in tiny-cpu instructions:

| tiny/ at | all | `step` | the collector's copying |
|---|---:|---:|---:|
| before these (83fd8fd85) | 1,799 M | 816 M | 398 M |
| an inlined call's primitive argument the primitive (c07651743); the runtime's strings copied a word at a time (205b86d88: the 6 MB state's reading, some 260 M to 57 M); a closure given all its arguments at once when its arity is theirs (Opti's apply, f4bb6014f, as OCaml's caml_applyN: tiny-ml's benchmark sched 27% fewer) | 1,463 M | 813 M | 354 M |
| big strings out of the copied heap (below) | 852 M | 586 M | 26 M |

The first of the three mattered on the frozen machine, whose `arith m
( + )` made a partial closure at each u-IX addition (natively it
allocates nothing: 1,920 minor words for the phrase), but this u-IX's
machine no longer gives it the work; its commit's figures were the
pipe's. `step` is lower with the big strings because u-IX's run is
shorter: it does less while waiting.

Big strings: a collection copied all that was live, some 14 MB here
(u-IX's memory, its disk, the state read), at each collection. Now a
string of 64 KB or more is in its own area, never moved: marked when
a collection reaches it (strings hold no values: nothing scanned),
the others freed after, free chunks joined, the first that fits
taken, a collection first when none does, the halves when still none
(tiny-ml's runtime, `ml.c`'s BIG). The area is a third of a heap of
4 MB or more (`mlsys.c`: a program linked with a big `tiny-lk -a`),
taken from the halves at the first big string, so a program that
makes none, or whose heap is smaller, has as much room as before;
tiny-kernel's sessions 0.1% to 0.3% more, the size's test at each
string made. `bigs.ml` tests both ways.

Then the window's pace: 20 M a second was the web page's, not the
host's (unpaced, tiny-machine ran this session at about 72 M a second
on an M3 Pro). Now, with a window and no `-rate`, tiny-machine
measures its CPU alone for 150 ms at the start and runs 60% of that,
said on stderr (a9e16660c: 36 to 56 M on the author's Mac, under
load). Programs keep their pace: tiny-kernel reads the rate once, at
its boot, and makes its tick 2.5 ms of it, and the machine sleeps when
it is ahead, so its time stays the host's; a game counting frames
falls as fast on any host. Recorded sessions keep their 8 M.

Then `step`, profiled by address: it ran 2.19 M times in this session
(not the 13 M u-IX instructions the earlier figure assumed), some 270
tiny-cpu instructions each, 128 of them before its own case. The
cost was tiny-ml's, not the machine's, and two passes of -O3 cut it
(ca667c06b):

- tuple: `let w, x, next = if ... then (...) else (...)` made no block
  any more, its parts computed into their slots (35 instructions);
- shift: `x asr 8` one shift-immediate and one tag, not the count
  loaded and untagged.

| tiny/ at | all | `step` |
|---|---:|---:|
| big strings out of the copied heap | 853 M | 587 M |
| tuple and shift (ca667c06b) | 764 M | 518 M |

tiny-kernel's tetris 2.6% faster with them. Over these days, then,
the phrase from 1,799 M to 764 M instructions, and in a window from
about 90 s (at 20 M a second) to about 17 s (at some 45 M).

Stopped there, the gains getting small for tiny-ml's lines: what is
left of `step`, some 237 instructions for a u-IX one, is mostly how
tiny-ml compiles a function with many lets: each one stored in its
slot and read back (registers for lets would be an allocator, beyond
tiny-ml's budget), and the slots cleared at each call (24 stores in
`step`: the collector scans them, and a slot not yet written could
hold a dead frame's value from before the last collection). Next, if
taken up again:

1. The slots not cleared by a big frame: it records the stack's
   deepest point (some 4 instructions), and a collection clears the
   stack from its top to that point, then resets it; a small frame
   still clears its own. About 25 to 30 lines in tiny-ml and `ml.c`,
   some 10% of `step`, and any t-IX function with a big frame.
2. `arith m ( + )`'s closures called at each operation
   (`Machine.f37_fun`, 28 M, 3.7%): inlining with a known function
   argument. Machine no longer makes these calls (2026-12-15:
   `Machine.binary`, one match, the boot 5% faster natively too, where
   OCaml without flambda called them through caml_apply2); the
   inlining would still help any other code that passes a function.
3. `Word.word` called, not inlined (12 M and its calls): a small
   function of another unit inlined, its body in its `.tmi`.

Two levels of emulation stay: each tiny-cpu instruction is the
host's work too. Much less than this would be a different design,
u-IX's code compiled ahead of time to tiny-cpu, not more tuning.

## Steps

1. **Split the machine from its host** (done, 2026-12-09), as tiny-machine is split
   (`TinyMachineCPU`, `TinyMachineDevices`, and the host's
   `TinyMachine`). `Machine.ml` keeps the instructions and the memory
   and calls the host through a record of functions it is given (the
   console's read and write, the disk's sectors, the screen's show,
   the events' wait): it already has `show` and `wait` fields
   (`Machine.ml:12-31`). The Unix host is what `MicroMachine.ml` and
   `Display.ml` do today. Native behaviour unchanged; the tests prove
   it.
2. **D1**, then the machine in tiny-ml's subset: words read and written
   byte by byte (four `Bytes.get`s and shifts, no Int32), no labels,
   the or-pattern written twice, a list in place of `Queue`. Checked by
   building it with tiny-ml on the host (`tiny-ml` is a host program
   too), before anything runs on t-IX.
   Done (2026-12-09): u-ML's int is 30 bits, a word 31 (micro-ml's
   lexer refuses a wider literal; `Hashtbl`'s mask and `garbage.ml`'s
   biggest int follow). A word's load and store are each host's:
   `micro/machine/Word.ml` with OCaml's primitives, `tiny/Word.ml` byte
   by byte; Machine.ml and Opcode.ml build with tiny-ml. The labels,
   the or-pattern and `Queue` are in MicroMachine.ml and Display.ml,
   the Unix host, which the t-IX host replaces (step 3). The cost: in
   dune's dev profile (`-opaque`) Word is not inlined into the machine,
   whose boot to the console takes 5.0 s natively instead of 3.25; the
   author: "we can always optimize later". Done (2026-12-11), after
   the author felt clicks slower: the Unix host moved to
   `micro/machine/unix/`, whose `dune` makes its `Machine.ml` of
   `Word.ml` and the shared `Machine.ml`, Word a module in it, inlined
   again; a click in Help.md 0.53 s to 0.38 s in the dev profile, as in
   the release one (`make run` no longer uses it).
3. **The t-IX host, console first.** `MicroMachineTiny.ml`: the console
   through `TinyLibSystem`, the disk as a file read whole and written
   back by sectors (2 MB, far under KFS's 64 MB a file), the options
   from t-IX's command line. A `micro/Buildfile`, run from
   `tiny/Buildfile` as `TinyLibCore/`'s and `TinyKernel/`'s are,
   links `micro-machine.texe` (its memory asked with `tiny-lk -a 12`:
   u-IX at `-m 8` plus the disk and the machine, of the 96 MB a process
   may have, `t-ix.md:631`). On tiny-kernel: `micro-machine -m 8 -d
   /micro/disk /micro/boot.img < /micro/input`, the files put on the
   source disk by the Makefile.
   Then the rate measured under t-IX, against the table above; if
   reading words byte by byte is what costs, the word primitive of
   "Making it faster" (in TinyLibCore and tiny-ml, asked of the author
   first, as it extends t-IX's tools).
   Done (2026-12-09), with these differences: the Buildfile is
   `micro/machine/Buildfile`, beside the sources it builds, and not run
   from `tiny/Buildfile`, so that t-IX's own build stays u-IX's
   stranger; on the host, `tiny-build TINY=tiny-` in `micro/machine`
   after tiny/'s `make images`. It asks `tiny-lk -a 32`: tiny-ml's
   collector copies, so the heap holds u-IX's memory and its disk
   twice. And u-IX's memory is under 8 MB on t-IX (`-m 6`): a tiny-ml
   block has under 2^21 words (`runtime/ml/ml.c`, the header `n << 10`
   in a signed word); u-IX boots in 4 MB too, the collector at work.
   `micro/tests/tiny.sh`, a job of `make test` after its t-IX build,
   runs `hello`, `fact` and `closures` of the corpus on tiny-kernel,
   their outputs the corpus's (13 s).
4. **The window.** u-IX's screen size becomes the machine's choice (the
   screen device tells u-IX its width and height, `Screen.width`, and
   the viewers already follow them): 640 by 480 in a t-IX window.
   The front end converts each row from 3-3-2 to Plan 9's palette (a
   table of 256 bytes, made once) and sends it with `TinyLibDraw`'s
   pixel rows (`d_pixels`, `TinyLibDraw.mli:107`); the mouse and keys
   come from the draw and mouse files, the ticks from `ready` with a
   timeout. tiny-windows then shows u-IX in a window beside t-IX's own.
   Done (2026-12-11), the author: "yes" to it as a demonstration, u-IX
   at 10,000 instructions a second on t-IX (a click some 30 M: close to
   an hour). The screen's size is a machine's field, set by the host
   (`-size 640x480`, 1024x768 by default), and the state saves it with
   the address of the screen last shown, so that a host resuming shows
   that screen at once (`Machine.shown`). The native boot replays an
   empty `-events` file and, with `-save`, is saved at its end: u-IX
   booted to its screen, waiting for the first event. On t-IX,
   `micro-machine -window -resume` draws the changed rows with
   `TinyLibDraw.d_pixels`, through a table of the 256 pixels to Plan
   9's nearest colours, made at the start; the keys (raw: an arrow a
   byte, 128 to 131, as u-IX's) and the mouse come by `ready`, its
   timeout the wait's. `micro/tests/tiny.sh` resumes it on tiny-kernel's
   screen, from a session's events, and compares the screen's md5 with
   the recorded one (`micro/tests/tiny/window.png`); 28 s. Not done:
   tiny-windows does not tell a program its window's size at its start
   but by an ENQ (`TinyLibGUI.window_size`); u-IX's size is the
   state's, so a window must be 640 by 480 to show it whole.
5. **D4, the saved image**, if agreed, and the console demonstration
   without the boot's wait.
   Done (2026-12-10). First the measure (step 3's "rate measured"):
   tiny-machine's profile of `fact.img` on tiny-kernel, 264,566 u-IX
   instructions in 491 M of tiny-cpu's, about 1,850 each, not the
   170 estimated, and tiny-machine at some 19 M a second: u-IX runs
   about 10,000 instructions a second on t-IX, its boot from source
   (411 M) about 11 hours (a run stopped at 58 minutes). Where they go:
   the words read and written byte by byte, 60% (`load`, `store`,
   `get`, `set`, `word`, and each `Bytes.get`'s check, a call of the
   runtime's `ml_string_get`, `length`, `wosize`); `step` itself, 360
   a u-IX instruction, its `match` over 60 opcodes compiled by tiny-ml
   as a chain of tests. Both are tiny-ml's, general: a switch's jump
   table and an inlined `Bytes.get`, or the word primitive, to ask the
   author.
   Then D4: `Machine.Pause`, raised by the host in the console's read
   at its input's end (`-save f`), stops the machine before its IO
   instruction (its operands still above sp, pc back on it);
   `Machine.state` writes the 7 registers and the memory, and
   `Machine.resume` (`-resume`) goes on from there, the IO run again
   on the new input; the disk is the host's file, as it was. Both
   hosts have them. u-IX booted natively (8 s) and resumed on t-IX
   answers a phrase in about 15 s. `tiny-lk -a 48` (the state read,
   6 MB, beside the memory). `micro/tests/tiny.sh` does it: the boot
   saved natively, resumed on t-IX with a phrase that reads u-IX's
   disk, its answer the native resume's.
6. **micro-ml.texe** (D2's second half): u-IX's image made inside t-IX.
   Done (2026-12-11), the author: "Let's do stage 8". The compiler
   (Lexer, Tree, Parser, Types, Compile, and the machine's Opcode) is
   already u-ML, so tiny-ml builds it unchanged; only the command line
   is each host's: `micro/compiler/unix/MicroML.ml` Unix's, and
   `micro/compiler/tiny/MicroMLTiny.ml` (60 lines) t-IX's, through
   `TinyLibSystem` (no `-S`: the image only). `micro/compiler/Buildfile`
   builds `micro-ml.texe` as the machine's does, Opcode.ml compiled
   from `../machine`. On tiny-kernel, from u-IX's sources copied to
   `/ix`: `micro-ml -L micro/lib -L micro/kernel -o /micro/boot.img`
   and the compiler's and kernel's files, as `host.sh`'s `boot_image`;
   the image is the host's, byte for byte (`micro/tests/tiny.sh`, the
   whole job now 73 s). So u-IX is made and run on t-IX, only its boot
   (11 hours there) still the host's, saved (step 5).

## How it is tested

- Every step keeps `make test` and the screen scenarios unchanged on
  the host: the machine is the same machine.
- A new lite job, when step 3 works: tiny-machine boots tiny-kernel,
  which runs micro-machine.texe on a small init (the library and
  `tests/corpus/hello.ml`, or the Shell phrases of `tests/boot.sh`);
  the console's output must be the native run's, byte for byte. Its
  time decides whether it is a lite job or a long one.
  Done (2026-12-12), split by their times: `micro/tests/tiny.sh`, a
  lite job, runs the corpus's hello and fact on t-IX (6 s);
  `micro/tests/tiny_long.sh`, in `make test-long` after `make -C micro
  tix`, makes u-IX's boot image there by micro-ml, resumes u-IX's
  saved console and its window (100 s, 230 s before the word
  primitive, which in `make test` was most of its 400 s).
- The network (`plan_micro_ix.md`, its step 4): `micro/tests/tiny.sh`
  also runs `micro/tests/net/Get.ml` with `micro-machine -net`, its
  pages tiny-machine's `-net micro/tests/net/www`; the output is the
  host's (`tests/net/get.expected`).
- Step 4: the doc scenario's events replayed under t-IX at 640 by 480
  give the same screen as the host's machine at that size (its md5).

## Lines

The port is mostly moves: step 1 about 40 lines changed, step 2 about
30, the t-IX front end about 150 (console 60, window 90), the
Buildfile about 20. The saved image about 30 in the machine.
