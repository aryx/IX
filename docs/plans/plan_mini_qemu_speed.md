# Plan: mini-qemu fast enough natively: the mouse, rio and a game in its window as they are under QEMU (`machine/raspberry/`, `machine/`, `kernels/9pi/`, `windows/`)

The author (2026-10-11), of `./mini-pi -g mini-9pi`: "we recently
optimize mini-pi for the web, including special code for the mouse
that was taking lots of time when processed by the usb stack. Could we
do the same for mini-qemu in native? Moving the cursor right now feels
sluggish and the cursor lags behind. Is there a way to optimize this
while not denaturating the code"; "note that qemu itself is fast and is
great at running mini-9pi kernel, as is"; "maybe, like we did for the
web, we could also have a special kernel build for mini-qemu, that
might help a bit, without cheating too much"; "same for the graphics,
which are currently very slow under mini-qemu but reasonably fast under
qemu (cameltry is pretty good under qemu, and on the real pi1)"; "maybe
this could be the start of a plan document to optimize the speed of
mini-qemu (native), which can relate to plan_web.md"; "maybe improving
mini-qemu in native can also help it when run on the web"; "ideally we
would not need those "cheats" but instead optimize globally things so
we don't need them"; "I'm mentioning the Cursor being an issue under
mini-qemu, but really the speed of many things is an issue (rio, games,
etc.)"; "ideally we do optimizations that benefit across all targets".

So, in this order of preference:

1. **What is slow for every machine** (the kernel's and the programs'
   own instructions): fixed there, it is faster on the Pi, under QEMU,
   under mini-qemu and in the page.
2. **What is slow in mini-qemu** (its interpreter, its loop, its
   window): fixed there, for every kernel it runs; what is the board's
   or the processor's helps the page too ([`plan_web.md`](plan_web.md)).
3. **What a kernel built for its host skips** (the page's kernel:
   `make ix-web`, `Kweb`, `Hostdraw`): the "cheats". Not taken here;
   what they would buy is measured below, to know what 1 and 2 are
   worth against them.

Its numbers: `machine/raspberry/tests/Boot_bench` (the board alone: a guest's
instructions, which no host changes, and its profile by
`guest_profile.py`) and `machine/raspberry/tests/window_lag.py` (new:
mini-qemu's own loop with its window, SDL's dummy driver, the mouse
over QMP: the board's time against ours). Seconds are this machine's
(64 cores, others busy on it), the emulator built by
`dune build --profile release`. **No number here is QEMU's or a real
board's: those are still to take.**

## What was measured (2026-10-11)

### The emulator's own speed

| what runs | million instructions a second of the host's |
|---|---|
| mini-9pi's boot to rc's prompt (389 million), release | 20.6 |
| the same, dune's default profile (bounds checked) | 13.0 |
| rio and a mouse that moves, release | 12 to 15 |
| under node, the interpreter (plan_web.md) | 7 |
| under node, the blocks translated to JavaScript | 28 |

The board says a microsecond is 30 instructions (`-ips 30`): **a
kernel that is busy asks 30 million a second of an interpreter that
gives 12 to 20.** Whatever is busy more than half of the time is late.
node with its translator runs the board's blocks faster than the
native interpreter does.

### The mouse (`Boot_bench kernel-pi1-ixu.img card.img -usb -idle 20 -move`)

Instructions for a second of the board's, the USB mouse moved 60 times
in it:

| | bare console | under rio |
|---|---|---|
| nothing moving | 1.9 | 2.0 |
| the mouse moving, before | 22.1 | 25.1 |
| the mouse moving, the cursor by its own loop (below) | 6.7 to 7.1 | 11.1 |
| the page's kernel (`kernel-pi1-web.img`: no USB, no cursor drawn) | | 5.2 to 5.7 |

Before, by `guest_profile.py`: Memimage 47%, Memgeneral 17%, Memchan
11%, the programs 5%: **three quarters were the cursor, drawn through
memdraw's general loop, 370,000 instructions a move** (256 pixels, each
read from three images, composed and written through tuples and
lists). The USB (the controller's registers, usbd's processes) was a
twentieth, not the cost plan_web.md's entry of the night gave it: the
page's kernel is fast for the cursor it does not draw.

The measure itself was wrong before today: `-move` sent the mouse one
way only, the cursor was at the screen's corner after six seconds and
no longer drawn, and the seconds after the tenth said 8.7 million
(docs/plans/bugs/ix.md). It goes there and back now.

### The window's loop (`window_lag.py`, rio, 30 moves a second: what the window gives, a sync a frame)

