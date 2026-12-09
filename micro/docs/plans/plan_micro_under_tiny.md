# Stage 8: u-IX under t-IX

The goal: micro-machine, built by tiny-ml, runs on tiny-kernel, and u-IX
boots inside it, on the console and then in a window of tiny-windows.
One system is shown running inside the other. It is the first step of a
longer stack, Linux, then mini-qemu, mini-9pi, tiny-machine, tiny-kernel,
micro-machine and u-IX, whose second step, t-IX under m-IX, has its own
plan: `tiny/docs/plans/plan_tiny_under_mini.md`. "Under t-IX" is stage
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

## The decisions to take first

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

## Steps

0. **Measure first.** Add an instruction count to micro-machine (it
   may exist as `-t`'s trace) and measure, natively: the instructions
   of a boot to the console, of a boot to the screen, of the phrase
   `1 + 2`, and the machine's rate. These numbers turn the estimates
   below into predictions.
1. **Split the machine from its host**, as tiny-machine is split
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
3. **The t-IX host, console first.** `MicroMachineTiny.ml`: the console
   through `TinyLibSystem`, the disk as a file read whole and written
   back by sectors (2 MB, far under KFS's 64 MB a file), the options
   from t-IX's command line. A `micro/Buildfile`, run from
   `tiny/Buildfile` as `TinyLibCore/`'s and `TinyKernel/`'s are,
   links `micro-machine.texe` (its memory asked with `tiny-lk -a`: u-IX
   at `-m 16` plus the machine, so about 24 MB of the 96 a process may
   have, `t-ix.md:631`). On tiny-kernel: `micro-machine -m 16 -d
   /micro/disk /micro/boot.img < /micro/input`, the files put on the
   source disk by the Makefile.
4. **The window.** u-IX's screen size becomes the machine's choice (the
   screen device tells u-IX its width and height, `Screen.width`, and
   the viewers already follow them): 640 by 480 in a t-IX window.
   The front end converts each row from 3-3-2 to Plan 9's palette (a
   table of 256 bytes, made once) and sends it with `TinyLibDraw`'s
   pixel rows (`d_pixels`, `TinyLibDraw.mli:107`); the mouse and keys
   come from the draw and mouse files, the ticks from `ready` with a
   timeout. tiny-windows then shows u-IX in a window beside t-IX's own.
5. **D4, the saved image**, if agreed, and the console demonstration
   without the boot's wait.
6. **micro-ml.texe** (D2's second half): u-IX's image made inside t-IX.

## How it is tested

- Every step keeps `make test` and the screen scenarios unchanged on
  the host: the machine is the same machine.
- A new lite job, when step 3 works: tiny-machine boots tiny-kernel,
  which runs micro-machine.texe on a small init (the library and
  `tests/corpus/hello.ml`, or the Shell phrases of `tests/boot.sh`);
  the console's output must be the native run's, byte for byte. Its
  time decides whether it is a lite job or a long one.
- Step 4: the doc scenario's events replayed under t-IX at 640 by 480
  give the same screen as the host's machine at that size (its md5).

## What to expect of the speed

These are estimates, to be replaced by step 0's numbers. tiny-ml's code
is 1.6 to 6 times slower than mini-ml's in instructions
(`plan_tiny_ml_benchmarks.md:42-63`), and tiny-machine runs 40 to 170
million of its instructions a second on the Mac
(`plan_tiny_self_speed.md:84,442-446`), while its window paces it at
20 million unless `-rate` says otherwise (`TinyMachine.ml:389`). An
interpreter's instruction costing some tens of tiny-cpu instructions,
micro-machine under t-IX would run around a million of its own
instructions a second: phrases in a second or so, a screen's redraw in
several, and the boot from source in tens of minutes, which is why D4
matters.

## Lines

The port is mostly moves: step 1 about 40 lines changed, step 2 about
30, the t-IX front end about 150 (console 60, window 90), the
Buildfile about 20. The saved image about 30 in the machine.
