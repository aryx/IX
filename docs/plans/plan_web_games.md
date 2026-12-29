# Plan: mini-doom and TinyCameltry playable in m-IX's web page (`machine/raspberry/web/`, `lib_playground/`, `games/`, `kernels/9pi/`, `languages/ml/`)

The author (2026-12-16): "any thing we can do make cameltry under
windows in m-ix.html web version faster?"; "can't we optimize things
across layers"; "how to optimize m-ix.html so we can run cameltry from
the browser (or doom)"; "how is it that doom was running fine in 1995
on a very slow PC and we can't run it emulated on this big machine of
2025? Something intrinsically is wrong"; then: "measure the emulator on
a doom frame, and let's write a plan document to optimize both doom and
cameltry on the web".

This plan follows [`plan_web.md`](plan_web.md), whose last round
(2026-10-11) made rio usable in the page and listed what cameltry
needed next. It is not a plan for the page alone. Most of what it
finds slow is slow on the Pi and under QEMU too, and the fixes go to
the general cause (the translator, mini-ml's code, the playground, the
kernel's devices) rather than to one game.

Where it stands: **the published page is the tree of 2026-10-11.** The
assets hold the page's JavaScript and kernel committed on 2026-10-11
and its card on 2026-10-10 (`make website-mini` was not run again), so
the drawing's and the kernel's speedups of 2026-10-20 to 23 (stage B,
the culling, the scaled draw, `Plan9_loop.most`) and every program put
on the card since (mini-doom, `/progs/net`) are not in it. Built from
today's tree (`MiniQemuWeb_test.py`, headless Chrome on the author's
Mac):

- **TinyCameltry in a rio window of 472 by 472: 55 frames a second in
  play**, without the late frame's red border, the board at 42 million
  instructions a second and so not saturated. The maze was not turned
  (`-then " "`: the space alone); a turning maze draws more polygons and
  is still to measure.
- **mini-doom in a rio window: 3 frames a second**, the page at 60
  million instructions a second, saturated. A frame costs about 20
  million instructions.

The 18 million a second that `plan_web.md` measured in October is not
today's number either: the page is three times faster on this machine,
from Chrome or from the emulator's changes since, which this plan did
not separate. So the first step for cameltry is to publish the page
again; doom is what the stages below are for.

## The measurements (2026-12-16)

All with the tree's `kernel-pi1-web.img` (built 2026-11-13) and
`_make/9pi/card.img` (built 2026-12-11), and `_build`'s Boot_bench and
Boot_jit of 2026-12-09.

### The emulator: three hosts

| | doom's guest instructions a second | how |
|---|---:|---|
| mini-qemu natively, the interpreter | 36 million | `Boot_bench -ips 12`, doom on the bare screen |
| js_of_ocaml under node, with the translator | 49 million | `Boot_jit.bc.js`, the same session |
| the page in Chrome, with the translator | 59 to 61 million | `MiniQemuWeb_test.py -game doom -seconds 64` (the page built in release mode), doom in a rio window |

The host's own count, by macOS's `/usr/bin/time -l` under node: the
boot alone retires 92 billion host instructions for 124 million of the
guest's, and the boot followed by 100 seconds of doom 536 billion for
1,326 million. So doom's 1,202 million guest instructions cost about
**370 host instructions each**, counting node's compiling threads and
collector. A dynamic translator such as QEMU's spends something like
5 to 30. This is the first factor of what the author called
intrinsically wrong.

### mini-doom's frame, by where the guest is

`Boot_bench -ips 12 ... -prof` over 20 seconds of the board's time
(240 million instructions) after a minute, doom on the bare screen at
1024 by 768, the picture scaled 3 times by the draw device. The
program's functions come from its link map
(`_mk/5-plan9/games/fps/doom/doom.map`), the kernel's from
`kernel-pi1-ix.img`'s map in a second run with that kernel, because
the web kernel's image has no map and this machine has no ocaml-light
for 32-bit ARM to build one. The ix kernel is the web kernel without
the page's shortcuts (the host's moves and fills, `Hostdraw`), so its
kernel share is higher (49% against 31% with the web kernel).