| | the board's time for a second of ours | idle |
|---|---|---|
| before | 0.5 s | 13% |
| the cursor's loop | 0.7 s | 70% |
| and SDL given the rows that changed | 0.7 s | 70% |
| and 30 ms of lateness caught up | 0.9 to 1.0 s | 75% |
| 60 moves a second (more than the window gives) | 0.6 s | 40% |

A board idle 70% of its time and still late: its bursts ran at the
host's speed, under the board's, and `Main.loop` gave up each
millisecond lost at once.

## Done (2026-10-11)

1. **For every machine: the cursor's draw**
   (`kernels/9pi/lib_graphics/lib_memdraw/Memdraw.ml`, `faster`): an
   image of one bit a pixel through a mask of one (Swcursor's `img1`
   and `mask1`) has a loop of its own, beside the character's: where
   the mask's bit is set, white or black by the source's. Its switch:
   `Memdraw.fast_bits`. The settled screen after 300 moves under rio is
   the same bytes with the kernel of before and this one.
2. **mini-qemu's window** (`machine/raspberry/video/Sdl_display.ml`): the frame's
   first to last changed rows copied and given to the texture, where
   the whole frame was, a byte at a time through a closure. No change
   by `window_lag.py`, whose SDL draws nowhere; not measured on a
   screen.
