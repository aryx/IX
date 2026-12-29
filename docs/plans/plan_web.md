# Plan: ix in a web page (`machine/raspberry/`, `machine/`, `kernels/lib_machine/`, `lib_playground/platforms/`)

The author (2026-10-10): "how hard would it be to make the whole IX
OS testable from the web? To have IX in the browser, like copy.sh/v86
allows also other operating systems. We already have a raspberry pi
emulator in OCaml, and when using the playground, we can use jsoo and
the ~/playground managed to compile lots of things to js to get the
games played directly on the web". Then: "using mini-pi -q has been
definitely a better experience, because mini-qemu is still slow,
especially for graphics stuff, so we need to find a better solution
there"; "but hopefully we could use on the web the graphics stack of
the web for some things"; "the ~/playground/ experience can probably
be useful, and the web and webgl platform in ~/playground/playground/";
"ideally we would put the card.img somewhere in ~/github/assets/ and
it would be loaded from the emulator compiled to js and running from
the web". Of the routes below: "I like your plan and suggestions".
Then: "ideally we also make tiny-machine working on the web! booting
tiny-kernel and tiny-programs and graphics and tiny-window".

What remains for tiny-machine's page (stage 0, and stage 2's part on
it) is in done/plan_tiny_web.md.

This is plan_pi.md's phase H' ("the web: mini-qemu by js_of_ocaml, a
Pi1 in a page"), postponed there, taken up here and made larger.

**The short answer: a page that boots ix is a few hundred lines; a
page that is pleasant to use is the real work, because the emulator
compiled to JavaScript is about a third of the speed of the one found
slow.** So four stages: the plain port first (cheap, and it gives the
browser's own number and the card's loading, which every later stage
needs), then either a faster interpreter or a kernel that is itself
JavaScript, with the web drawing its pixels.

## What was measured

`machine/tests/bench_js.sh` (run 2026-10-10, js_of_ocaml 6.2.0 with
`--opt 3`, node 18.19.1, OCaml 4.14.2): mini-5i linked as bytecode,
turned into JavaScript (251 KB), and `bench.py`'s loop of 140 million
instructions run by both.

| | arm32 | arm64 |
|---|---|---|
| native (dune's default profile) | 20.3 MIPS | 20.2 MIPS |
| js_of_ocaml under node | 8.7 MIPS | 5.0 MIPS |

The checksum's bytes are the same four ways. Release's native is
plan_arm.md's 30 MIPS: the ratio is then about 3.5 for arm32 and 6 for
arm64 (Arm64 goes through `Int64`, which js_of_ocaml emulates).

Not measured: anything in a browser (node only); a kernel booted this
way; wasm_of_ocaml (not installed here).

**tiny-machine** (same day, by hand: TinyMachine's bytecode through
js_of_ocaml, 146 KB): `tiny/TinyKernel`'s recorded sessions, natively
(dune's default profile), `windows.events` 230.6 million instructions
in 18.2 s and `tetris.events` 216 million in 17.3 s, 12.6 MIPS, the
screens' sums the recorded ones. **By JavaScript the kernel stops at
once** ("no memory for an image", its own message): `TinyMachineCPU` keeps
a word as an int from 0 to 2^32-1 (`m32`, `signed`, `Sltu` and `Ltu`
by a plain `<`), which is right where an int has 63 bits and wrong
where it has 32. So no speed by JavaScript yet; if the ratio is
`machine/`'s, 4 to 5 MIPS, under the 8 million a second -window gives
the machine.

What is known besides:

- **The cores were written for it.** `Bits` holds what depends on an
  int's width (63 bits or js_of_ocaml's 32; plan_arm.md, decision 3),
  `Disasm` has been built by js_of_ocaml since phase 1
  (`machine/tests/dune`), and the cores and devices call nothing of
  `Unix`. To link mini-5i for the benchmark one primitive was missing,
  `unix_environment` (`bench_js_stubs.js`).
- **What of `machine/raspberry/` calls `Unix`**: Main (the terminal, the
  clock, sleeping), Storage (the card's file), Usernet (the host's
  sockets), Status (the clock), Qmp; and Sdl_display links tsdl. Status
  and Usernet are in `ix_raspberry`, which names `unix`.
- **The card**: `kernels/9pi/build/card.img` is 134 MB and 12.9 MB by
  gzip. `~/github/assets/` has `js/`, `pdfs/`, `pngs/`.
- **The kernel is OCaml behind two interfaces**: `Arch.mli` (70
  lines; pi1's is 65 lines of .ml) and `Machine.mli` (34 externals:
  the trap frame, `swtch`, the MMU, the timer, the UART, the
  framebuffer, the registers of a device). Under them for the Pi1:
  `start.s` 426 lines, `l.s` 411, `machine.c` 315, and
  `kernels/lib_machine`'s C (`runtime.c`, `libc.c`, `machine.c`,
  `usb.c`, `shim.c`: 1,354). The pixels are OCaml already
  (`PIXEL=ocaml`, the default: `lib_memdraw`, `lib_memlayer`).
- **mini-5i runs Plan 9's programs without a kernel** (`Plan9.ml`,
  578 lines: the system calls answered by the host).
- **The playground's web platform**:
  `~/playground/playground/platforms/web`, 2,451 lines, WebGL in it.
  ix's `lib_playground/platforms/` has draw, ppm and sdl.

## Stages

### 0. tiny-machine in a page

The smallest whole: tiny-kernel, its programs, its screen and
tiny-windows, in an image of 1.2 MB (`tiny/TinyKernel/boot.img`; no
disk, no card), on a machine of 598 lines and a CPU of 445.