| where, with the web kernel | share |
|---|---:|
| the kernel | 31% |
| `Playground_platform.pixels_image`: the 320 by 200 bytes of the palette made 32-bit pixels | 13% |
| the runtime and the arrays made and filled each frame: `Array.init`, `Array.fill`, `Float.fill`, `caml_floatarray_create`, `make_vect`, `ml_modify`, the polymorphic `cmp` | about 14% |
| sound: `Mix.soft_clip`, `Audio_source.s16`, `Mixer` | 15% |
| the rendering itself: `Planes`, `View`, `Segs`, `Sprites`, `Bsp` | about 18% |
| the rest of the game: collisions, hash tables, lists, the commands | about 9% |

With the ix kernel, the kernel's share is mostly the picture's way to
the screen and the sound's: `imag_scale` (the picture scaled 3 times)
6.6%, `Devaudio` 9.2% (`put`, `s16`), `uncached` 5.8%, `memmove`
4.8%, `Kpage.check` 2.8%, `phys_set32` 1.5%.

So **doom's own drawing is under a fifth of what the machine does**.
The page plays no sound at all, yet a quarter of the time goes to
mixing it and handing it to a device. Another quarter makes and copies
pixels the host could convert and scale itself. The rest of the cost
is mini-ml's code, which on Linux takes 3.2 to 6.7 ms for the render
where ocamlopt's takes 0.7 to 1.3
([`plan_playground_framebuffer.md`](done/plan_playground_framebuffer.md)).

The game's meter shows whole frames, so `sound=off music=off` and
`graphics=only` also read 3 frames a second at the page's pace
(`-ips 60`). The meter needs a decimal before the smaller stages below
can be measured by it.

### Why 1995's Doom was fast

id's Doom spent perhaps a couple of million x86 instructions a frame
(an estimate, not measured here): fixed-point arithmetic, its inner
loops in assembly, and 64 KB written straight to the VGA's memory. On
a 486 at 30 to 50 MIPS that is 15 to 25 frames a second. mini-doom
spends about 20 million a frame, ten times more, and each of those
costs the page about 370 host instructions, perhaps twenty times what
a good translator spends. Neither factor alone explains one frame a
second. Together they do.

### TinyCameltry

The October profile (`plan_web.md`, 2026-10-11) stands until it is
measured again: a frame shown costs 4 to 6 million instructions, a
tick of the physics 200,000 to 400,000, and 84% of play is the game's
own code. The physics rebuilds the walls' hitboxes at each tick
(`Physics.hitboxes_of` through `touching`, `contact` and `inertia`),
although the walls never move, and `TinyCameltry.near` filters every
wall two or three times a tick.

## The stages

### 0. Publish the page again (small)

`make website-mini` (the JavaScript, the web kernel, the card), then
the kernel's and the card's `?v=` in `docs/m-ix.html`. It adds about
45 MB to the assets' history. Then cameltry with its maze turning,
doom, and netscape's home page checked in the published page.

### 0b. The web kernel by mini-ml (done 2026-12-16, see the Status)