3. **mini-qemu's pace** (`machine/raspberry/Main.ml`, `late`): behind by under
   30 ms, the board catches up while its kernel waits; beyond, the
   time is lost as before. (Under a key's repeat, 160 ms: a key held
   100 ms of ours is at most 130 of the board's.)

Not rebuilt: the other images of mini-9pi (`kernel-pi1-web.img`, the
Pi 4's); the page's kernel draws no cursor and gains nothing from 1
unless `?input=usb`.

## To do, by what was measured

Global first; each to be measured before it is begun.

1. **A move's 110,000 instructions without rio, 180,000 with it**
   (what is left of 6.7 and 11.1 million). Bare: the programs (usbd)
   21%, `Memdraw.faster` 21% (the cursor's three draws: its place saved
   as 32 by 32 where it is 16 by 16, each draw's clip and its tests of
   what kind it is), memmove 8% (the rows to the framebuffer),
   `Array.iter` 5%, divisions 5%, `List.find`. Under rio a third is
   rio's own (plan_web.md: 60,000 a move, "not looked at"): what rio
   does at each move with no button down.
2. **An idle rio is 2 million instructions a second**, a quarter the
   programs', `Array.iter` 13%, divisions 10%: usbd asking the
   keyboard and the mouse. The page's kernel waits at 0.5.
3. **The boot: 389 million instructions**, where the page's kernel
   takes 122 by having the host move and fill bytes. The GC was a
   third of a profile that had rio's start in it (`mark_slice` 23%,
   `sweep_slice` 8%), memmove a tenth. What a faster memmove in the
   kernel's C and the GC's settings (`WEB_GC = s=2M,o=400`, the page's
   only) give on the Pi's kernel is not known.
4. **The interpreter: 20 million instructions a second.** No profile
   of the host yet (no `perf` on this machine): where an instruction's
   50 nanoseconds go (the decode cache's lookup, the MMU, the
   interrupt's test before each instruction, the closures) is the
   first thing to learn. A mouse that moves runs slower than a boot
   (12 to 15): switches of process, the TLB and the decoded
   instructions emptied each time. The translator of the page
   (`machine/raspberry/web/jit`) makes JavaScript; natively its like would be
   blocks of closures, or of host code.
5. **The board's clock.** `-ips 30` is a machine the host cannot be;
   the page measures what it runs and sets the board's pace by it
   (`paced`, `Board.set_ips`). The same natively would keep the clock
   ours when a game is busy all the time, at the price of a run not
   being the same twice (as in the page), so with a window only.
6. **The frame.** `Board.frame` copies the framebuffer (1.5 MB) 30
   times a second and the window compares it with the last; the
   board could say which rows were written (`Board.host_rows` knows
   for the page's kernel only: it sees the kernel's moves, not its
   stores).
7. **The games** (cameltry: "pretty good under qemu, and on the real
   pi1"). Not measured natively. `machine/raspberry/tests/game_profile.sh` is
   the page's way; plan_web.md's five things for cameltry (the
   physics' tick, the shapes outside the picture, `Memshape.fillpoly`'s
   division) are all of the first kind and are this plan's too.
8. **QEMU's and the Pi 1's numbers for the same sessions**, to know
   how far this is: the same `window_lag.py` under
   `qemu-system-arm`, a game's frames a second on the three.

9. **The page's blocks** (from
   [done/plan_web_speed.md](done/plan_web_speed.md), step 4, 2026-12-22).
   In Chrome the page's ceiling is about 10 million instructions a
   second with its JIT, 4.3 without (`MiniQemuWeb_test.py -query
   ips=200`): the slowest of the three pages, whose JIT gives 2.3x
   where u-ix.html's gives 5.4x. Chrome's profile of cameltry at
   `ips=200`: the translated blocks 56%, V8's own work 16%, the
   dispatch 8%. So what to look at is the code `machine/raspberry/web/jit`
   makes inside a block (the flags, the MMU's checks, the loads and
   stores), not the way between blocks.

   What was found and tried (2026-12-22), with jit_check.sh's rio and
   cameltry session under node (`Boot_jit`, the card of the assets):
   - Done: the table's slot by the key's bits above 2^16 too, and a
     slot's count no longer put back to 1 by another key. Two places of
     the same low 18 bits, 0x4635c and 0xc635c (rio's and cameltry's),
     took each other's slot, and cameltry's loop never came to the
     threshold: 11.5 million of its instructions ran in the interpreter,
     2 in 100 of all. At `-ips 200` the same 20 s of the board's took
     25.0 s where 32.8 (15.7 to 17.6 million instructions a second, 12%
     more). Chrome's `ips=200` rate stayed at 10.2 to 11.4, its
     interpreter already small in its profile (whether that page test
     met the collision was not looked at).
   - Counted then: of 45 million calls of `E.run`, 40 million found no
     block (a key under the threshold, or the instructions after one);
     a block runs 13 instructions on average; the interpreter's
     instructions inside blocks (`ex`) are 0.5 in 100, mostly VFP's.
   - Not kept: the registers and flags in locals of a block's function
     (loaded at its start, written back at each return and around
     `ex`): 13.0 s where 12.4 under node, and no clear change in Chrome
     (9.0 to 11.2 where 10.3 to 10.6).
   - Not kept: the page that each base register's last access found,
     kept in the block's locals so that the TLB is not looked at again
     for the same page. A hot block alone ran in 5.1 ns an instruction
     where 9.7 (node), but the session took 2 to 4 in 100 more time
     under node, and Chrome's rate was 10.9 to 11.4 where 10.2 to 11.4,
     within its noise.
   - Found then (2026-12-23): node runs a block's instruction in about
     18 ns, Chrome in about 50 (its share of the time at its rate).
     Chrome's V8 compresses pointers, so its small integers have 31
     bits, and a kernel address (0x80000000 and up) stored in an array
     of js_of_ocaml's is a number on the heap; node 18's have 32 bits.
     Measured in headless Chrome during cameltry (`--trace-gc`, and the
     sampling heap profiler of the debugging protocol, objects that the
     young collection took counted too): 53 MB allocated a second, 43
     in 100 by the blocks themselves, which allocate nothing else; 23 by
     `translate`'s closures at a TLB miss, 15 by
     `caml_js_wrap_callback`'s arguments at each call of OCaml's from a
     block. Collecting it costs little (0.8 ms a collection, about two a
     second); making the numbers costs.
   - Done: the registers in an Int32Array (`Jit.registers_in_words`,
     put in the state's place of `r`). Headless Chrome, cameltry at
     `ips=200`: 16.0 to 16.5 million instructions a second where 10.8
     to 11.0 (+49%), the boot's prompt after 21 s where 25 to 26 (-18%);
     node 2 to 6 in 100 less time.
   - Profile after it (Chrome, cameltry): the blocks 45 in 100 of the
     time, V8's own work ("(program)") 16, `E.run` 10, Board's `turn` 7,
     `E.TR` 5; `translate` and the callbacks allocate much but take 2
     in 100 of the time. Deoptimizations: about 16 a second, almost all
     of `caml_blit_bytes`, not a cost.
   - Not kept: the next pc left by the blocks in an Int32Array's cell
     (W[4]) and put in the state's next once per `E.run` (the state's
     record is a generic array, where a kernel's address is still a
     number on the heap). Chrome 15.6 to 17.7 million instructions a
     second where 16.2 to 16.8: within the noise.
   - Found, not fixed: of the 1.17 billion instructions of the session
     under node, 24 million are the interpreter's, each through the
     board's loop and an `E.run` that finds nothing. 18 million of them
     follow a place counted as cold that is reached thousands of times:
     two hot keys of one slot (0x80037bc8 and 0x17bc1, 0x801882c4 and
     0x800082a4: the bits xor'ed put the kernel's and a program's places
     together) take the slot in turn, each made after 200 asks and
     throwing the other out. The one-instruction blocks are also
     refused (a return, `add pc, lr, #0`, after a `bne`: 0.6 million
     times). A slot by Fibonacci's hashing (`Math.imul(key >>> 2,
     0x9E3779B1) >>> 16`: of 610 such places, 8 sharing a slot where
     122) was not kept: in Chrome no faster (15.0 to 15.5 million a
     second where 14.8 to 16.6) and the board's clock lower.
   - Found, open: what the guest does in 20 s of the board's depends on
     the translator's timing far more than on its speed. The session
     takes 436.9 million instructions under the interpreter, 440.2 with
     the translator, 475.3 with the Fibonacci slot; with `CHAIN` 64
     instead of 1024 it takes 1077.5, with 8192 1116.5. The extra is
     spread over the whole kernel (about 10 in 100 more in each region
     of the code), not one loop: the kernel is busy, not in WFI, for
     more of the board's time. So a page's speed measured in
     instructions a second, or by the board's clock, moves with that
     too, and a variant of the translator is only compared fairly on
     the same instructions (node at a fixed `-ips`, its count the
     same). What makes the kernel busy needs the web kernel's symbols
     (its map was in `_make`, removed since).
   - Found then (2026-12-23), with the web kernel built again for its
     map (`kernel.img.map`) and the translator counting the calls of
     each block's start: it was not the kernel but cameltry's frame
     loop (`Plan9_loop`'s `wake`). The guest's clock moves by the
     kernel's 10 ms ticks, so the time left to the next frame was
     10 ms give or take a rounding every third frame; a hair above,
     the alarm was asked a sleep of under a millisecond, none, and
     asked again until the clock moved. Same screens drawn (179 and
     173 draws), 3 times the syscalls (43,000 and 121,000), 535 or
     9,799 sleeps of 0 ms by the timing alone. Fixed (a6879b50): the
     same session now 400 to 402 million instructions with chains of
     64, 1024 or 8192. `Boot_bench` counts the screens shown
     (3d1c0528), the measure since: instructions a screen.
   - Then the kernel, by the same counts (the session's last 20 s,
     402.5 million instructions): `Proc.wakeup` by a loop and not
     `Array.iter` (-3.7%); `Fault.validaddr` with one page-table walk
     a page where two (-3.2%); the accounts' `/ 1000` and `mod 1000`
     skipped under 1000, a call to the C library's division each
     (-1.4%). 369.9 million in all (-8.1%), the same screens.
   - Found, not changed: Emmc's waits after a register write (2 to 20
     microseconds, emmc.c's, needed on the Pi 1) are 26 million
     instructions at `-ips 200`, but about 32 instructions each at a
     browser's speed; the timer-driven spins weigh by the `-ips`.
   - Still open, the next kernel costs: the page-table walk (`Mmu.walk`
     and `pa_of`, a `Some` a level, then a record and another `Some`:
     about 85 million with `get_le32` and `decode_page`); the wakeup's
     64 slots even so, inlined in the pipe's read and write (50
     million); `Hashtbl`'s `mod`; the clock's 10 ms (Plan 9's `nsec` is
     the microsecond's).
   - Still open: the state's `next` (`S[6]`) in kernel mode, a heap
     number; the allocations of `translate` at a TLB miss and of the
     callbacks.

## Not taken: the kernel built for its host

The page's kernel runs under the native mini-qemu already
(`Boot_bench` does it): with a `-hosted` of mini-qemu (the window's
keys and pointer by `Board.host_key` and `host_pointer`, the pointer's
shape an SDL cursor from `Board.host_shape`, `Hostdraw.install`) and an
option of mini-pi it would be the window's kernel: about 60 lines.
Measured: rio and 60 moves a second, 5.2 to 5.7 million instructions
where the Pi's kernel is now at 11.1; a boot of 122 million where 389;
and a cursor that is the host's never lags, whatever the board does.
Begun this morning and taken out when the author said what he would
rather have: it is the third kind, and after today's three changes the
mouse no longer needs it. It stays the fallback if 1 to 5 above do not
make rio and a game comfortable.

## Status

2026-10-11: the plan; the three changes of "Done"; `Boot_bench -move`
there and back; `window_lag.py`. Checked: `window_lag.py` at 30 moves
a second, the board at 0.9 to 1.0 of our clock where 0.5; the same
settled screen (rio, the cursor after 300 moves) by the kernel of
before and by this one; mini-ml compiles raspberry's 19 files and
kernels' 146; `dune build ./machine/raspberry ./tiny`. Not run: a window on a
screen, by a hand (the author's to try: `./mini-pi -g mini-9pi`);
QEMU; the Pi 1; the graphical sessions (`make -C kernels/9pi
check-windows`: minutes, and its first screens are known to be older
than the boot line); `make test-lite`; the page.