- `TinyMachineCPU` right where an int has 32 bits: the unsigned
  comparisons, `signed`, the load of a word, the multiply (what
  `Bits` is to `machine/`, here a few lines of the one file; counted,
  the file being a tiny one). Checked by `tiny/tests` natively, and by
  the recorded sessions' sums under node.
- The window: today another program, `TinyMachineWindow`, fed PPMs by
  a pipe so that TinyMachine links nothing of C's. In a page, a file
  beside it (`tiny/web/`, or `TinyMachineWeb.ml`): the screen's bytes,
  a colour of Plan 9's 256 each, to a canvas; the mouse and the keys
  from the page's events, as `window_poll` reads them from the pipe;
  the console on a text area; a slice of instructions per animation
  frame. TinyMachine's loop, the console's `Unix.select` and the
  window's pipes are what must come apart from the machine for it:
  the machine a library the terminal's program and the page's both
  call.
- The speed: 8 million instructions a second is the machine's with a
  window, and a program's time is the instructions counted. If
  JavaScript gives less, tetris falls slower: then stage 2's kind of
  work on `TinyMachineCPU` (it decodes each word at each step), or a
  slower machine in the page, said so.
- The image: `boot.img` beside the page (in `~/github/assets/`), and
  v6's or t6's `kernel.img` with its `fs.img` the same way.

### 1. mini-qemu in a page (the spike)

The machine as it is, compiled by js_of_ocaml.

- `ix_raspberry` without `unix`: Status's clock and Usernet's sockets
  behind records of functions as the rest (or in a library of their
  own, the web's build without them).
- `machine/raspberry/web/` (new): a `Display` on a canvas (the framebuffer's
  RGB16 to an `ImageData`), the keyboard's and mouse's events to
  `Usb`, the card's bytes fetched and kept in memory (`Storage`'s two
  functions; what is written is lost with the page), the UART on a
  text area, a loop that runs a slice of instructions per animation
  frame.
- The card: a gzip of `card.img` and `kernel-pi1-ix.img` in
  `~/github/assets/` (where, and how it gets there, is the author's:
  see "To confirm"), fetched by the page; the browser undoes the gzip
  if the server says `Content-Encoding`, the page's `DecompressionStream`
  if not.
- Measured: MIPS in Firefox and Chrome, the seconds to the shell's
  prompt and to rio's screen, against mini-qemu's and QEMU's.

Expected: the console and the shell usable, rio at a third of
mini-qemu's speed. A few hundred lines.

### 2. A faster interpreter

For the page and for `mini-pi` without `-q` alike. The simple path
kept, each step switchable and measured (the optimization style of
`notes_opti_ocaml.md`), by `bench.py`, `bench_js.sh` and a boot's
seconds:

- where the time goes first, native and JavaScript (callgrind, node's
  `--prof`): the guess is the fetch and decode of each instruction,
  the MMU's walk on every access, the devices' polling;
- blocks of decoded instructions kept by physical page, forgotten
  when the page is written;
- a small table of the last translations in front of `Mmu32`'s walk;
- Arm64 under JavaScript without `Int64` on its common path;
- the graphics apart: what the framebuffer's copy costs per frame
  (`Sdl_display`, the canvas), and whether the guest's time is in
  memdraw's loops (then stage 3 is the answer, not this one).

### 3. A third board, "web": the kernel itself as JavaScript

What "the graphics stack of the web" allows. Beside pi1 and pi4,
`kernels/lib_machine/web/`: mini-9pi's own sources compiled by
js_of_ocaml, its machine a page.

- `Screen` and `fb_init` on a canvas: memdraw, memlayer and Devdraw
  run as JavaScript, not as interpreted ARM. Later, perhaps, Devdraw's
  images as canvases and its draw as the canvas's (the web's
  compositing where its rule is memdraw's; not all of them are).
- The disk: the fetched card, the same one.
- The processes: the card's ARM binaries, run by `Arm32` as mini-5i
  runs them, a system call handed to the kernel (`tf_get`, `tf_set`
  on the interpreter's registers); the user's memory the
  interpreter's, `Mmu` a table per process and no walk.
- The timer and the keyboard: the page's events.

Same card, same binaries, same kernel but the board. To find out
before promising it:

- **`swtch`**: a process asleep inside a system call has a kernel
  stack of its own. JavaScript has one stack. OCaml 5's effects
  compiled by js_of_ocaml (`--effects`) give a stack per process; ix
  builds with 4.14 and 5.x, the kernel by mini-ml, so this board
  would be the one built by OCaml 5 only. The other way, the kernel
  written so that nothing sleeps below a system call's top, is a
  rewrite and not wanted.
- what of the 34 externals and of `runtime.c`, `libc.c` the kernel
  calls that has no obvious meaning in a page (`io_get16`, the FIFO:
  the USB host's registers; here the keyboard is not USB);
- 31 bits: the kernel is written for mini-ml's ints on arm, so
  js_of_ocaml's 32 should be the easy direction; to check by the
  kernel's tests.

Two weeks if effects carry `swtch` and the externals are few; much
more if not. The first step is a week's spike: the kernel to its
console's prompt in node, no screen.

### 4. The programs alone, by the playground's web platform

mini-rio, mini-office, mini-netscape, the games are Playground
programs. The playground's web and WebGL platforms
(`~/playground/playground/platforms/web`) copied to
`lib_playground/platforms/web/`, with a README as each copied
directory has: a program in a page with no kernel under it. It shows
the programs and not the system, and can be done at any time; its
`Web_store` and `Web_http` say how a page keeps and fetches files,
of use to stage 1 too.

### Later, perhaps: wasm_of_ocaml

The author (2026-10-10): "add to the plan as possible future step to
use wasm_of_ocaml and generate wasm stuff".

- What it should give: `Int64` is the machine's (Arm64's loss above),
  and a tighter loop than JavaScript's.
- What it asks: an int there has **31 bits**, and `Bits` knows 63 and
  32 only: a 32-bit word does not fit an int. Either the cores'
  words in `Int32` (boxed natively, C calls by mini-ml: slower
  everywhere else), or two halves as lib_compression's CRC. The Pi1's kernel is written for 31 already, so stage 3's
  kernel is the part that would pass most easily.
- A browser with WasmGC; the page's glue stays JavaScript.

To do after stages 1 and 2 give numbers to compare with: install it,
`bench_js.sh` with a third column on a program that needs no 32-bit
word in an int, then decide.

## Order

0 first (the smallest, and the page's canvas, events and loop are
then written once for 1), then 1, then 2 or 3 by 1's numbers (the guess: 3 is what makes the screen
feel right, 2 is worth doing anyway for mini-pi), 4 whenever wanted,
wasm last.