Every other mini-9pi kernel is built by ix's own tools since
2026-11-19 (the Pi 4 since 2026-12-07); the web kernel is the last one
built by ocaml-light, because `lib_machine/mkkernel` has no `WEB`
(the Makefile: "It is built by ocaml-light, because mkkernel has no
WEB"; the author, 2026-12-16: "why do we need ocaml-light? I thought we
were now compiling the mini kernel with mini-ml itself"). What
kernel.mk's `WEB=1` adds, for mkkernel to add too: `-DWEB` to the C,
`web/host.s` (five reads of a CP15 register no processor has) in
mini-asm's syntax, and the collector's settings (`WEB_GC`: a young
generation of 2M words, the old one's work at 400%) given to
mini-ml's runtime. Then `jit_check.sh`, Boot_bench's boot and the page
compared with ocaml-light's kernel. mini-ml's kernel ran 11% more
instructions than ocaml-light's on 2026-10-29 (the Makefile's
COMPILER comment), so the page may be slower by about that until
mini-ml's code catches up.

Each stage is behind a switch where it changes behaviour, measured
alone (doom's and cameltry's frames, Boot_bench's instructions, the
page's own number in Chrome), and checked as `plan_web.md`'s rounds
were (`jit_check.sh` for the translator, the screens the same).

### 1. The meter and a doom bench (small)

The game's meter with a decimal (or milliseconds a frame), and a
script like `game_profile.sh` for doom: the program's and the kernel's
functions from their maps. Without it the next stages cannot be told
apart at 3 frames a second.

### 2. No sound where no one listens (small, general)

The web board has no sound output, yet the kernel has `/dev/audio`
and the playground's mixer runs. When the board has no audio, the
kernel should not offer the device, and the playground's audio should
then stop mixing, as it does with `sound=off`. Expected: up to a
quarter of doom's frame. Programs on the Pi with nothing plugged in
gain nothing, since the PWM is there.

### 3. The game's frame without its garbage (medium, general)

The arrays that mini-doom makes and fills each frame (`Array.init`,
`floatarray_create`, `make_vect`) kept from one frame to the next, and
the polymorphic compare where an int's is meant. This is the game's
and the playground's code, so it helps the Pi and QEMU as much.
Expected: a large part of the runtime's 14%.

### 4. The picture's way to the screen (medium)

mini-doom's 320 by 200 bytes of the palette become 32-bit pixels in
the program (`pixels_image`, 13%), are copied into a kernel image, and
are scaled 3 times by the kernel (`imag_scale`) before the screen's
rows are converted by the host. In the page, the host could take the
palette and the bytes and do the conversion and the scaling itself,
as `Hostdraw` does memdraw's general loop. On the Pi, the conversion
could move to the kernel's draw device (a picture in 8 bits with its
colour map, as Plan 9's `loadimage` of a `CMAP8` image). Expected: a
fifth to a quarter of doom's frame.

### 5. Cameltry's physics (medium, general)

The walls' hitboxes made once, the near walls found by their tile
rather than by a filter of all, the targets' bodies made once, and the
moon's inertia computed once. `plan_web.md`'s first item for
cameltry. Expected: a tick 3 to 5 times cheaper, which is the only
change that brings the game near its clock.

### 6. The translator's code (medium to large, every program)

What `Jit.ml` writes for each instruction today: the registers read
and written in the `R` array, the four flags written after each
instruction that sets them, the pc stored before each memory access,
the TLB looked at for each load and store. Then:

- the registers in JavaScript locals for a block's length, written
  back at its exits;
- a flag not written when the next instruction that reads flags comes
  after another that sets them all;
- the pc stored only on the paths that can fault;
- blocks linked directly to the next one.

Expected: 1.5 to 2.5 times the instructions a second, for every
program in the page. Measured by node's `jit_profile.sh` and the page's
own number.

### 7. Hardware divide (medium, general)

The Pi 1's processor has no divide instruction, so each `/` and `mod`
calls `__aeabi_idivmod`, a loop of dozens of instructions, and
`Memshape.fillpoly` divides once per edge per row (cameltry's walls).
The Pi 2's Cortex-A7 has `SDIV` and `UDIV`: mini-ml's and mini-cc's ARM
back ends emitting them for ARMv7, and mini-qemu running them, help the
Pi 2 too. The page would boot a Pi 2's kernel, or keep the Pi 1's
board with the two instructions added. Separately, `fillpoly`'s
crossing could be kept as a quotient and a remainder from one row to
the next.

### 8. WebAssembly for the blocks (large, every program)

`plan_web.md` tried larger JavaScript functions (a page's blocks in
one) and they were slower, because the browser takes longer to compile
them. WebAssembly compiles quickly, has 32-bit integers as they are,
and does not throw compiled code away, which is why v86 translates to
it. With the registers in its locals and a function per region,
perhaps 3 to 6 times stage 6's speed. Weeks, not days; to decide after
stage 6's numbers.

### 9. A smaller download: the card's copies (medium)

The card's programs repeat the same libraries (see the Status: 42 MB
with gzip, 15.5 with xz). Two ways, which add up:

- the page uncompresses a format with a long window: an LZMA (xz)
  decoder in OCaml, compiled by js_of_ocaml beside the board (the
  browser's DecompressionStream has gzip and deflate only). About
  15 MB to fetch, and as much added to the assets' history by each
  card, instead of 34.
- smaller programs: the linker takes only the units a program uses,
  if it takes a library whole today (the Makefile's comment of
  2026-10-07 says so; to check in the link maps first). That is for
  every card, the Pi's flashing and the self-hosted build too, not
  only the page.

## What to expect

Stages 2 to 4 cut doom's frame perhaps in half; stage 6 doubles the
instructions a second. Together, doom at 10 to 15 frames a second in
the page. Cameltry is near its clock once stage 0 is done
while its maze stands still, and at 15 frames a second while it turns:
stages 4 to 7 (the polygons, the physics, the translator, the
division) are for the turning maze. Stage 8 is what
would take both to full speed.

## Not this plan: netscape in the page

Found while measuring (the author: "why can't I run netscape from
m-IX? there is a browsers/netscape/"; "I can't access /progs/net/ on
m-ix.html"). netscape runs on today's card:
under Boot_bench with the web kernel and `_make/9pi/card.img`, it shows
its home page at 49 frames a second. The page's card is older. The
assets hold one card, committed on 2026-10-10 (`make website-mini`),
before `/progs/net` was put on the card (9da5f44da, 2026-10-20), so it
has no netscape, doom, maps or lynx, and `/boot/netscape does not
exist`. `make website-mini` again, then `?v=` in `docs/m-ix.html`,
puts them there. netscape would then show its home page but reach no
site: the web board has no network, and a browser cannot open a TCP
connection. That would need a relay on a server (a WebSocket to TCP,
as other emulators in a page do), which is a decision for the author.

## Status

2026-12-16: the plan and its measurements. Then (the author: "let's
run stage 0"; "let's switch to mini-ml for the web too"):

- Stage 0b done. ocaml-light no longer built the kernel at all
  (`Dev.ml`, line 129: a syntax error of ocaml-light's), so `make
  website-mini` failed. mkkernel has `WEB=1`: `-DWEB` to the C,
  `lib_machine/web/l.s` (host.s for mini-asm; mini-cc's second and third
  arguments are on the stack, loaded into R1 and R2), shim.c's
  `memmove` and `memset` asking the host first, and rt.c's young
  generation of 2M words and a half at its whole size. The MRC words in
  the linked image are GNU's (`eeff0f10`...).
- The boot of a kernel by ix's tools cleared its bss a word at a time:
  116 MB (libc's malloc arena of 64 MB, mini-ml's halves and young
  generation), about 116 million instructions. `pi1/l.s` now clears
  eight words a turn (opti:): the web kernel's boot 266 million
  instructions to 164 (ocaml-light's was 124). It is the Pi 1's and the
  Pi 2's boot too.
- `jit_check.sh` with the new kernel: the same console, no block
  differs, cameltry in a window.
- `make website-mini` run: the page's JavaScript, kernel and card in
  the assets, `docs/m-ix.html`'s `?v=` and sizes. The card is now 47 MB
  compressed (13 in October), the page's whole download about 50 MB.
  The 34 MB more: 28 programs more (26 MB of the file system's 41
  compressed are programs; netscape alone is 5.2 MB), the libraries
  that /examples builds with (`/lib/ml`, `/lib/c`: 5.4 MB), quake's
  data (4.7 MB), the PDFs and doom's WAD (3.5 MB), and the Pi 2's kernel
  beside the Pi 1's on the FAT (6 MB for the FAT, 2.6 in October).
- The page's own card, `make card-web` (2026-12-17): the everyday card
  without quake and its data, which draws less than a frame a second
  in a page. 42 MB compressed; `make website-mini` publishes it, and
  `MiniQemuWeb_test.py` boots it (110 programs in /bin, rio). Then
  without virtua (0.6 MB), the kernels on its FAT (5.5 MB: the page
  boots its own) and Principia's book (2 MB, on the card only when the
  clone is on the machine that builds it): 34 MB, 109 programs.
- What is left is mostly the same code many times: each program has
  its own copy of the libraries and the runtime (`sleep` is 400 KB,
  115 compressed; the 38 small utilities 5.4 MB compressed). gzip sees
  32 KB back, so it does not find a copy in the program before; with a
  long window the same 42 MB card is 17.8 MB (zstd -19 --long) or 15.5
  (xz -9e). Stage 9.
- In headless Chrome with them: cameltry in a window 55 frames a second
  with the maze still and **15 with it turning** (the board saturated
  at 60 million a second); doom 3.