## To confirm by the author

- where in `~/github/assets/` the card and the page's files go, who
  writes them there (a `make` target of ix, by hand), and where the
  page is served from;
- which card: the full one (documents, pictures, ix's sources: 12.9 MB
  by gzip), or a smaller one for the page;
- `machine/raspberry/web/` for stage 1's directory, `tiny/web/` or one more
  `tiny/TinyMachine/web/TinyMachineWeb.ml` for stage 0's;
- `TinyMachineCPU`'s few lines more for 32-bit ints, in a file whose
  lines are counted;
- stage 3's board built by OCaml 5 only, if effects are what carries
  `swtch`.

## Status

2026-10-10: the plan, and `machine/tests/bench_js.sh` with its
numbers above; tiny-machine looked at (stage 0), its CPU found
wrong by JavaScript's 32-bit ints.

2026-10-10, **stage 0 works** (the author: "it's fine adding a few
lines to TinyMachineCPU and we can have a tiny/TinyMachine/web/TinyMachineWeb.ml I
think"): tiny-kernel, tiny-windows, and tiny-os v6 and t6 with their
disks, in a page.

- `TinyMachineCPU.ult` (5 lines more: an unsigned comparison right for
  63 and 32 bits), used by `sltu`, `bltu`, `bgeu` and by the
  machine's timer, window, pages, disk and events. Nothing else was
  wrong: `m32` and `signed` change nothing where an int has 32 bits.
- `tiny/TinyMachine/TinyMachineDevices.ml` (new, 342 lines): the machine without a
  host, out of TinyMachine.ml (598 lines, now 306: its terminal, its
  window, its loop). What a host gives: `put`, `on_open`; what it
  calls: `create`, `env`, `tick`, `console_type`, `mouse_set`.
  tiny/mkfile links it; mini-ml compiles it.
- `tiny/TinyMachine/web/TinyMachineWeb.ml` (new, 193 lines) and `TinyMachineWeb.html`:
  a canvas (the screen's byte one store of 32 bits through the 256
  colours), the page's text for the console, its keys and mouse, a
  frame's instructions by requestAnimationFrame, the image fetched
  (`?image=`, `&disk=`). By js_of_ocaml's library, without its ppx;
  92 KB of JavaScript. `./tiny-machine -web dir tiny-kernel` (or v6,
  t6) makes the directory to serve.
- Checked: the five recorded sessions of tiny/TinyKernel under node
  (TinyMachine by js_of_ocaml), their screens' sums the recorded
  ones; `tiny/tests/TinyMachineWeb_test.py` (new: Chrome 151 without
  a screen, by its debugging protocol): the prompt, ls, tiny-windows,
  a window swept, ls in it, the picture looked at; v6 and t6, the
  prompt and ls. Natively: TinyMachine_test, TinyCPU_test,
  KGraphics_test, tiny-kernel's, v6's and t6's check; tiny-machine
  built by ix's tools (mini-mk LIB=tiny, a private directory):
  TinyMachine_test and windows.events' sum.
- **The speed, in Chrome: 4.9 million instructions a second for
  tiny-kernel, 3.8 for t6, 2.2 for v6 (its pages), where the machine
  wants 8.** Under node 18, 4.2. So tetris falls at six tenths of its
  speed: stage 2's work, on `TinyMachineCPU.step` (each word decoded at
  each step into a fresh value, `load` a closure per access) and on
  `translate`.
- Not done: Firefox, a phone (no keyboard there); tetris played by
  hand; the page in `~/github/assets/`; the test in make test (it
  needs a browser); `js_of_ocaml` in dune-project's depends (the
  executable is `(optional)`); docs/loc.md's line for tiny-machine.

2026-10-10, **stage 2 on tiny-machine, a first round** (the author,
asked whether to start on its speed: "yes"). In Chrome the page goes
from 61% of the machine's speed to **92% for tiny-kernel** (t6 48 to
67%, v6 28 to 39%); under node 4.5 million instructions a second to
8.1, natively 11.5 to 22.0 (`tiny/tests/TinyMachine_bench.sh`, new:
a recorded session by both, node's profile with -prof). Three
changes, each measured alone, the two that are not plain rewrites
behind a switch:

- `TinyMachineCPU.load` and `set`: no closure made at each access and each
  step (4.5 to 5.2 under node);
- `TinyMachineCPU.keep_decoded`: decode's answers kept by the word, with
  nothing to forget (6.8 to 8.1 under node; natively nearly nothing);
- `TinyMachineDevices.ticks`, `batched`: after a tick that looked at the
  events and the interrupts, bare steps to the nearest moment
  something can change (the next event's time, timecmp, a device or
  a control register touched: `touched`); 6.8 to 8.1 under node, 15.2
  to 22.0 natively. TinyMachine's loop and the page's call it.

Checked: tiny-kernel's check (the five recorded screens, which depend
on the instruction an interrupt is taken at; 46 s where it took 75),
v6's and t6's, TinyMachine_test, TinyCPU_test, KGraphics_test; the
page's test in Chrome for the three kernels. Left: the address
translation at each fetch (the fetch's closure and `translate`, 30% of
node's time now), which for tiny-kernel and t6 is a window that
changes only with a control register; v6's pages (two loads an
access); Firefox. The playground's notes_opti_ocaml.md has the three
as its section 24.

2026-10-10, **on the website** (the author: "let's make this
available for real on ix website, adding stuff in ~/github/assets/
and referencing it from the IX website"; "maybe we can have a
separate page for t-ix on the website"; "maybe a link from the
toplevel README.md of the project too"): `docs/t-ix.html`, t-IX's
page, the machine in it, the three kernels by `?kernel=`; `make
website` writes `~/github/assets/js/ix/TinyMachineWeb.bc.js` and
`ix/tiny-kernel/boot.img`, `ix/v6/` and `ix/t6/` (kernel.img, fs.img):
5.4 MB. TinyMachineWeb reads the page's variable `tiny_machine` for
its files' addresses. Linked from docs/index.html (the top, the news)
and README.md (the top, tiny-machine's row, now two files and 650
lines). The assets are committed and pushed first, by hand, then the
page.

2026-10-10, **stage 1 works, as a spike** (the author: "let's start
the plan_web.md plan"): mini-9pi boots from its card in a page, to
the shell's prompt on the serial line, and rio on the canvas by the
USB keyboard.

- Nothing of `machine/raspberry/` or `machine/` was changed: the board
  (`Board`) is already apart from its host (`Main`), and what
  `ix_raspberry` calls of `Unix` (Status's clock, Usernet's sockets)
  links by js_of_ocaml, the sockets missing and never called without a
  usb-net. (The library still names `unix`: not separated.)
- `machine/raspberry/tests/Boot_bench.ml` and `boot_bench.sh` (new): the board
  alone, the card in memory, a session on the console; natively and
  under node. **The same 301 million instructions to the prompt both
  ways**; release: native 20.4 million a second (14.7 s), node 18 5.9
  (51.5 s). Dune's default profile compiles the JavaScript file by
  file: 3.3 (91 s).
- `machine/raspberry/web/MiniQemuWeb.ml` (new, 270 lines) and
  `MiniQemuWeb.html`: the framebuffer on a canvas (RGB565 through a
  table), the UART as the page's text, the keys the UART's or, the
  screen clicked, the USB keyboard's by the event's code; the mouse
  relative, the pointer kept in the screen (pointer lock); the kernel
  and the card fetched (`?kernel=`, `&card=`, or the page's variable
  `mini_qemu`), a `.gz` undone by DecompressionStream; a frame's
  instructions by the board's clock, `ips` 6 here (`?ips=`) where a
  terminal's is 30. 163 KB of JavaScript.
- `machine/raspberry/tests/MiniQemuWeb_test.py` (new): Chrome 151 without a
  screen. **The prompt 87 s after the page is opened** (the card's 13 MB
  by gzip fetched from this machine in it), `ls /bin | wc` on the
  serial line, the screen clicked and `rio` typed on the USB keyboard:
  its screen 21 s later. 3.5 million instructions a second in the page
  (a frame gives the board 12 ms of 16.7, and the screen's megabyte is
  read and compared every third frame).
- node's profile of the boot: `Arm32.execute` 37% of the time itself,
  `Board.run` 19%, `Mmu32.translate` 6%, the collector 5%, strings made
  from bytes 5% (the card's blocks, `Memory.read_string`), `decode` 3%,
  the decode cache emptied 3%. No closure per instruction as
  tiny-machine had: stage 2 here is the interpreter's own work.
- Not done: the mouse tried (the test clicks once; no menu, no window
  swept); Firefox; a real browser by hand; the page on the website and
  the card in the assets (13 MB: the author's to say); `mini-pi -web`;
  the screen read without a string of it at each look; the card's
  writes kept; `ix_raspberry` without `unix`.

2026-10-10, **stage 1 on the website, as a baseline** (the author:
"let's add a make website and start an m-ix.html page like we did for
t-ix"; "so we have a baseline"): `docs/m-ix.html`, m-IX's page, the
board in it; `make website-mini` (and `make website` through it)
writes `~/github/assets/js/ix/MiniQemuWeb.bc.js` (release) and
`ix/mini-9pi/kernel.img.gz`, `card.img.gz` (gzip -9 -n: 2.3 and 13.2
MB; each new card is as much again in the assets' history).
MiniQemuWeb takes a `.gz` name with a `?v=1` after it. Linked from
docs/index.html (the top, the news), docs/t-ix.html and README.md.
The page served from this machine with the assets' files: the prompt
after 110 s (the card's eleven binds at boot now), rio's screen 23 s
after it is typed, 3.6 million instructions a second.
The live page (https://aryx.github.io/IX/m-ix.html), Chrome 151
without a screen: the prompt after 115 s, rio's screen 23 s after it
is typed, 3.4 million instructions a second. The author, in a
browser of his own: "ok it works! But it is super slow as we
expected." Next: stage 2 on `machine/` and `machine/raspberry/` (the profile
above), measured by `boot_bench.sh` and the page's test.

2026-10-10, **stage 2 on mini-qemu, begun** (the author: "go, let's
make it faster"; "but let's try to keep the original working and
simple code intact", "so do those optimization in a separated way if
possible, behind a flag when possible", "like we usually do").

- `machine/raspberry/tests/boot_prof.sh` (new): node's profile of the boot,
  the functions' own time, then the JavaScript's lines that take the
  most, each with its text.
- **No bounds checked in release** (`machine/dune`, `machine/raspberry/dune`:
  `-unsafe` under dune's release profile, what mini-pi and the website
  build; the tests are dune's default and keep them): the profile's
  lines had `caml_check_bound` at a tenth of the time. Under node 5.9
  million instructions a second become 6.4 (twice each, a kernel and a
  card kept aside; the same 385 million instructions to the prompt);
  natively nothing (20.4 to 20.5). No line of OCaml changed.
- Found, not yet acted on: **node collects 3,918 times during the
  boot, about 16 MB each: some 60 GB, 160 bytes an instruction**. The
  JavaScript that js_of_ocaml writes for `Board.run` and
  `Arm32.execute` is plain (the 32-bit masks are gone, `Bits.native`
  folded), so the guess is numbers: an OCaml record is a JavaScript
  array of anything, and V8 keeps an integer outside 31 bits there as
  an object of its own; `st.next`, written at each instruction, is one
  whenever the pc is the kernel's (0x80000000 and up). Besides, two
  closures at each data-processing instruction (`logical`, `arith`),
  a list at each block transfer, the decoded instruction after each
  flush of the decode cache (36,000 flushes, by the fill's time).
  Not measured which: node 18's sampling of allocations does not keep
  what was collected.
- The author, on stage 3 (the kernel itself as JavaScript): "the
  kernel/lib_machine/web/ looks like a good idea", "with also a
  kernel/9pi/lib_graphics/web/ maybe", "whatever can significantly
  speedup", "while still running mostly mini-9pi on mostly the
  card.img we use for the Pi1", "but little things can differ to
  improve the speed", "(e.g., loading a special kernel, specially
  compiled and optimized for js target, with optimized graphics)".

2026-10-10, **stage 2 on mini-qemu, a first round: under node 5.9
million instructions a second become 7.6, in the page 3.5 become
4.9**; and where the guest's own time goes, which is the larger
find. Each change apart, behind a switch, `Arm32.execute` and
`Board.run`'s path untouched ("keep the original working and simple
code intact"):

- `machine/arm32/Arm32_fast.ml` (new, `on`): the data-processing
  instructions, the branches and the block transfers with nothing
  allocated; everything else is `Arm32.execute`'s. Its two closures
  at each data-processing instruction and its list at each block load
  were most of what node collected: 3,918 collections during the boot
  become 1,546. Node 6.4 to 7.7, natively 20.5 to 21.0.
- `Board.forget_used`, `Board.keep_decoded` (in Board.ml, their own
  section): the decode cache emptied by the slots used and not all
  65,536 (Plan 9 invalidates the I-cache 36,000 times in a boot), a
  word's decoding kept by the word as tiny-machine's. Natively 21.0 to
  22.6; under node nothing measured (7.7, 7.6), though the fill and
  most of decode left its profile.
- The page: the screen read where it is in the board's RAM
  (`Memory.direct`, `Framebuffer.direct`, `Board.frame_direct`, new;
  `MiniQemuWeb.copied` is the way of before), where a string of its
  megabyte made 20 times a second was a quarter of the page's time
  (`machine/raspberry/tests/page_alloc.py`, new: Chrome's profile and its
  sampling of allocations, which keeps what was collected); a frame's
  budget 14 ms, where 12 left a sixth of the time idle. 3.6 to 4.6 for
  the screen, then 4.9.
- `Boot_bench -slow` turns the three switches off: the console's
  bytes (boot, `ls /bin | wc`, `seq 5 | sort -r`) and the 385, 54 and
  68 million instructions are the same with and without.
- The guess about integers was wrong for node (its small integers
  have 32 bits) and right for Chrome (31: every kernel address passed
  to a function, or stored in a record, is an object: `translate` and
  `execute` allocate 100 MB a second there). Not acted on.

**Where the guest's instructions go** (mini-qemu `-prof`, the boot
and `ls /bin | wc`, 394,000 samples, the kernel's symbols):

| | |
|---|---|
| the kernel's collector (`mark_slice`, `sweep_slice`, `oldify`) | 35.5% |
| `memmove` | 24.0% |
| `phys_zero` (a page's zeros) | 10.3% |
| the user programs | 5.3% |
| `cache_clean_range`, `cache_sync_range` | 2.4% |
| the rest of the kernel | 22.5% |

Seven instructions in ten are in five C functions of the kernel, and
one in twenty is a program's. So the next step is not the
interpreter's but the author's "special kernel, specially compiled
and optimized for js target": a kernel for the page whose `memmove`,
`memset` and `phys_zero` are one instruction each that the emulator
runs itself (a coprocessor's instruction no board has: the bytes
moved by the host, a page fault found before any is), whose cache
functions do nothing, and whose collector is set for a machine where
an instruction costs and memory does not. A third of the
instructions go with the first two; the collector's third is to
measure. `seq 5 | sort -r` is 68 million instructions today.

2026-10-10, **the kernel for a page: the boot's 386 million
instructions become 125; in Chrome here the prompt after 48 s where
90, rio's screen 10 s after it is typed where 19.** The author: "ok
let's resume our work on plan_web and improving the speed of m-ix on
the web."

- `make -C kernels/9pi ix-web` (`kernel-pi1-web.img`): ix-usb's image
  built with `WEB=1` (kernel.mk). Without it the kernel's sources are the
  Pi's as before (ix-usb's boot: the same 386 million instructions;
  its bytes not compared).
- `kernels/lib_machine/web/host.s`: `host_move`, `host_fill`, each a
  read of a register of CP15 no processor has (`mrc p15, 7, r0, c15,
  c0, op`); `Board.host_call` answers 1 when it moved or filled the
  bytes itself (each range RAM in one piece, mapped for the mode
  asking), 0 when it would not, and libc.c's loop then runs (and
  takes the fault, if one there is). `memcpy`, `memmove`, `memset` of
  16 bytes and more ask first (`HOST_MOVE`, `HOST_FILL`, nothing
  without `WEB`); `phys_zero` is `memset`; `written` cleans no data
  cache and empties the instructions' with one line's loop.
  `Board.host_calls` off: the request is undefined, as on a Pi. 386
  to 244 million instructions.
- The collector (`WEB_GC = s=2M,o=400` in kernels/9pi/Makefile): a
  young generation of 8 MB where the Pi's has 1. 244 to 125; `ls /bin
  | wc` 56 to 23, `cat /usr/pad/readme | wc` 30 to 7, `seq 5 | sort
  -r` 68 to 33. Tried: s=1M 145, s=4M,o=400 118; s=8M does not boot
  (the kernel's heap ends at 96 MB).
- Natively the boot is 7.2 s where 17.8. The instructions a second
  are fewer (17 million where 21.7; in the page 3.4 where 3.8 while
  booting): a megabyte moved counts as one. The console's bytes of
  the boot and the three commands are the same for both kernels.
- What is left in the web kernel's instructions (mini-qemu `-prof`,
  the boot, `ls /bin | wc` and some seconds idle; 216,000 samples) is
  flat: the programs 12%, `Array.to_list`, `Array.iter`,
  `List.fold_right` and a division 21% together (not looked at: who
  walks an array as a list that often), the collector 9%, `memmove`
  1.4%.
- The page's test has `-kernel` and boots the web kernel by default;
  `make website-mini` publishes it; `make loc` counts `web/`
  directories apart (the author: "maybe we should also skip code
  under web/ for make loc?").
- The author asked of the TLB and the block cache: `Mmu32` has a TLB
  of 1,024 pages and `Board` a decode cache of 65,536 instructions
  since 2026-09-25; the blocks (stage 2's second item) are not done.
  Under node, `Board.run`'s own lines are 20% of the time, the
  execution 49%, `translate` 7%.
- Not checked: the web kernel's graphical sessions beyond rio's
  screen, Firefox, `make test-vs-qemu`, `make check-card`.

2026-10-11, **the night's round: rio and a game in a window of it are
usable in the page. In Chrome here the prompt comes after 15 to 20 s
(41 the evening before, 95 the day before), rio's menu in half a
second (4.2), the board's clock keeps ours with rio waiting and with
cameltry running, and cameltry runs at 10 to 12 million instructions
a second in real time (5, in slow motion).** The author, of the
evening's page: "it is still very slow on the web; running rio is
not really usable; even moving the mouse and the cursor is slow.
Cameltry is also horribly slow"; "you can also think a bit outside
the box to speedup this; we can maybe relax some constraints"; "I'll
check your work in 7 hours; hopefully by that time the emulator for
the web got signfifanctly faster and hopefully we can rio and
cameltry in a window!". Committed and published the morning after
(the author: "excellent! let's commit and push"): the kernel and the
JavaScript to the assets (the card not written again).

What was wrong, by what it cost (measured natively by
`Boot_bench -ips 6 -idle`, `-move`, `-do`, new: the board as a page
drives it, a script of keys and of the mouse, the instructions each
step costs, the screen written, the guest profiled; then under node
and in Chrome):

1. **A bug of the emulator under JavaScript: a kernel that waits did
   not wait.** `Systimer.until_next` masked a distance with
   `land 0xffffffff`, nothing where an int is the 32 bits: each wait
   for an interrupt skipped a microsecond and not ten thousand, and
   rio waiting took 5.8 of the 6 million instructions of a second
   (0.5 natively). Fixed (docs/plans/bugs/ix.md, with the next ones).
   The page's own loop would also have stopped after 35 minutes (the
   board's microseconds wrap): a count now.
2. **The mouse.** A USB mouse that moved cost 5.2 million
   instructions a second, the cursor drawn again by memdraw at each
   move more than the USB. For a page: the keys and the mouse asked
   of the host at each tick (`kernels/9pi/devices/web/Kweb`,
   `Machine.web_input`, `Board.host_key` and `host_pointer`: no USB
   device on the board), the mouse where it is on the canvas, and the
   cursor the browser's own in the kernel's shape (`Swcursor`'s
   `hosted`, `Machine.web_cursor`, `Board.host_shape`, the page's
   `cursor_show`): 0.6 million. A move is given 15 times a second, 30
   with a button down: under rio each is 60,000 instructions (half
   of them rio's own, not looked at). `?input=usb`: the way of before.
3. **memdraw's general loop by the host** (`machine/raspberry/web/draw`:
   `Hostdraw`). A menu of rio's was 20 million instructions, its
   place saved and put back by the loop that composes each pixel.
   That loop is now a file of its own in the kernel
   (`lib_memdraw/Memgeneral`, moved out of Memdraw, nothing changed
   in it), which dune copies and compiles for the host; the kernel
   built for a page asks (`Memdraw.hosted`, `web_draw`) and the host
   runs the same code on the images where they are in the board's
   RAM: 1.9 million, and the same screens (`Boot_bench -nodraw`:
   three screens of rio's compared byte for byte).
4. **The instructions translated to JavaScript**
   (`machine/raspberry/web/jit`: `Jit`, its .mli says how). Runs of ARM
   reached often become functions of JavaScript's, on the
   emulator's own state; the interpreter runs everything else and is
   untouched; `Board.run` asks at each instruction (`Board.blocks`,
   off without it). Under node cameltry's 240 million instructions
   take 8.7 s where 34.2 (7 million a second become 28), the boot
   11.9 s where 21.2, `seq 5 | sort -r` 1.3 s where 4.4; in Chrome
   cameltry is at 18 million a second after half a minute, where 5.
   A block's memory accesses are calls of seven functions made once
   (`TR`, `L32`, `S32`...; `Jit.inlined`: their text in each block, as
   at first): a block then had, at each access, a call it almost
   never makes (the emulator's own, on a TLB's miss or a device), and
   V8 threw a block's compiled code away the first time each was made
   (852 of 1,046 deoptimizations under node for rio and cameltry,
   `node --trace-deopt`); Chrome was still compiling blocks a minute
   into the game (its trace, `MiniQemuWeb_test.py -trace`: 1.9 s of
   6 on two threads, 0.9 now), and the boot is 15 s there where 17. The console of a
   boot and two commands is the same with and without; `JIT_CHECK=1`
   (each block's first run done again by the interpreter and
   compared: registers, flags, the bytes written) finds no difference
   over the boot, rio, cameltry, tetris and wolfenstein. One wrong
   thing found on the way (a block of another program at the same
   address taken for this one's, when two blocks of a page follow
   each other). A place is translated when a jump reached it 200
   times (16: the boot 17.8 s, a block's making being a quarter of a
   millisecond).
   The Pi's own kernel, which says nothing of the pages it writes,
   runs under it too (every block compared with the memory again
   after the TLB is emptied): its boot under node 33 s where 51, the
   same console.
   Tried, worked, and not kept: a region of a page's blocks in one
   function, a switch on the pc inside (a loop and a function's body
   without leaving it; 2,578 functions where 4,367). Under node
   cameltry's 240 million instructions 9.7 s where 8.5, the boot 16.4
   where 13.5; in Chrome the same 17 to 20 million a second over 96
   seconds, with and without. Bigger functions cost the browser more
   to compile than the calls they save.
5. **The kernel told which pages of instructions it wrote**
   (`host_code`, request 5; `Board.blocks_written`,
   `Board.code_page`): a Pi's kernel invalidates all of the I-cache
   at each page it writes, a screen's row too, which emptied what
   the emulator had decoded and translated 36,000 times a boot.
6. **The page.** The board runs in turns of 8 ms one after the
   other, not in the frame's function (a frame of 14 ms made Chrome
   draw every other one: 4 parts in 10 of the time unused); only the
   rows of the screen the kernel wrote are converted
   (`Board.host_rows`; all of it twice a second); the board's pace
   follows what the browser runs (`paced`: from 6 million
   instructions a second up to what is measured, 12 here under
   cameltry; `Board.set_ips`), so that its clock keeps ours.
7. In the kernel, for the Pi too: a timed sleep is woken when its
   tick comes, not at each tick (`Until`, `Proc.wakeup_ticks`);
   `Proc.wakeup` walks the slots without making two lists.

Checked:
- The Pi's kernel draws as before: 29 screens of four sessions
  (menu, win-new, draw-wolf, kbd-bare) under QEMU, the same with the
  kernel of 2026-10-10 15:43 and the tree's, a session at a time
  (four at once on a busy machine, a session's last screens were
  taken before it had drawn them: 3 differed, none alone).
- mini-ml compiles the 19 files of machine/raspberry/ and the 78 of
  kernels/ (`compile_ix.sh`); `dune build ./machine/raspberry` (the default
  profile).
- Chrome without a screen (`MiniQemuWeb_test.py -game cameltry`: the
  prompt, a command, rio, the mouse moved, the cursor's shape, the
  menu, a window swept, cameltry typed in it; with `-then " >>><<"`
  its space and arrows: the maze turns, 12 frames a second by the
  game's own count, 6 on its title); Firefox without a
  screen (`MiniQemuWeb_firefox.py`, new: the prompt after 29 s there, a
  command, rio waiting at 0.5 million instructions a second).
- To try a build by hand before it is published:
  `machine/raspberry/tests/MiniQemuWeb_test.py -serve 8765`.
- What the page's address may say (`?jit=0`, `?draw=kernel`,
  `?input=usb`, `?screen=whole`, `?show=N`, `?run=frames`, `?ips=N`,
  `?hot=N`, `?kernel=`, `&card=`): a table in `MiniQemuWeb.ml`'s
  header comment; `docs/m-ix.html` names them under "Its speed".

Not done, not checked:
- The published page seen in a browser with a screen.
- cameltry played by a hand, and to its end; the mouse's buttons
  beyond a menu and a sweep; a window moved or resized; Safari; a phone; the Pi 1.
- `make -C kernels/9pi check-quick` fails at each session's first
  screen, and did before this round (the screens expected are older
  than the boot line's words); mini-9pi for the Pi 1 by ix's own
  tools does not link (`kernel_heap_top`, since 979188b). Both in
  docs/plans/bugs/ix.md, neither fixed.
- `make test-vs-qemu`, `make check-card`, the recorded sessions.
- The instructions counted with the translator are within a
  hundredth of the interpreter's, not the same (a tick comes some
  instructions later); the board's time by its instructions is so
  no longer the same run to run in the page, the pace being the
  browser's.
- In Chrome's profile of cameltry a sixth of the time is not a
  function's ("(program)", a third before the accesses were calls):
  by its trace the main thread is in JavaScript 95% of the time and
  two other threads still compile (Maglev, TurboFan). Chrome runs
  the blocks at 18 million instructions a second where node runs
  them at 28: not found why.
- What is left, by the profiles: the block's own code (4 parts in
  10), going from one block to the next (1 in 10), blocks put back
  after each switch of process (the TLB emptied); in the guest, the
  kernel's collector and a program's start (the binary read from
  the card, a megabyte for rio).

2026-10-11 (the morning), **cameltry is still not playable, in the
page nor under mini-qemu natively** (the author: "cameltry is still
extremely slow and not usable"; "it is running fast under qemu (mini-pi
-q)"). Why, measured (`cameltry 'stats=on'` on the bare screen,
`Boot_bench -ips 12 -do "s 12; k +; s 12; s 12"`, and its `-prof`
read with the linker's listing, `mini-ld -v`): mini-qemu runs 11 to 17
million instructions a second natively here, 28 translated under
node; the game asks for about 400 at 60 frames a second. A frame shown
is 4 to 6 million instructions (the title's too: six shapes), a tick
of its physics 180,000, and 84% of play is the game's own code, not
the kernel's. The loop made it worse: late, it gave up to 30 ticks
before a frame (28 here: a frame a second). `Plan9_loop.most` is now
8 (the flag `late=N` another; the author: "ok let's use 8"): 40
frames in 26.6 s where 37.1, the game slower than the clock; no
effect where a frame takes under 133 ms (QEMU, the Pi 1). A frame
whose ticks were cut has a thin red frame around the picture
(`Plan9_loop.late_frame`; the author: "so we know the game is not
operating at normal speed?"). Next: what a frame shown costs. Measured
so far, one tick a frame (`late=1`): 3.4 million instructions, 55% the
kernel's (the polygons filled 15%, C's copies and the division 11%,
Memdraw 8%, the messages read 5%) and 45% the game's (its collector
8%, the messages written a byte at a time 5%), no function above 9%;
a tick of the physics 200,000 to 400,000, so 12 to 24 million a second
at 60: the page's whole pace. Seen on the screen: most of the maze is
outside the picture and is asked of the device all the same. Tried,
no change: `ML_HEAP` of 1, 8 and 32 MB (not checked that the program
gets it); VFP is 4.6% of the game's instructions.

What to do next for cameltry, by expected gain (none started; the
author to say which first):
1. The physics' tick (`lib_playground/physics`, the playground's copy): the walls
   do not move, and each tick makes their hitboxes and transforms
   again for those near the moon (`Physics.hitboxes_of`, `to_world`,
   `Collide.nearest_on_segment`, `Vec2`'s, with the collector a third
   of play); `TinyCameltry.near` filters all the walls two or three
   times a tick. To keep: a wall's hitboxes made once.
2. The shapes outside the picture not asked of the device
   (`Playground_platform.shape`, the draw platform): most of the maze.
3. The kernel's `Memshape.fillpoly`: a division for each edge at each
   row, on a processor without one (`__aeabi_idivmod`); the crossing
   kept as a quotient and a remainder from a row to the next gives the
   same pixels. Or the shapes drawn by the host as memdraw's general
   loop is (`Hostdraw`): about 30% of a frame shown, in the page only.
4. The game's messages: `Display.long` and `byte`, a byte at a time
   (5%); a circle in a turned group sent as a polygon where it is
   still a circle.
5. The emulator under node, cameltry in play (the boot is in this
   profile too): 31% of the time in the blocks, 16% going from one to
   the next (`E.run`), about 14% the interpreter (cold code, VFP, what
   is not translated), about 10% blocks made again (1,459 put back).
2 to 4 together: a frame shown perhaps 1.5 times cheaper; 1 is what
could bring the game near the clock.
`machine/raspberry/tests/game_profile.sh` and `guest_profile.py` are how the
numbers above were made.
`jit_check.sh` (the translator against the interpreter: the console,
JIT_CHECK, cameltry in a window) and `jit_profile.sh` (node's profile
by function) are the night's, kept there too.

2026-10-14: the page did not build since 571a997e (mini-9pi's images
outside OCaml's heap): Memimage, the kernel's file that Hostdraw
compiles for the host, asks the kernel's `Machine.Imag` and has a
data's `keep`. `machine/raspberry/web/draw/Machine` (new) is that module for
the host: what the host makes is in OCaml's heap and never given
back, as it draws only on the guest's images. Checked by Boot_bench
with the web kernel of 2026-10-12: rio's menu opened and chosen, the
screens the same bytes with the host's drawing and with `-nodraw`
(4 draws by the host, none declined); not in a browser, and the web
kernel not built again.
