# The optimizations, and what each one is worth

Three parts. Part 1, the frame-time optimizations of a month in the
graphics (lib_graphics, lib_playground, mini-9pi's drawing): O1 to
O31. Part 2, the compiler's: mini-ml's code and runtime, C1 to C56,
which every program of m-ix runs on (the author, 2026-10-23: "We had
one for the graphics part of IX but maybe we can have another part
for the compiler part"). Part 3, the history of m-IX building itself
in mini-9pi, from nearly five hours to 27 minutes, and of what moved
its time: mostly the kernel.

# Part 1: the frame-time optimizations of a month (the graphics)

The author, 2026-10-22, after Redraw was made to compare inside groups:
"we did lots of optimizations in lib_graphics and lib_playground and
also kernel/.../lib_graphics to reduce those fps; would be good to have
a good summary and what each opti brings and whether they are worth it
and whether some cancel each other" (in the last month), then "let's
add a notes_opti_inventory.md document".

Scope: 2026-09-22 to 2026-10-22. lib_graphics/, lib_playground/
(Redraw, Shape_render_software, the sdl, software, draw and ppm
platforms, Plan9_loop), mini-9pi's drawing code
(kernels/9pi/lib_graphics/lib_memdraw, lib_memlayer, devices/screen)
and the C it calls (kernels/lib_machine/libc.c, runtime.c). The
mini-ml, emulator and audio changes that moved the same numbers are in
"Adjacent", at the end.

Sources: `git log --since=2026-09-22`, the commit messages, the code's
OPTIMIZATION, opti: and old: comments, plans/plan_playground_speed.md,
plans/done/plan_playground_framebuffer.md, [notes_performance.md](notes_performance.md)
(section 1), [notes_font.md](notes_font.md) (section 5),
plans/bugs/ix.md, and the Playground's
`~/playground/docs/claude_notes/dev/notes_opti_ocaml.md`. Every number
is copied from them with the setting they give, except O30's, measured
for this note (`kernels/9pi/tests/perf/redraw.sh`). "QEMU" is mini-9pi
under qemu-system-arm (raspi1ap) on the author's host; a real board's
number says **Pi1**. Line numbers are those of 2026-10-22.

How to switch each one off at run time, where it can be: the flags are
gathered in [manuals/m-ix.md](../manuals/m-ix.md).

## Worth it?

Kept, the gain large and measured:
- The kernel's fast paths (O1, O2, O5, O6, O8-O10): mini-9pi's pixels
  went from 19 times slower than principia's C to faster than it for
  the games (30-33 fps against 10).
- Redraw (O16) and its draw-platform side (O30): a program that
  changes a little of its picture pays for that little. Tetris 2 fps to
  51 (software platform); mini-netscape's hover and mini-office's
  typing about three times faster (draw platform).
- Letters as one shape, a mask a letter, loaded once into the kernel
  (O27-O29): the text of a page went from strokes to copies.
- Messages written in place, `Display.load_sub` (O14, O15), the late
  frame not slept (O18): small code, the gain on every frame.
- The Pi1's caches (O11): the only measure on a board, 5 fps to about
  20.

Kept, but to measure again:
- mini-office's caches (O21, O22's kept group): made when a page was
  7,941 rectangles; since Letters a page is far fewer shapes, and the
  plan asks for each to be measured without.
- The collector's setting (O19): `heap=modest` turns it off in the
  programs that are slowest now (office, page, netscape, doom), its
  cost there not measured.
- The white skipped under a game's background (O20): measured once,
  beside another emulator; it applies to whole frames only, and O30
  sends cameltry's turning maze there anyway.

Doubtful:
- The images outside the heap with the lock released (O7, +423 lines):
  no gain ever shown, and it brought the byte-a-turn memcpy into the
  fills for eight days (Interactions, 6).
- The copied fast paths of the Playground (O13): no ix measure, and
  `Opti.enabled` has no switch outside the tests.

What cancels what (details in "Interactions"): O7 against O2 and O5's
memmove, until O9; the red late frame against O22, until O26;
`heap=modest` against O19; O30's boxes against O20. And two layers do
the same work: the draw platform's still-frame test and Redraw's.

## Summary table

| # | Name | Where (module, commit) | Gain recorded | LOC (git show) | Switch |
|---|---|---|---|---|---|
| O1 | Memdraw fast section (fills, copies, characters) | lib_memdraw/Memdraw `faster`, 7d27fd40 | boot to rc prompt under mini-qemu 323 s to 17.6 s (C: 17.2) | part of stage F's +1,203 | `Memdraw.fast` (ref, edited in source) |
| O2 | No divisions on the Pi1, word memmove | Memimage, Memdraw, libc.c memmove; 62881273 | `ls -l /bin` on the console: 61 s to 28.6 s (17.9 s on a quiet host; C 10 s) | +136 -30 | none (old: comments); `mini-pi -p c\|ocaml` switches the whole pixel library |
| O3 | Memdraw path from 32 bits to the screen's 16 | Memdraw, fd61f0c7 | 2.1 s of a 2.9 s Tetris frame (software platform) | ~31 lines | `Memdraw.fast` |
| O4 | `Memimage.load` one blit a row | Memimage `fast_load`, eedc5644 | load 0.22 s to 0.06 s (with O14); whole 480x480 frame 0.8 s to 0.42 s | Memimage +13 | `Memimage.fast_load` |
| O5 | Kernel fills and polygons: `solid`, `fillclip`, colour read once, pattern computed, `mem_rows`, unrolled narrow fill, Memshape edges kept, memmove 8 words | Memdraw, Memimage, Memshape, runtime.c, libc.c; 8779dd3d | TinyWolfenstein device 51-55 ms to 25, then 15; TinyCameltry device 19 to 12 ms (QEMU) | Memdraw +154 -9, Memshape +65 -21, Memimage +25, runtime.c +37, libc +13 | `fast`, `fast_pattern`, `fast_read`, `fast_rows` (refs) |
| O6 | Cursor: 1-bit image through a 1-bit mask | Memdraw `fast_bits`, a3fa43e0 | 370,000 instructions a move; 22M to 7M instr/s (bare console), 25M to 11M (rio), mini-qemu | +43 | `Memdraw.fast_bits` |
| O7 | Images outside the OCaml heap, copies in C with the lock released | runtime.c imag_*, Memimage, Kdraw, Memlayer; 571a997e | **not shown**: cameltry 22-24 fps (lock held) vs 23-24 (released); two cameltry 26-34 vs 27-42, QEMU 4 cores | +423 -18 | `/dev/swap` write "draw N" (`imag_unlock`, 0 = all locked) |
| O8 | Smoothed letters: byte-a-pixel mask fast path, blends kept | Memdraw `fast_grey`, 06d5e605 | general loop ~1,400 instr/pixel avoided; device k1 78/75 ms vs k8 82/82 ms; blends kept save 22-30 ms a frame | Memdraw +71, draw platform +34 -12 | `fast_grey`; `letters=bits` |
| O9 | `memcpy` is `memmove` (words) | libc.c, b11ab2e9 | netscape hover, device 93-100 ms to 78-84 (QEMU) | +14 -4 (with O24) | none (old: comment) |
| O10 | Fully covered 16-bit pixel: two byte stores, not a blit | Memdraw, 2753afbd | shapes 34-36 to 31 ms; device 53-55; a frame shown 66-72 (was 112 that morning) | +15 -1 | under `fast_grey` |
| O11 | Pi1 caches on (and 800 MHz) | lib_machine/pi1 start.s, machine.c (8779dd3d, run on the board in ec922dd1, 1d9dbcf1); a9396fc9 | **Pi1**: TinyCameltry 22 fps, TinyWolfenstein 19 moving; 5 for both with caches off. 800 MHz: "slightly faster", not measured | ~200 in lib_machine | `Main.caches`, `Main.careful`; config.txt |
| O12 | `Framebuffer.clear` of a grey by `Bytes.fill` | lib_graphics/core/Framebuffer, 9f7cd59a | 1M pixels 0.56 s to under 0.06 s; Tetris frame 1.36 s to 0.86 s (mini-ml, arm64) | ~5 | `Opti.enabled` |
| O13 | Playground's copied fast paths: `Fill.polygons_aa_sparse`, `Blit.draw_fast`, `Color.color_clamp` | lib_graphics/software/Fill, core/Blit, lib_playground/core/Color; 9f7cd59a, 78df4ad3 | `draw_fast`: see O31; the others not measured in ix | (copied) | `Opti.enabled` (Fill, Blit); none (Color) |
| O14 | `Display.load_sub`: one copy, one write a picture | lib_graphics/Display, eedc5644 | with O4: load 0.22 s to 0.06 s (four copies and 16 writes removed) | Display +20 -? | none |
| O15 | `Display` writes messages in its own bytes | lib_graphics/Display `long`, `message`; 8779dd3d | rectangle message 12,000 to ~1,000 instructions; Wolfenstein messages 39 to 19 ms (with O17) | +65 -24 | none (old: comment) |
| O16 | `Redraw`: only what changed between two frames | lib_playground/platforms/Redraw, fd61f0c7 | Tetris 51-52 fps vs 2 drawn whole (QEMU, software platform); 353,371 vs 143.9M instructions a frame | Redraw.ml +85 | `redraw=all` (`Redraw.enabled`); ix's own `redraw=each` for tests |
| O17 | Draw platform's short paths | draw/Playground_platform `fast`, 8779dd3d | Wolfenstein 82 to 65 ms a frame (with O15), Cameltry to 57 | +97 -14 | `fast` (ref, source) |
| O18 | Plan9_loop: no sleep when the frame is late | Plan9_loop, 8779dd3d | 5 ms a frame (plan) / 10 ms (bugs/ix.md row 133); with words kept: 65 to 55 ms | (part of +89 -24) | none |
| O19 | Collector for games: `space_overhead = 700` | Plan9_loop, lib_core/Gc, 8779dd3d | `ML_HEAP=4194304` alone: messages 14 to 7 ms; collector 18% to 10% of the program's instructions | Gc +15, Plan9_loop | `heap=modest` (0aca4a6e) turns it off: office, page, netscape (2fe7e116), mini-doom |
| O20 | The white not made under leading opaque rectangles | draw platform `show`, 3869d50c | Wolfenstein showing ~30 to 26-27 ms (QEMU, "measured once") | +68 -30 | `fast` |
| O21 | Office: layout and page letters kept; `Redraw.middle` | apps/office Office_page, Office_view; Redraw; 4b81bbed | Linux still page 25 ms to 1.5 (OCaml); update+view 5.4 to 1.0; mini-ml 17 to 1.4 | +91 -8 | `Opti.enabled` |
| O22 | `x == y` before `x = y` (still frame); page letters one kept group | draw platform show, Redraw, Office_view; 1c4d2bc6 | office on QEMU, still page: 43 ms to 10 a frame (view 11-13 to 1-3, showing 30 to 7) | +55 -6 | none for `==` (it costs nothing); glyphs group by `Opti.enabled` |
| O23 | Thin rectangle drawn as a line | draw platform, 0f8a2e3b | office sheet drag, showing 556 to 415 ms (messages 307 to 255, device 235 to 144); also renders better | +26 | none (old: kept) |
| O24 | Plan 9's bitmap font for a `Words` of 11-16 px | draw platform `bitmap`, 4f535b3a | TinyDrScheme changing frame 125 to 72 ms (QEMU) | +34 | `font=hershey` |
| O25 | A late game runs at most 8 ticks before a frame (was 30) | Plan9_loop `most`, 342743bf | cameltry under mini-qemu (-ips 12): 40 frames in 37.1 s to 26.6 s | +12 -2 | `late=N` (`late=30` = before) |
| O26 | Red late frame only on a changed picture (fixes a regression from 0386e770) | Plan9_loop, 068f2500 | mini-netscape at rest, about:home: 4 fps (show 250 ms every frame) to 45 fps, one frame drawn a second | +12 -1 | none |
| O27 | Text as a shape (`Letters`), a cached mask per letter on Linux | Shape_render_software, Letter_strokes, Playground; 29ef2439, 021f53db | Hacker News, a frame scrolled: OCaml 12 to 1.7 ms (100%), 29 to 4.3 (250%); mini-ml 107 to 9; with quarter-pixel masks 2.1 and 13 | +473 -5, then +22 -9 | none in ix for the Linux masks (old: comment) |
| O28 | A letter loaded once into a kernel image, then one draw message | draw platform, 2cb918e6 | about:home hover, QEMU: messages 220 to 20 ms, device 113 to 90 | +79 -2 | `letters=strokes` |
| O29 | Mask cut to the pixels the letter covers | Shape_render_software `mask_of`, b11ab2e9 | with O9: device 78-84 to 62-66 ms; shapes 51-58 to 31-35; frame shown 112 to 78 ms | ~24 | none (old: kept) |
| O30 | Stage B: the draw platform redraws `Redraw`'s boxes only; `Redraw` compares inside groups | Redraw, draw platform, Display `clip` (this note's commit) | mini-netscape hover 66 to 20-24 ms; mini-office typing 87 to 35-39; DrScheme 80 to 25-29; Tetris 39 to 17-20; cameltry 28 to 29-31 (QEMU) | +248 -49 | `redraw=all`, `redraw=top` |
| O31 | `Blit.draw_copy` (unscaled, whole-pixel blit) | lib_graphics/core/Blit (not committed on 2026-10-22) | mini-doom's 640x400 picture 21 ms by `draw_fast` to 1.7 (the Playground's notes_opti_ocaml.md) | +43 | `Opti.enabled` |

Correctness fix in the same area, no speed number: 29caa303 (Redraw's boxes
render the same pixels as the whole frame; `Framebuffer.part`;
`render_region` removed; "Not timed"; +77 -53).

## Details

### Kernel (mini-9pi's OCaml pixels)

**O1. Memdraw's fast section.** 7d27fd40 (2026-09-26, stage F, the pixels
in OCaml). One general loop with memdraw's arithmetic, and a separate
switchable `Memdraw.fast` for fills, copies and characters. The commit
message says: "the boot 323 s to rc's prompt under mini-qemu without it,
17.6 with, the C 17.2". Evidence: kernels/9pi/lib_graphics/lib_memdraw/Memdraw.ml:70-76
(comment: "19 times slower than 9pi's C to boot"), `faster` at :104. The
stage is 923 lines of OCaml for about 8,000 of C; the fast section's own
size is not given separately.

**O2. No divisions on the Pi1.** 62881273 (2026-09-27), and
docs/notes/notes_performance.md section 1. A profile had `__aeabi_idivmod` at 38%
(ARMv6 has no divide instruction). The fixes:
- divisions by 8 and 32 made shifts (`Memimage.bytex`, `fshr`, `cshr`,
  `units`; Memimage.ml:32), 61 s to 45 s;
- the character path's addresses computed once a row (`Memdraw.faster`,
  Memdraw.ml:126), 45 s to 32 s;
- `repeat`: a pattern built by doubling blits (Memimage.ml:224, 244);
- the flush without `String.sub` (`Machine.Phys.write_sub`, Memimage.ml:118);
- int `max` and `min` (Memimage.ml:17);
- `memmove` copies words whenever both ends share an alignment (libc.c).

The last four together brought it to 28.6 s. On a quieter host it was
17.9 s; the C pixels took 14 s under the profiler and 10 s without. rio
became "slow, but usable". The old code is kept in comments. Switch:
`mini-pi -p c|ocaml` (the whole pixel library); no flag for each change.

**O3. 32 to 16 bits.** fd61f0c7 (2026-10-07). A Memdraw path from a
program's 32-bit pixels to the 16-bit screen took "2.1 s of a frame's 2.9"
(the software platform, Tetris). The plan's survey gives it as 0.02 s after
the path, against 2.1 s before.

**O4. `fast_load`.** eedc5644 (2026-10-07). `Memimage.load` copies a row of
whole bytes with one blit, where it went a byte at a time through two
index-checking functions (Memimage.ml:257, 273). Together with O14, under
QEMU: the load 0.22 s to 0.06 s, a whole 480x480 frame 0.8 s to 0.42 s.
K2 (`Devdraw`'s `String.sub`, 0.013 s) and K3 were not done.

**O5. The kernel's part of "three times faster".** 8779dd3d (2026-10-08).
The changes:
- `Memdraw.solid` (Memdraw.ml:367): a polygon's and a line's runs written
  directly;
- a fill's rows by adding;
- the screen's pattern computed (`fast_pattern`, Memimage.ml:202);
- the colour read once and by its bytes (`fast_read`, Memimage.ml:138);
- `fillclip`;
- a narrow fill unrolled, and its rows by C (`mem_rows`, runtime.c:798,
  `fast_rows`);
- `Memshape.fillpoly`: the edges kept from row to row and sorted by
  integers (Memshape.ml:43);
- memmove forward, eight words a turn.

Numbers from the plan_playground_speed.md table (QEMU, 480x480, the right
arrow held):
- TinyWolfenstein: device 51-55 ms to 25 (first row), then 15 after fillclip.
- TinyCameltry: device 19 to 12 ms after the edges kept.
- The commit as a whole (with O15-O19 and mini-ml's work): Wolfenstein 100
  to 30 ms a frame (33 fps), Cameltry 100 to 26 (38 fps).
- In instructions: 9.9 million a Wolfenstein frame, the device's part 5.9M
  to 4.8M.
- Principia's C 9pi with the same programs: 10 fps (device 44-71 ms).

**O6. Cursor fast path.** a3fa43e0 (2026-10-11), bugs/ix.md row 170.
Swcursor's `img1` through `mask1` went through the general loop: 370,000
instructions a move. With `fast_bits` (Memdraw.ml:95, 332), mini-qemu's
board spends 7M instructions a second where it spent 22M (bare console),
and 11M where it spent 25M (rio). The same commit made a change in the
emulator (machine/raspberry/hosts/sdl/Sdl_display: only the changed rows given to the
texture). For that one it says "no gain seen by the measure".

**O7. imagmem.** 571a997e (2026-10-13).
- An arena outside OCaml's heap (`imag_alloc`), and `imag_copy`, `imag_rows`
  and `imag_flush` done in C with the kernel's lock released for 16 KB or
  more (runtime.c:700-790).
- Correctness costs: `imag_covers`, `Kdraw.busy` (the cursor's clock waits
  for the copy) and `imag_quiet`.
- The gain is explicitly "not shown": under QEMU, one run each, cameltry
  beside two others 22-24 fps with the lock held and 23-24 without; two
  cameltry 26-34 and 27-42. It was not run on a board.
- Switch: write "draw N" to /dev/swap (Devcons.ml:262).

**O8. `fast_grey`.** 06d5e605 (2026-10-21), notes_font.md section 5.
- An opaque colour through a k8 mask, with the general loop's arithmetic
  and its terms known. The blend of a coverage is kept for the next letter
  of the same colour (Memdraw.ml:258, 276).
- Device time for a frame (QEMU, the mouse on and off a link of about:home,
  40 frames, two runs): k1 78 and 75 ms, k8 82 and 82. "Without the blends
  kept, 22 to 30 ms more a frame."
- So smoothing costs a few ms over k1. The fast path is what keeps that
  cost small, against a general loop of ~1,400 instructions a pixel.
- Verified by tests/memdraw/run.sh (the same bytes as the general loop).

**O9. memcpy as memmove.** b11ab2e9 (2026-10-21), libc.c:95-109.
mini-qemu's samples put 27% of a hover frame in a byte-at-a-time `memcpy`
called by `imag_rows` (the frame's white, 1.2 MB). Device time went from
93-100 ms to 78-84 ms (QEMU, tests/perf/hover.sh).

**O10. Two bytes stored.** 2753afbd (2026-10-21), Memdraw.ml:292. A fully
covered 16-bit pixel is two byte stores, not a call of C
(`Bytes.blit_string`), which had been a third of a letter's pixels. Shapes
34-36 ms to 31; device 53-55 (white 9, copy 15); a frame shown 66-72 ms.
After this change the samples are flat: memmove 11%, Memdraw's loop 7%,
message handling about 10% spread over a dozen functions.

**O11. Caches on the Pi1.** Written in 8779dd3d from the manual. On the
board, 1d9dbcf1 fixed instruction-cache maintenance and ec922dd1 recorded:
"TinyCameltry 22 frames a second, TinyWolfenstein 19 when moving; with the
caches off both are at 5". a9396fc9 set 800 MHz in config.txt: "looks good,
slightly faster indeed", no number. This is the largest recorded real-board
gain. It is not drawing code, but every frame number on the Pi1 depends on
it.

### lib_graphics

**O12. Grey clear.** 9f7cd59a (2026-10-07, ix's own, labelled "ix:
optimization"). Framebuffer.ml:68-77: a million pixels by mini-ml on arm64
took 0.56 s set one by one and under 0.06 s filled. Tetris's frame went from
1.36 s to 0.86 s.

**O13. Copied from the playground.**
- `Fill.polygons_aa_sparse` (Fill.ml:184, 274) and `Color.color_clamp`
  (Color.ml:6) came in 9f7cd59a.
- `Blit.draw_fast` (Blit.ml:90) came in 78df4ad3.
- Opti.mli says their numbers are in the Playground's
  notes_opti_ocaml.md, which has `Color.color_clamp` (a polymorphic
  compare called per pixel) and `draw_fast`'s cost at 1:1 (O31); no
  number for `polygons_aa_sparse`. No ix measurement was found.
- Opti.mli's mention of an "o" key that switches them at run time is the
  playground's. In ix, `Opti.enabled` is set only by unit tests
  (lib_graphics/images/tests/Unit_blit.ml:88). No command-line flag was
  found.

**O14. `Display.load_sub`.** eedc5644, Display.ml:199. The pixels are copied
once into one message and written in one write: 921 KB, which the kernel
takes. Before, it was four copies and sixteen writes of 60 KB. The gain is
the shared one given under O4.

**O15. Messages in place.** 8779dd3d, Display.ml:9-12 (old: comment), 39,
75. A number used to be four `Buffer.add_char` calls, and each message had
a Buffer of its own: 12,000 instructions for a rectangle's 45 bytes. Now
"about 1,000". Together with O17, Wolfenstein's messages went from 39 ms to
19 ms (the frame 82 to 65 ms). `Display.long` is still 10% of a frame (160
instructions a number).

### lib_playground

**O16. Redraw.** fd61f0c7 (2026-10-07).
- Only the shapes that differ are rendered, in the boxes that changed, with
  the same pixels. It is used by the SDL, ppm and software platforms, not by
  the draw platform (until O30).
- Gain: Tetris 51-52 fps under QEMU against 2 fps drawn whole. A frame's
  change is 353,371 instructions against 143.9M for the whole frame.
- After M1 (eedc5644), the change frame rose to 487,427 instructions, "not
  explained".
- Switch: `redraw=all` (Redraw.ml `choose`; `Redraw.enabled`).

**O17. The draw platform's `fast`.** 8779dd3d,
draw/Playground_platform.ml:138:
- an ink cache of 256 slots (:162-185);
- a shape that is not turned placed by 8 products (:232, :351);
- a colour's name not parsed through a string (:153);
- a word's strokes kept (`written`, :331, emptied past 64);
- whole numbers compared where `Float.min` was called (350 instructions).

Combined with O15: 82 ms to 65 ms (Wolfenstein), 57 ms (Cameltry). With
O18: 55 and 50 ms.

**O18. No sleep when late.** 8779dd3d, Plan9_loop.ml:315-319, and bugs/ix.md
row 133. When the next tick was already due, the shortest sleep waited for
the kernel's next tick. The cost is given as "5 ms of each frame for
nothing" (plan) and as "10 ms a frame" (bugs row). A sleep of 0 (a yield)
replaced it. 1d9dbcf1 also keeps `/dev/bintime` open for
`Unix.gettimeofday`, where each call was an open, a read and a close,
several a frame. Not measured.

**O19. Collector setting.** 8779dd3d, Plan9_loop.ml:151-152. Before the
mini-ml float work, `ML_HEAP=4194304` alone took the messages from 14 ms to
7 ms. With the floats in place the collector was still 18% of the program's
instructions; with `space_overhead = 700` it is 10%. 0aca4a6e turned it off
by `heap=modest` for page and office ("NOT MEASURED: its effect on
mini-9pi"). Netscape (2fe7e116) and mini-doom also pass `heap=modest`.

**O20. White skipped under the background.** 3869d50c (2026-10-08),
draw platform :618. This is the first of a frame's four copies. Under QEMU
a Wolfenstein frame's showing is "26 to 27 ms where it was about 30,
measured once and beside another emulator".

**O21. Office caches and `Redraw.middle`.** 4b81bbed (2026-10-09).
- `Office_page.kept` (Office_page.ml:96, 111) keeps the layout while the
  document is the same value.
- `Office_view.glyphs_at` (Office_view.ml:51-72) keeps a page's letters as
  shapes.
- `Redraw.middle` (Redraw.ml:42) skips the shapes two frames share at both
  ends.
- Linux, a still page: 25 ms to 1.5 by OCaml's code; update and view 5.4 to
  1.0 ms; by mini-ml 17 to 1.4.
- "Not gained: a sheet dragged."

**O22. `x == y` first.** 1c4d2bc6 (2026-10-09), draw platform :575 and :603,
Redraw.ml:52. The draw platform's still-frame test was a structural `=` over
8,000 shapes. Now the letters are one kept group and physical equality is
tested first. QEMU, the mouse over a still page: view 11-13 ms to 1-3,
showing 30 to 7, the frame 43 ms to 10. "What the 7 are was not looked at."

**O23. Thin rectangle as a line.** 0f8a2e3b (2026-10-09), draw platform
:243-264. A rotated rectangle thinner than 1.5 px becomes the device's line.
The office sheet drag's showing went from 556 ms to 415 ms. The letters were
also drawn whole for the first time. As a result, recorded screens of
drscheme (138 pixels) and wolf (291 pixels) changed.

**O24. Plan 9 bitmap font for words.** 4f535b3a (2026-10-09), draw platform
:288-313. An upright `Words` of 11 to 16 px is drawn as one message a letter
with the default font. TinyDrScheme's changing frame went from 125 ms to
72 ms under QEMU. Switch: `font=hershey`.

**O25. Late ticks capped at 8.** 342743bf (2026-10-11), Plan9_loop.ml:62-63,
370. Under mini-qemu (-ips 12, the bare screen), cameltry's 40 frames took
26.6 s where they took 37.1 s; the game then runs slower than the clock. It
has "no effect where a frame takes under 133 ms". Switch: `late=N`.

**O26. Red frame regression fixed.** 0386e770 (2026-10-11) added a red frame
around a late game's picture. Because the frame was another picture, it
defeated the still-frame test. 068f2500 (2026-10-20): mini-netscape at rest
showed every frame (250 ms, 4 fps); now it runs at 45 fps with one frame
drawn a second (Plan9_loop.ml:447-450). bugs/ix.md row 219.

**O27. Letters and masks on Linux.** 29ef2439 and 021f53db (2026-10-20),
Shape_render_software.ml:284-360, notes_font.md section 5.
- A `Letters` shape for a run of text. On Linux it is drawn through a mask
  kept for each letter, size, look and scale (the table is emptied past
  4,096).
- Hacker News, a frame scrolled:

  | | strokes | masks, whole pixels | masks, quarter pixels |
  |---|---|---|---|
  | OCaml's code, 100% | 12 ms | 1.7 ms | 2.1 ms |
  | OCaml's code, 250% | 29 ms | 4.3 ms | |
  | mini-ml's code | 107 ms | 9 ms | 13 ms |

- Quarter-pixel positioning (16 masks a letter) was chosen over whole
  pixels for fidelity, at that cost.

**O28. A letter loaded once into the kernel.** 2cb918e6 (2026-10-20).
`mask_of`'s mask goes into a k1 image the first time a letter is used;
after that a letter is one draw message (the table is emptied past 2,048).
QEMU, about:home hover: messages 220 ms to 20, device 113 ms to 90. Switch:
`letters=strokes`.

**O29. Mask cut to the letter.** b11ab2e9, Shape_render_software.ml:320-327.
The mask's box had room for any letter: about 800 pixels a letter, where a
letter covers about 100. Together with O9, under QEMU:

| | before | memcpy | + masks cut |
|---|---|---|---|
| device | 93-100 | 78-84 | 62-66 |
| white | 24-25 | 11-13 | 12-13 |
| shapes (450 letters) | 51-58 | 47-56 | 31-35 |
| copy to the window | 17-18 | 16-18 | 18-19 |
| a frame shown | 112-113 | 97-98 | 78-79 |

On Linux the letters cover fewer pixels too; that was not measured.

**O30. Stage B: Redraw on the draw platform, inside groups.** 2026-10-22.
- The draw platform asks `Redraw.changed` for the boxes that changed
  (Redraw.ml `changed`); each box is made white, the device's clip set
  on it (`Display.clip`, Plan 9's `c` message), every shape asked again
  but those outside the box not sent (`shown`, eight places), then only
  the boxes copied to the window (draw platform `show_boxes`). A word's
  box is its strokes' and its Plan 9 font's (`font_boxes`).
- First version, top-level shapes compared only, as Redraw had always
  done: no gain. mini-netscape draws its page as one group, so a lit
  link changed that group, the 452 letters sent again and the diff paid
  besides: 79-88 ms against 66 whole. mini-office: 143-146 against 87.
- `Redraw.differ`: two groups at the same place compared by their
  members, as the lists at the top are; a changed member put back in
  its groups (`inside`) to ask its box.
- Then two traps, found by printing each frame's changes:
  - mini-office's page gains a member when a word is typed: groups of
    different sizes are compared by their members too.
  - A word typed that reflows a paragraph moves 1,500 words: their
    comparing took 3.6 s on mini-9pi, their bounds a second more, where
    a whole frame is 90 ms. Past 64 shapes left to compare, the whole
    picture (`many`).
- QEMU, ms a frame shown (tests/perf/redraw.sh; frames.sh for the
  games):

  | program, action | whole (`redraw=all`) | top only (`redraw=top`) | inside groups |
  |---|---|---|---|
  | mini-netscape, a link hovered | 66 | 79-88 | 20-24 |
  | mini-office, a line typed | 86-88 | 143-146 | 35-39 |
  | DrScheme, a line typed | 78-82 | 27-28 | 25-29 |
  | Tetris, a piece falling | 39 | 20 | 17-20 |
  | cameltry, the maze turning | 27-28 | 31-32 | 29-31 |

- Not helped: a game whose picture all moves (cameltry, Wolfenstein):
  the diff is paid, then the whole frame drawn, 2 ms more. mini-emacs
  does not go through the playground (lib_terminal's screen).
- Not measured: SDL on Linux, which takes the same `Redraw.differ`.
- The draw platform alone grew by 140 lines, a check in each primitive;
  a dangling `else` in one of them left cameltry's turned walls
  undrawn for a build (bugs/ix.md).

**O31. `Blit.draw_copy`.** Not committed on 2026-10-22,
Blit.ml:147-186. Used when a picture is drawn unscaled at whole pixels. The
Playground's notes_opti_ocaml.md: mini-doom's 640x400 picture 21 ms by
`draw_fast` (80 ns a pixel, each mapped back in floats), 1.7 ms by
`draw_copy`, the same pixels.

### Tried, reverted, or found worse

- **Two caches for mini-office's caret** (a text's layout kept whatever the
  caret; a kept group drawn once into an image of the draw platform's) were
  "taken out, not committed, not measured" (e7d1e470). The author said:
  "let's not add hacks around to optimize things".
- **0386e770's red frame** made a program at rest redraw every frame
  (4 fps); fixed in O26.
- **PIXEL=c** (principia's C memdraw) brought no gain for the games:
  Tetris 42-43 fps with Redraw, 2 whole (plan, "The rest"); b180cd1d says
  "principia's C pixels no faster". Principia's own C kernel ran the same
  games at 10 fps where mini-9pi reached 30-33.
- **The software platform** on mini-9pi for a game that redraws everything:
  Wolfenstein under 1 fps, Cameltry 2-3 (2026-10-07). mini-doom: under 1 fps
  (plan_playground_framebuffer.md).
- **Smoothed letters (k8)** are a little slower than k1 (82 against 75-78
  ms); this was accepted for readability. **Quarter-pixel masks** are
  slower than whole-pixel ones (1.7 to 2.1 ms, 9 to 13 ms); accepted for
  fidelity.
- **machine/raspberry/hosts/sdl/Sdl_display**, the changed rows only: "no gain seen"
  (a3fa43e0). mini-qemu's `-hosted` was "begun and taken out".
- **The imagmem lock release** (O7): a gain was never shown.
- **A program's hint `changes=all`** (2026-10-22, not committed): a
  picture that moves whole each frame drawn whole, Redraw's comparing
  skipped. Cameltry 27 ms a frame with it, 29-31 without. mini-doom
  (its frames new again since fbfc0317; before, the same two shown, 27
  ms whatever the mode), under QEMU, the up arrow held, 40 frames in
  5.0 to 5.3 s, the showing 56 to 59 ms in each mode (redraw=all, top,
  the default): its comparing stops at a first byte, nothing to save.
  The showing is the picture made at the window's size and sent whole
  (`picture`: draw_pixels, then a 'y' of 400 KB), not Redraw. The
  author: "does not seem worth it".
- **Postponed or not tried**: K5 (a 32-bit screen; accepted, not done), K8
  and F1 (a framebuffer in the program's memory, or /dev/framebuffer;
  proposed 2026-10-22, nothing begun), K2, K3, K6, K9, K10, M2, M3, M6.

## Interactions

1. **Two dirty-rectangle layers, and two still-frame tests.**
   - Redraw (user side) keeps `t.last` and returns no boxes when
     `old == shapes`. The draw platform has its own `win.last` with
     `x == y` before `x = y` (O22).
   - With O30 the draw platform calls `Redraw.changed`, so a frame is
     compared twice: by the platform's `win.last` (all of it, a still
     frame then not drawn) and by Redraw's `last` (only `==`, then the
     diff). The first could go, Redraw's `Some []` saying the same.
   - Below them the kernel's Memlayer also repaints only changes to the
     screen ("changes repainted", 7d27fd40).
   - The software platform on Plan 9 has had Redraw since fd61f0c7. The
     draw platform did not until O30. That is why Tetris (software, 51
     fps) and the draw-platform games (whole frames) had such different
     numbers.
2. **O20 against O30.** The white skipped under leading opaque rectangles
   applies only on the whole-frame path. `show_boxes` whitens each box
   unconditionally. So for a game where Redraw finds most of the picture
   changed (the "most" rule: over half the area means all of it), O20
   still matters; for partial frames it is bypassed. Cameltry's 2 ms
   lost with O30 are the diff, paid before that rule.
3. **O21 and O22 against O27 and O28.**
   - `Office_page.kept` and `Office_view.glyphs_at` were built when a page
     was 7,941 rectangle shapes.
   - After `Letters` (021f53db), a page is about one shape a letter (plan:
     "about 1,300 a page"). The plan says they are "taken out after, each
     measured without" if a frame is cheap without them.
   - Both are still in the code. Whether they are now redundant was not
     measured.
   - The `x == y` test is to stay, per the plan.
4. **O23 against O27 and O28.** "Thin rectangle as a line" was motivated by
   letter strokes. Since the letters became masks, it serves only
   `letters=strokes` and other thin rectangles (rules, map rays). It stays,
   because it is also what renders correctly.
5. **Two letter paths on mini-9pi.** `Words` use Plan 9's bitmap font (O24).
   `Letters` use the k8 mask images (O28 and O8). O30 needs `font_boxes`
   because a bitmap word's pixels are not its strokes' bounds. On Linux,
   `Words` are still Hershey strokes.
6. **memmove and memcpy, done three times.**
   - 62881273 (words when the alignment is shared), then 8779dd3d (forward,
     8 words a turn), then b11ab2e9 (memcpy is memmove).
   - Separately, mini-ml's runtime got word-at-a-time `blit_string` and
     `fill_string` in 8779dd3d, which libc's memmove "is a byte a turn"
     there.
   - 571a997e (O7) moved the fill's row repetition to C's `imag_rows`,
     which called the byte-at-a-time `memcpy`. Until b11ab2e9 (eight days
     later) that path was slower than memmove's words; it was 27% of a
     hover frame when found. Inference: O7 likely made fills slower in
     between. No measurement brackets it (see Open questions).
7. **O19 is cancelled for the programs that most need speed now.**
   mini-office, mini-page, mini-netscape and mini-doom all pass
   `heap=modest`. For them the collector's 18% to 10% gain does not apply.
   The effect of `heap=modest` on mini-9pi was "NOT MEASURED".
8. **The kernel's fast paths are only in the OCaml memdraw.**
   - `PIXEL=c` (kernels/9pi/lib_graphics/c/draw9.c, principia's C) has none
     of O1-O10. `Kdraw.busy` is false there. 571a997e: "PIXEL=c ... built?
     no".
   - The web build has a third route: `Memdraw.hosted` (Memdraw.ml:449-470)
     runs `Memgeneral` on the emulator's host (c05029d9). It is a "kernel
     built for its host" style path, which the author's rules make a last
     resort; it is limited to WEB=1.
9. **O25 and O26 interplay.** The 8-tick cap (O25) triggers the red frame
   (0386e770); the red frame broke the still-frame test (O26). So O25 and
   0386e770 together cancelled O22 for programs that are late at least
   once, until 068f2500.
10. **O14 and O4 against M6 and F1.** The load path was optimized for a
    whole frame given as pixels. mini-doom now goes through it at 7-10 ms
    unscaled but "ruinous" when scaled (draw platform). F1 (proposed) would
    bypass the draw device and make O4 and O14 irrelevant for such games.
11. **Redraw's cost grew after M1** (353,371 to 487,427 instructions,
    unexplained, suspected collector copies). This is an unexplained
    regression of O16 caused by another optimization.

## Adjacent (outside the scope, but in the same frame numbers)

- **mini-ml code generation** (8779dd3d; switch `mini-ml -calls`;
  all of the compiler's since, in Part 2):
  - `Gen.alloc_in_place`, `Lower.floats_in_place`, `Lower.calls_whole`.
  - Per-operation costs: a float product 63 to 20 instructions; a tuple 45
    to 17; another unit's 2-argument call 137 to 56.
  - Table rows: Wolfenstein 55 to 47 to 32 ms, Cameltry 50 to 35 to 22-26.
  - `Bytes.unsafe_get/set` as primitives (eedc5644): shapes 0.57 s to 0.36;
    a frame's shapes 144M to 115M instructions; Linux, five whole frames
    1.82 s to 1.28.
  - Runtime blit and fill a word at a time: a Tetris frame by the software
    platform, 103.7M to 80.2M instructions.
- **Audio's share of a frame**:
  - 543bf082: Tetris 3-5 fps until the tune had gone round, then 58, at
    mini-qemu -ips 200; 6.37 to 3.98 thousand million instructions for 840
    frames.
  - d47f0829: a game's frame without its drawing 6.2M to 1.9M instructions.
- **Text editors' screens** (lib_terminal's draw host, not lib_playground):
  - eb5378a5 (mini-turbopascal): 200 keys 1.37 s to 0.06 s; a key on
    mini-9pi 50-60 ms to 0-10 ms; switch `-nocache`.
  - 716bf6c0 (mini-emacs `Frame.cache`): a line down 2.0 to 0.2 ms (OCaml),
    7.0 to 0.5 ms (mini-ml); switch `-nocache`.
- **mini-qemu's pace** (a3fa43e0): the board caught up from 0.5 to 0.9-1.0
  of the host's clock at 30 moves a second.
- **mini-9pi's copy on write at fork** (2026-10-22, kernels/9pi/memory/Fault.ml;
  memory, not time): every Playground program forks four helpers at its
  start (the keys, the mouse, the clock, the keys held), and each got a
  copy of all its parent had touched. `page /lib/pdf/tex.pdf` under QEMU,
  `/dev/swap`'s user pages: 43,691 (170 MB of the Pi1's 352) to 28,327
  (110 MB); each helper had held 20 MB. Before it, troff.pdf's start
  failed at a fork and one zoom of tex.pdf ended mini-page (or rio, the
  next to ask). No switch: the stack is still copied at fork.

## Open questions (claims not verified)

1. Whether O7 (imag_rows calling the byte-at-a-time memcpy) made fills
   slower between 571a997e and b11ab2e9. No measurement brackets it; this
   is an inference from the code and b11ab2e9's profile.
2. Whether `Office_page.kept` and `Office_view.glyphs_at` (O21, O22) still
   gain anything since `Letters` (O27, O28). The plan asks for this measure;
   none found.
3. O31 was not committed on 2026-10-22: its number is the
   Playground's notes', not measured in ix.
4. The 5 ms (plan) against 10 ms (bugs/ix.md) for O18's sleep: the sources
   disagree.
5. O13's `polygons_aa_sparse`: no number in the Playground's notes nor
   in ix. In ix, `Opti.enabled` has no run-time switch outside tests,
   despite Opti.mli's "o" key text.
6. The kernel's `fast*` refs (`Memdraw.fast`, `fast_rows`, `fast_bits`,
   `fast_grey`, Memimage's `fast_read`, `fast_pattern`, `fast_load`) have
   no flag found that sets them at run time. Only `imag_unlock` does
   (/dev/swap). The draw platform's `fast` likewise. "Switchable" means by
   editing the source.
7. The O11 and Pi1 numbers are the only board measures. No candidate
   O12-O29 was measured on a board. All the later mini-netscape and office
   numbers are QEMU's.
8. The effect of `heap=modest` (cancelling O19) on mini-9pi frame times is
   recorded as not measured.
9. The Redraw instruction count rising after M1 (O16, Interaction 11) is
   unexplained in the source.
10. The LOC for O14 is mixed into eedc5644's Display.ml +20 lines; the
    other per-item LOC values are per commit and per file, not per
    optimization, where commits bundle several.

# Part 2: the compiler (mini-ml's code and runtime)

Scope: mini-ml's code generation (languages/ml: Lower, opti/, ssa/,
simple's Gen) and its runtime (languages/ml/runtime: the collector,
strings, floats), from the first passes (2026-09-27) to 6fea098e
(2026-10-23), C1 to C27; then plans/plan_ml_floats.md and
plans/plan_ml_speed.md, to 2026-10-28, C28 to C56. The programs they
serve: all of m-ix, its games on mini-9pi, and mini-ml itself (m-ix
built under m-ix).

Sources: the code's OPTIMIZATION and old: comments (each row says
where), plans/plan_mini_toolchain_optimization.md (its Status, a
section a step), plans/variants/opti.md and ssa.md (the -O passes and
the SSA back end, step by step), plans/plan_playground_speed.md (the
in-place ones), plans/plan_profiler.md, the commit messages, and the
Playground's `notes_opti_ocaml.md` (sections 27 and 28).

How it is measured: instructions, not seconds, counted on arm (the
Pi's) by mini-5i -s: `languages/ml/tests/bench.sh` (seven loops, each
a program's: pixels, limbs, samples, fib, tak, maps, sched),
`tests/macro.sh` (a frame of mini-doom, mini-quake and cameltry, frames
31 to 61; mini-ml compiling three of its units), and against
ocaml-light's arm ocamlopt `tests/count.sh` (O=5). Where the time
goes: mini-5i -prof and mini-prof (docs/man/1/prof.md); against OCaml
4.14 on the arm64 host, tests/icount.c (notes_profiling_techniques.md).
A row's numbers are the commit's, against the commit before it, the
same frames (the pictures compared byte for byte).

Switches: `mini-ml -O0` (none of opti/ and ssa/: the stack machine's
code as Lower makes it), `-O3` (all, the mkfiles' MLOPT since
2f68061d), `-O`, `-ssa`, `-Otails`, `-Oeqs` one at a time; `-calls`
turns off the in-place ones and the typed ones (C4 to C9, C13 to C15,
C19); `-unsafe-types` the typed ones (no types: no specialization);
`ML_YOUNG=0` the young generation (C12, Linux only). The runtime's C
has no switch: its old code is in old: comments.

## Worth it?

Kept, the gain large and measured:
- The SSA back end (C3) and the in-place operations (C4 to C7): the
  loops 0.57 to 0.91 of the simple back end's instructions, a block 9
  instructions where the call was 40, a float's product 14 where it
  was 65. Everything after builds on them.
- The young generation (C12): mini-doom's frame 0.64, mini-quake's
  0.78, cameltry's 0.58. The level's data was copied at every
  collection.
- The types used (C9, C13 to C15, C19): the comparisons and the
  stores that the type checker sees on ints, floats, strings. Typed
  float comparisons were 14% of mini-doom's frame; the int ones made
  fib's test 2 instructions where it was 11.
- The floats not boxed (C28 to C30, C38 to C40): mini-virtuaracing's
  frame 0.55 and then 53.3 million where it was 63.5, mini-quake's 0.80;
  a float's arithmetic, comparison, floor, sign and C's exp in the
  processor's registers, a block only where the float leaves as a
  word.
- Stage 1's calls (C31 to C35): mini-doom's frame 0.843, mini-virtuaracing's
  0.897; the code 3% larger (mini-ml's 8%), the build slower (inlining).
- On the Pi 2 (the only board measure): mini-doom outside rio, full
  screen, "24fps often" after C12 and mini-9pi's scaled draw (Part 1's
  scope), where it had been about 15 on a large area.

Kept, worth less than they cost in lines, or measured once:
- The young generation for the compiler itself: mini-ml compiling
  0.96 only (a compiler keeps most of what it makes), and the write
  barrier costs a loop storing ints 1.06 until C13.
- R14 as a value register on arm (C20): 0.988 of a frame.
- `-O`'s tails and eqs (C1, C2): measured on the loops alone; most of
  what they did, ssa's back end does too.

Tried and not kept (each in the plan's Status): the collector calling
`copy` only for a pointer into the space collected, twice (with one
generation and with two, about 1% more instructions each time: C's
test costs what the call did); a young generation of 256K words,
OCaml's (2% slower than 1M); no jump to the next block the first time (mini-ld removed it in
fib; not in mini-doom's span loop, so C17 was done after all).

## Summary table

| # | Name | Where (module, commit) | Gain recorded | LOC | Switch |
|---|---|---|---|---|---|
| C1 | Self tail call a jump into the body | opti/Opti `tails`, b1bf3791 | `loops` 7.97 to 6.13 times ocamlopt's instructions (arm64) | (opti/: 138 in all) | `-Otails`, `-O` |
| C2 | `x = k` (k an int) a word's comparison | opti/Opti `eqs`, b1bf3791 | with C1, tak 2.76 to 2.58 times ocamlopt's | (opti/) | `-Oeqs`, `-O` |
| C3 | The SSA back end: values in registers by their loops' weight, constants made where read, parallel moves, a comparison fused with its branch, small constants as operands, opti's refs | ssa/ (Ssa_build, Alloc, Emit), 08a1014f's five steps (variants/ssa.md) | of simple's instructions, arm: pixels 0.67, limbs 0.64, sched 0.74, fib 0.82; with C1, C2 (`-O3` against `-O0`): mini-doom's frame 0.86, mini-quake's 0.83, mini-ml compiling 0.89 | +262 | `-ssa`, `-O3`; `-O0` |
| C4 | A block taken from the heap in place (ml_hp, ml_limit), C only when full | Emit `alloc_in_place` (Gen's until 2026-10-27); 8779dd3d | a block 40 instructions to 9; with C5, sched 36.55M to 22.15M (4.63 to 2.81 times ocamlopt's), maps 0.80 times ocamlopt's | (+272 with C5, C6) | `-calls` |
| C5 | `f a b` in one call when f takes two (the closure's curry function compared) | Lower `calls_whole`, 8779dd3d | another unit's 2-argument call 137 instructions to 56 | (above) | `-calls` |
| C6 | A float's arithmetic by the processor, a block in place | Lower `floats_in_place`, Gen, Emit; 8779dd3d | `x *. y` 65 instructions to 14 (arm); a float's product 63 to 20 (Part 1) | (above) | `-calls` |
| C7 | An unchecked byte and a string's length in place | Lower `strings_in_place`, eedc5644 | a byte stored was 73 instructions on arm, 45 of them the call (taken off); a frame's shapes 144M to 115M | (eedc5644) | `-calls` |
| C8 | A checked byte (`s.[i]`, `Bytes.set`) in place, the index compared with the length | Lower, Gen `byte_bound`, Emit; a97f54ab | `ml_string_get` and its `bound` were 6.5% of a compile | (+152 with C9-C11, C27) | `-calls` |
| C9 | `=`, `<`... on ints, chars, booleans, `()` an integers' compare | Typing `places`, Lower `immediates`; a97f54ab | fib's `n < 2` 11 instructions to 2; with C8, C10, C11, C27: mini-ml compiling 9.22G to 7.23G (0.78), mini-doom's frame 0.89, fib 0.62 | (above) | `-calls`, `-unsafe-types` |
| C10 | A block of 5 to 16 fields (obj_block) taken in place | Emit, a97f54ab | obj_block was 4.4% of a compile | (above) | `-calls` (in_place) |
| C11 | ssa's frame without the stack code's slots; a parameter in a register | Emit `base`, Alloc; a97f54ab | fib's frame 9 words to 3 (7 zeroed a call to 1); mini-ml compiling Lower.ml 0.95 | (above) | none (old: kept) |
| C12 | A young generation (1M words), minor collections into the half; the write barrier `ml_modify`; none for a block made since the last safepoint | runtime gc.c, Gen `modify` and `startup`, Emit; cae00ad4 | mini-doom's frame 0.64, mini-quake's 0.78, cameltry's 0.58, maps 0.65, mini-ml compiling 0.96; the barrier: limbs 1.06, pixels 1.02, samples 1.04 | +270 | `ML_YOUNG=0` (Linux); `-gas` none |
| C13 | No barrier for a stored int, char, bool, `()` | Typing, Lower, Ir's `SetField`/`SetIndex` bool; 19b70c51 | limbs and pixels back to before C12 (0.94, 0.98) | (+131 with C14, C15) | `-calls`, `-unsafe-types` |
| C14 | `=`, `<>` on strings: their words compared; the polymorphic ones too for two strings | Lower `string_eqs`, runtime strings.c `string_equal`, compare.c; 19b70c51 | with C13, C15: mini-ml compiling 0.96 | (above) | `-calls` (typed part) |
| C15 | Float comparisons by the processor (CMPD, FCMPD; false of a NaN) | Lower `float_cmps`, Ir `FloatCmp`, Gen, Emit; 19b70c51 | with C13, C14: mini-doom's frame 0.83, mini-quake's 0.83, samples 0.82 (compare was 14% of a frame) | (above) | `-calls` |
| C16 | `land`, `lor`, `lxor` with a small constant an immediate | Emit `op_imm`, 6fea098e | with C17: mini-doom's frame 18.30M to 17.99M | (+160 with C17-C22) | `-O0` |
| C17 | No jump to the block written next; a branch to it negated | Emit, 6fea098e | (with C16) | (above) | `-O0` |
| C18 | `floor`, `ceil` by the processor's conversion within an int's range | runtime floats.c `ml_floor`, 6fea098e | the C library's floor and modf, 5% of a frame, to 1.9% | (above) | none (old: comment) |
| C19 | `min`, `max` (Pervasives', Int's, and a unit's `let min = Int.min`) inline on ints and floats | Typing `min_max_globals`, Lower `min_max`; 6fea098e | with C18: 17.99M to 17.07M | (above) | `-calls` |
| C20 | arm: R14 a sixth value register where nothing does a BL but a call | Emit `calls_bl`, 6fea098e | 17.07M to 16.86M; the span's temporaries no longer stored and loaded | (above) | `-O0` |
| C21 | arm: an unchecked byte at a shifted register offset (`R8->1(R1)`) | Emit, 6fea098e | with C22: 16.86M to 16.43M; the span's loop 47 instructions a pixel to 39 (with C16-C20) | (above) | `-O0` |
| C22 | `/` and `mod` by a constant power of two by shifts | Emit `op_imm`, 6fea098e | (with C21); all of 6fea098e: mini-ml compiling 6.52G to 6.07G (0.93) | (above) | `-O0` |
| C23 | The runtime's blit and fill a word at a time | runtime strings.c `move_bytes`, `fill_string` (Part 1, Adjacent) | a Tetris frame by the software platform 103.7M to 80.2M instructions | small | none |
| C24 | The runtime's input copies the channel's buffer at once | runtime io.c `caml_input`, 7342e787 | mini-doom's start 651M to 568M; every program reading files | small | none |
| C25 | mini-ml's own heap three times what is alive (space_overhead 200) | languages/ml/Main.ml, 64393712 | a compile 10% fewer instructions (45 collections to 28) | +1 | the line itself |
| C26 | The heap's half 4 MB at the start on Plan 9 | runtime gc.c `HEAPSTART`, ab01afe9 | a compile on the card (mini-9pi, QEMU) 4.3 s to 4.05 s, with the card's cache | +1 | `ML_HEAP` (Linux) |
| C27 | `compare` on strings a word at a time while they are the same | runtime compare.c `cmp`, a97f54ab | (in C9's 0.78) | +10 | none (old: comment) |
| C28 | Floats not boxed in a function: a double in a floating-point register, boxed where it leaves as a word; `Float.Array` flat (Double_array_tag) | ssa/Unbox, Alloc's doubles and Dmem, Ir's FloatIndex, lib_core Float.Array; 6b76f50d (plan_ml_floats.md) | mini-virtuaracing's frame 201.1M to 111.0M (0.55), mini-quake's 0.80, mini-doom's 0.92, floats bench 0.69 | +306, C +95, lib_core +83 | `-boxed-floats` |
| C29 | `floor`, `ceil` by the processor in ssa's code (2^52 added and taken off, a step) | Ir `FloatRound`, Emit `round`; 5325d485 | with C30: mini-virtuaracing's frame 63.5M to 53.3M (ceil's call was 22%) | (+87 with C30) | `-calls`, `-boxed-floats` |
| C30 | A word read as a double unboxed once after its definition; a float literal once at the entry | Unbox `unboxed`, 5325d485 | (with C29) | (above) | `-boxed-floats` |
| C31 | Curry functions shared up to 16 arguments (7 before); their block stored without the barrier | Lower `shared_most`, the start object; 88b5dda9 | mini-doom's frame 0.94, mini-quake's 0.92 (a copy of HEAD); 33 KB a program | (+473 with C32-C35) | none |
| C32 | Small frames: no value-stack frame for a function with no value in memory; no machine frame for one that calls nothing by BL | Emit, 88b5dda9 | after C31: 0.99, 0.97; `sq x = x * x + 1` 15 instructions to 9 | (above) | `-full-frames` |
| C33 | A value in no block has no slot (the phis taken out, the values Unbox replaced) | Alloc, 88b5dda9 | the largest of stage 1 (Float.min's 13 slots of 15 zeroed a call) | (above) | none |
| C34 | Two values in memory whose lives do not meet share a slot | Alloc, 88b5dda9 | mini-doom 0.995, mini-ml compiling 0.989, 1% less code | (above) | `-own-slots` |
| C35 | Inlining of small functions (16 nodes), in the unit and from the summaries of the build directory's units (X.inline, OCaml's .cmx), with a `.depend` | Lower, simple/Summary, mkfiles/depend.rc; 88b5dda9 | all of stage 1: mini-doom's frame 0.843, mini-quake's 0.932, mini-virtuaracing's 0.897, mini-ml compiling 0.970; mini-doom 1.029 larger, mini-ml 1.078 | (above; mkfiles +146) | `-inline n`, `-O3` |
| C36 | Integers untagged inside a function where their bits are known small (bytes, shifts, masks, sums) | ssa/Untag, 683bcee7 | mini-doom's frame 0.941 (its span 35 instructions a pixel to 25), mini-quake's 0.980, mini-ml compiling 0.984, pixels 0.920 | +272 | `-tagged-ints` |
| C37 | A float's comparison read only by its branch made by the branch (CMPD then B.cond) | Emit `fused` `Floats`, 076a65b1 | mini-virtuaracing's frame 0.979, mini-doom's 0.988, mini-quake's 0.994 | +36 | `-O0` |
| C38 | A product by a small constant without MUL; `-.x` and `abs x` on doubles; on arm a Float.Array's address in one ADD | Emit `op_imm`, `findex`, Unbox's Float1; 694a7ba6 | with lib_audio's own (Adjacent): mini-virtuaracing's frame 0.907, mini-quake's 0.939, mini-doom's 0.990 | +58 | `-O0`, `-boxed-floats` |
| C39 | The C library's exp without its calls of floor and ldexp (the same bits) | lib_core/libc/port/exp.c, ffe3c8b9 | exp 202 instructions a call on arm to 130; mini-rebirth's second 1.94G to 1.82G (two builds from nothing, 694a7ba6's tree and 6020ad2f's) | +16 | none (old: comment) |
| C40 | C's math functions (exp, log, pow, tanh...) called on doubles: no block for the argument nor the result | Lower `float_calls`, Ir `FloatCall`, Emit; plan_ml_speed.md's 3c | mini-rebirth's second 0.927, mini-quake's frame 0.973, mini-doom's 0.992, samples 0.822 | +44 | `-calls`, `-boxed-floats` |
| C41 | A double boxed in the one block that reads it as a word, when that block cannot run again but through the double's | Unbox (box where read), plan_ml_speed.md's 3d | mini-rebirth's second 0.956 (Svf.solved boxed three floats a call, Filter.chain its sum at each turn), mini-doom's frame 0.988, floats bench 0.954 | +48 | `-boxed-floats` |
| C42 | An int32's add, xor, shifts... by the processor, its result's block taken in place (on arm an int32 is a block) | Lower `ints_in_place`, Ir `Int32`, Emit; plan_ml_speed.md's 4a | the sha bench (lib_crypto's Sha256) 17.89M instructions to 6.95M on arm (0.388) | +77 | `-calls` |
| C43 | The start object's functions (the curry functions, ml_program) compiled by ssa with -ssa, as a unit's, not by simple's stack machine | Gen `startup`'s compile, CLI; 2026-10-27 (with the open coding out of Gen) | mini-ml compiling its three units 0.861, mini-doom's frame 0.976 | (in -249) | `-O0` |
| C44 | Bytes' and String's little-endian 16 and 32 bits read and written in place (arm: a byte at a time), the index checked | Lower, Ir `BytesGet`/`BytesSet`, Emit, lib_core's Bytes; plan_ml_speed.md's 4b | tiny-machine's paint session natively 3.28 s to 2.67 (its memory's reads were a quarter of it), mini-ml compiling 0.988 | +80, C +58 | `-calls` |
| C45 | x \|> f, f @@ x and ignore as OCaml's externals, x \|> g a the call g a x; lnot an xor in place: no call of Pervasives' in another directory's unit | Lower's app (%revapply, %apply), prim (%lnot); lib_core's Pervasives; plan_ml_speed.md's 4c | tiny-machine's paint session 0.925, mini-ml compiling 0.986 | +11, lib_core +11 | none (old: kept) |
| C46 | The assembler's branches to labels by an array, not List.assoc in the list of all (quadratic in a unit's branches) | assembler's Parser_asm, which mini-ml runs on its output; plan_ml_speed.md's 2026-10-28 | mini-ml compiling 0.980 | +6 (assembler) | none (old: kept) |
| C47 | A match of four constructors or more by a jump table to each one's first clause, past its test (CASE, BCASE); the linker's pool never inside a table | Lower's switch and match_cases, Ir `Switch`, the SSA passes, Emit, Gen, Gas, linker's Arm layout; plan_ml_speed.md's 4d | tests/bench/interp.ml 0.722, tiny-machine 0.99, mini-ml compiling 1.000 | +135, linker +7 | `-linear-matches` |
| C48 | mini-ld's arm64 literal pool by a Hashtbl beside its list, not List.assoc_opt in thousands of entries | linker's Arm64.layout; plan_ml_speed.md's 2026-10-28 | mini-ml's arm64 link 8.14 s to 3.06, the same bytes | +9 (linker) | none (old: kept) |
| C49 | mini-ld's -map: a TEXT found by its op and named by its operand, not every instruction printed to find the TEXTs | linker's CLI; plan_ml_speed.md's 2026-10-28 | the Pi 2's link of mini-ml (arm, mini-5i) 0.741, the same bytes | +4 (linker) | none (old: kept) |
| C50 | What Marshal reads made in the old generation, not promoted from the young one (OCaml's intern_alloc) | the runtime's gc.c (ml_old_begin, ml_old_end), lib_core's Marshal.from_string; plan_ml_speed.md's 2026-10-28 | mini-cat's link on arm 0.911; Marshal's reading on arm64 0.65 | +60 (runtime +50, lib_core +10) | none (old: kept) |
| C51 | A large block of no pointers (bytes, strings, float arrays of YOUNG / 2 words or more) in memory of its own from the system, marked by a major collection and given back when dead, not copied in the half (OCaml's major heap does not move a block past Max_young_wosize) | the runtime's gc.c (large_alloc, large_mark, large_sweep), unix.c's m_free; mini-5i's mmap and munmap; plan_ml_speed.md's 2026-10-28 | mini-5i built by mini-ml runs (its arm program's data, 642 MB, was past a half: out of memory), 1.64 times the OCaml build's time; large.ml 31 MB at most for 300 MB made | +159 (runtime), +39 (machine) | none (old: comment) |
| C52 | Constants folded: a toplevel int, char or constant constructor where it is used, a primitive or comparison of constants computed (the target's 31 or 63 bits), an if on a constant its branch; a unit's constants in its summary (ocamlopt's Closure, Value_const) | simple/Fold, Summary's constants, CLI's -no-fold; plan_ml_speed.md's 2026-10-28 | mini-doom's frame 0.984, mini-quake's 0.998, mini-ml compiling 0.999; sizes equal or smaller | +216 (Fold 209, CLI and Summary 7) | -no-fold |
| C53 | Constants of another directory's summaries (lib_core's), found by -I as ocamlopt's .cmx, their functions not taken; -depend's lines on those summaries (ocamldep -native's); Sys.word_size and int_size the externals %word_size and %int_size | CLI's summaries and depend, mkconfig's STDSUM (mkprog, mklib), lib_core's Sys, Fold, Lower; plan_ml_speed.md's 2026-10-28 | mini-5i on arm64 0.855 (Bits.native folded, ult32 and ule32 inlined), 8 KB smaller | +27, lib_core +6, mkfiles +5 | none (old: comment) |
| C54 | ssa/'s classic passes: a computation made twice made once (Cse, dominator-based value numbering, constants numbered) and a loop's invariants before it (Licm), the pure instructions only; not great in practice for now | ssa/Cse, ssa/Licm, Emit's ssa; bench/matrix.ml; plan_ml_speed.md's 2026-10-28 stage 3 | mini-doom's frame 0.990, mini-quake's 0.991, virtua's 0.994, mini-ml compiling 0.9995; bench/matrix 0.793 | +268 | -no-cse, -no-licm |
| C55 | The collector's scan in assembly: scan_copies with copy in it, by hand on arm and arm64 (mini-cc's code keeps every variable in memory: 20 instructions a field, 80 a block copied), as ocaml-light's allocation is in its arm.S | the runtime's scan_arm.s and scan_arm64.s, gc.c's struct Scan, lib_core's libc.a; plan_ml_speed.md's 2026-10-28 | mini-ml compiling 0.853 (Ssa_build.ml 0.830, its collector 519 to 194 million), mini-doom's frame 0.983 | +297 (runtime: gc.c +73, the scans 224) | gc.c's C (a kernel's, gcc's) |
| C56 | The scan back in C: scan_copies with copy's work in its loop, next, lo and hi in variables, the runtime by mini-cc's ssa/ (registers, post-indexed accesses), C55's assembly gone | gc.c's scan_copies, lib_core's mkfile (-simple -O -ssa for runtime.c); plan_ml_speed.md's 2026-10-29, plan_cc_ssa.md | mini-ml compiling 1.0003 of C55's (5,202.3 million); mini-doom's frame 0.986 of C55's | -242 (runtime: gc.c -18, the scans -224) | C55's scan_arm.s, scan_arm64.s |
| C57 | Inlining's bound 24 nodes at -O3 (16 before); [@inline] inlined whatever its size (54486f87) | CLI's -O3, Lower.inline_most | against 16, over 61 frames: mini-quake 4.21% fewer instructions, mini-doom 1.90%, cameltry 0.15%; mini-ml compiling 0.41%; the programs 3.2% to 5.9% larger (32: 4.31%, 2.88%, 0.95%, 7.6% to 9.2% larger); languages/ml/tests/inline_limit.sh | +0 | `-inline 16` |
| C58 | The registers to the densest values: a value's weight (its uses, 8 times a loop level) over the points it is live at, a temporary before a value carried around the loop | Alloc's density | at one commit against the weight alone: mini-doom 0.12% fewer instructions over 61 frames, mini-quake 0.07% more, mini-ml compiling 0.11% fewer; mini-quake's turbulent without its pairs 24.7 to 16.6 million (its pixel loop's temporaries in registers) | +14 | `-by-uses` |

LOC are net lines of languages/ml (comments included, tests not), by
commit where a commit has several rows. The ledger of
plans/done/plan_ml_bootstrap.md has them line by line.

## Details

**C1, C2: opti/'s passes (`-O`).** IR in, IR out, Lower's own
instructions, so the simple back end is the same with them or without
(the author: "those opti must be optional and not pollute the existing
simple code path"). Measured first by `mini-5i -t` on `loops`: a self
tail call was a whole call with its prologue, and `n = 0` tested at
run time that both were integers. Where they stop: fib's cost was its
calls and `n < 2` an order, which needs the types (C9, done later)
and a back end of its own (C3).

**C3: ssa/, the optimizing back end.** variants/ssa.md decided it
(Braun et al.'s SSA from the stack code, its own registers and
liveness, simple's ABI kept). Its five steps, each measured
(variants/ssa.md's table): the in-place operations as simple's (+100:
pixels 3.26 to 1.41 of simple's), opti's refs (a ref that does not
escape a variable: ocaml-light's Simplif.eliminate_ref) and drops
(+51), constants made where read and the values' registers, arm's
R4-R8 (+40: 1.00), the values chosen by their loops' weight (+34:
0.82), a comparison read only by its branch fused with it and small
constants as operands (+37: 0.67). No value lives in a register across
a call or an allocation: the collector finds every root on the value
stack, which keeps the runtime unchanged.

**C4 to C7: in place (plan_playground_speed.md, M1b and M4a).** "In
place" is open coding: a primitive of the runtime (a C function) written
by the compiler as the processor's instructions where it is used, not
called; the runtime's function only on the rare path (no room in the
heap). Not inlining, which copies an ML function's body (C35): here
the compiler knows each primitive's meaning, one by one (Lower.mli).
ssa's sequences are Emit's (a section of them); simple's Gen calls the
runtime for each since 2026-10-27 (it was in place there too), the
start object's functions ssa's with -ssa. What
the games' profile on mini-9pi named first: every allocation and every
float operation a call of C. ml_hp and ml_limit made the runtime's
globals so the generated code bumps the pointer itself; a closure's
first field (its curry function) says its arity, so `f a b` calls the
code at once when f takes two (C5). Bounded: at most 16 fields (arm64's
short offsets).

**C8 to C11 and C27 (a97f54ab).** mini-prof on mini-ml compiling its
Typing.ml (arm): the collector 30%, compare 5%, obj_block 4.4%, the
checked byte's calls 6.5%. The types were "forgotten before Lower"
(Ir's header said so): the type checker now records, at each
comparison, its type by its place in the text (Ast.span), and Lower
reads that table; a place seen at two types (an expression copied) is
not specialized unless both are. C11: in SSA the stack code's slots are
values, so the frame needs none of them, and fewer slots are zeroed at
each call.

**C12: generations (cae00ad4).** The young generation is where every
block is born; a minor collection copies its survivors after the
half's last block; Cheney's two halves are the major collection.
`ml_modify`, in the start object (assembly: it may change only R0 and
the scratch register, since the code around keeps values in the
others), remembers an old field that receives a young block; Emit
leaves it out for a constant and for a block made since the last
safepoint. Why the compiler gains little: Typing.ml's compile had 109
minor collections and 3 major where there had been 28; the copy fell
from 526M to 349M instructions, but a compiler keeps its trees, types
and code to the end of the unit, so its survivors are many, and the
barrier's 2.7M calls cost 50M. The games keep their level and make a
frame's floats: there it is a third of the frame.

**C13 to C15 (19b70c51).** The same records as C9, extended: the
stores (an array's, a ref's, a field's) with the type of what they
store, and the comparisons on floats and strings. C15 was found in
mini-doom's profile: the renderer's tests (`back.floor >=
front.ceiling`) were each the runtime's compare, which finds what its
operands are; ssa's Emit had no float comparison of its own (simple's
Gen tested for two floats at run time).

**C16 to C22 (6fea098e).** Item by item from mini-prof on a frame of
mini-doom (its game commit's), each measured. The span loop
(map_plane, 15% of a frame), its instructions read by `mini-prof -a`:
`mov r2, #127; and r8, r8, r2` (C16), `b` to the next instruction
(C17), two temporaries stored and loaded back for want of registers
(C20), a byte's address untagged and added in three instructions
(C21). C19 needed the aliases: mini-doom's renderer says
`let min = Int.min and max = Int.max` in five modules, so its calls
named those, not Int's; a unit's top-level alias of min or max is now
one too (each definition has its own symbol, so a later `let min =`
of something else is not taken for it). C22 was `fineangles / 4` at
each of mini-doom's sines: on arm a division is a call of principia's
`_div`, a bit a turn.

**C28 to C30: the floats (plan_ml_floats.md).** mini-virtuaracing's
frame was a float's block at every operation. Unbox finds the values
that are doubles (what an arithmetic, a conversion, a Float.Array's
read make, and the phis they reach) and gives them floating-point
registers; a box is made only where one leaves as a word (a call's
argument, a store, a return). A double never stays in a register
across a call (C's and ML's code use them all); in memory it has a
slot of the machine stack, which the collector does not scan. Not in a
function with a handler. The same commit fixed C12's table of old
fields, which made the collector scan the whole old generation at
each minor collection once float arrays were stored into (Interactions,
6).

**C31 to C35: stage 1, calls (plan_ml_speed.md).** A frame of mini-doom
made 114 thousand ML calls, a fifth of them under 60 instructions, and
7% of its time was the curry functions of 8 and 10 arguments. C33 was
found because inlining made it show: values that were gone (the phis
Ssa_build.simplify took out, those Unbox replaced) each kept a slot,
zeroed at each call. C35 reads only the
summaries in the unit's own build directory (another directory's, such
as lib_core's Float.min in a game, would be stale when that library
changes, since mini-mk does not remake the program's unit).

**C36: stage 2.** Unbox's idea for the integers: a value whose bits
are known small keeps no tag inside the function, and is tagged once
where it leaves. Every int untagged was weighed and not done: a sum
that may pass 31 bits needs two instructions before a comparison, a
shift or a division.

**C37 to C40: stage 3 and the floats' calls.** Found in
mini-virtuaracing's and mini-rebirth's profiles. C38's `-.x` was a new
block each (arm's 5a has no ABSD nor NEGD: the sign bit is changed in
memory). C40: `exp` was the runtime's exp_float, which reads a block
and makes one with copy_double; now the doubles are stored where 5c
and 7c put a double argument and C's own function is called, its
result in F0. C41 was found by counting the boxes rebirth makes
(`mini-prof -a`, each `vstr dN, [r0]` after a block taken): 7.5
million a second, the first two made after a definition for a read
much later, or never on that path.

**C23 to C26: the runtime.** Measured by the programs they were for
(Part 1's Tetris for C23, mini-doom's start for C24, mini-ml for C25
and C26). C25 is a line in mini-ml's Main (Gc.set), C26 a define.

## Interactions

1. C12's barrier against the loops that store ints: limbs 1.06,
   pixels 1.02, until C13 took it off the stores the type checker sees
   as ints. A store of a float into an array (samples) still calls
   `ml_modify` (a new float is young).
2. C9's record of the types is what C13, C14, C15 and C19 extend: one
   table of places, one pass over the unit once it is checked.
3. Most of the later rows are ssa's Emit only (C10, C11, C16, C17, C20,
   C21, C22): with `-O0` the program has none of them. The mkfiles
   build with `-O3`.
4. The objects built before C12 and after must not be linked together
   (mini-mk does not remake an object when only the compiler changes):
   an old object stores without the barrier. The `_mk` trees were
   rebuilt from nothing on 2026-10-23 (Part 2's commits since need no
   rebuild: their old objects are slower, not wrong). Not so after C31:
   an object of before calls start objects the new mini-ml no longer
   makes (the card's build: "undefined: ml_curry9_0"), and a measure
   of a compiler compared the old one with itself; since 6020ad2f the
   objects depend on the compiler's file.
5. Measures against measures: the C library's memmove, made each
   machine's assembly by another session the same day (7001c4be,
   b70d2add), changed mini-doom's frame too; C13 to C15 were measured
   on a copy of the tree with the memmove of before, and C16 to C22 on
   HEAD's, each against its own baseline.
6. C28's float arrays against C12's write barrier: storing floats
   into an old array filled the table of old fields, and the full
   table made the collector scan the whole old generation at each
   minor collection (mini-virtuaracing's frame 1.56 times HEAD's).
   The table now asks for a minor collection at seven eighths
   (gc.c's refs_soon).
7. C40 against C39: both make exp cheaper. C39's 130 instructions a
   call are the C library's; C40 takes off the blocks around the
   call, so each counts whatever the other does.

## Adjacent (outside the scope, in the same numbers)

- mini-rebirth's own (694a7ba6, with C38): lib_audio and rebirth on
  Float.Array, calls not made (a filter's tan once, the biquads in one
  function), an iterative FFT for the spectrum, lib_playground's
  Basics operators as externals (a value of another directory's unit
  is not inlined: each + was a closure's call). Its second of sound
  5.54 thousand million instructions to 1.94 (0.35), most of it these.
- The C library's memmove and memset in each machine's assembly, and
  the runtime's `move_bytes` its memmove (7001c4be, b70d2add):
  another session's, not measured here.
- A block past the largest (9f1766f4, a fix, not an optimization):
  mini-doom's song rendered whole was 8 million floats, past a 32-bit
  header's size; with C12 the collector walked garbage. mini-doom's
  music is now played a block at a time (`Audio.play_midi`).

## Open questions (claims not verified)

1. The board: only mini-doom on the Pi 2 after C12 (24 fps, with
   Part 1's scaled draw). None of C1 to C27 was timed alone on a board;
   instructions are not cycles (C18's conversion, C15's VFP compare, a
   load from a slot against a register).
2. Against OCaml 4.14 on the arm64 host (notes_profiling_techniques.md,
   tests/icount.c): mini-doom's frame 2.5 times OCaml's before C15;
   not measured again since C15 to C22.
3. m-ix built under m-ix on the card: 176 minutes before C8; not run
   since. (Run since: Part 3 has its times. What C8 to C58 gave the
   build was never measured alone.)
4. Division by a variable on arm, 4.8% of mini-doom's frame and 3.4%
   of a compile, is principia's `_div`: CLZ needs ix's assembler to
   have it, the VFP's division would put the FPU in every C program's
   integer division, kernels' too. Not decided.
5. C12's young generation size (1M words) was chosen by one compile's
   measure (Typing.ml) against 256K; not measured for the games.

# Part 3: m-IX building itself (the self build's history)

The author, 2026-11-20, after the same history was written for t-IX
(tiny/README.md, "How it became fast"): "can we do this history of
opti, especially related to the self build, but this time for m-ix?".

`make self-mix` (kernels/9pi's `make self`, tests/self.sh) builds
m-IX's libraries and programs, 85 directories, with m-IX's own tools
(mini-mk, mini-ml, mini-cc, mini-ld...) inside mini-9pi, on a Pi 2
that QEMU emulates. It then compares each file with the same build's
on Linux, byte for byte. The first whole build took nearly five hours.
It now takes 23 minutes, on four cores, with a kernel that m-IX's own
compiler built (33 in CI's image, where it took 70 three days before).

This part is a history, not an inventory: it tells which changes moved
the build's time, in their order, and which did not. The compiler's
own optimizations are Part 2's rows (C1 to C58), and this part only
says which of them the build felt. Every number is copied from the
plans, with the setting they give:
[plan_self_hosting.md](../plans/done/plan_self_hosting.md) (October),
[plan_9pi_self_speed.md](../plans/plan_9pi_self_speed.md) (November)
and [plan_multicore.md](../plans/plan_multicore.md). The times are
mk's on the card under QEMU on the author's Mac, unless CI is named.

## The times

| the whole build | when | cores | what had changed |
|---|---|---|---|
| 4 h 52 min | 2026-10-21 | 1 | the first whole build (74 directories) |
| 2 h 59 min | 2026-10-21 | 1 | the card's cache, mini-ar, the recipes |
| 176 min | 2026-10-22 | 1 | the same build run again, by `make self` |
| 55 to 60 min (about 85 in CI) | 2026-11-15 | 1 | the compiler's optimizations after that (Part 2's C8 to C58) |
| 48 min | 2026-11-18 | 1 | the kernel's changes below; the Pi 2's kernel built by mini-ml (85 directories) |
| 27 min | 2026-11-19 | 4 | the four cores, and the memory of a link |
| 42 min, and 26 on four cores | 2026-11-20 | 1 and 4 | mk's walks, a library's list of its units |
| 23 min | 2026-11-23 | 4 | the file system's cache a clock |

In CI's image, on GitHub's runner, where QEMU is slower than on the
author's Mac: 70 minutes on the card on 2026-11-20, 33 on 2026-11-23,
the job 47 minutes in all where it was 88. A four-core time on the Mac
moves with the Mac's own load by up to a tenth (1,547 s, then 1,735 s
for the same build on another day), so a change is compared on the
same day, or by an account of /dev/lockstat it does not touch.

For comparison: the same build on Linux, by the tools that OCaml
compiled, takes 90 s with one job. The same build by m-IX's own ARM
programs under qemu-arm, with Linux's kernel in place of mini-9pi,
takes about 20 minutes. That is the floor: what the compiler's code
and QEMU's translation cost, without mini-9pi. So on one core the
kernel and the emulated machine now cost about 2.4 times the floor,
where they cost about 3.

Two stretches of the table were not measured step by step. From 176
minutes to about an hour, three weeks passed with no whole build: the
compiler changed all the while (mini-ml compiling three of its own
units went from 9.22 G instructions to 5.2 G, Part 2), and so did the
tree. And CI's nightly build failed each night from 2026-10-30 to
2026-11-18, so the times of November were first measured on
`make self-quick`, a part of lib_core and two programs: 52 s on the
card on 2026-11-17, and 21 s the day after.

## What moved it, in order

**October: the card and the tools.** A compile of Pervasives took
0.07 s on Linux and 7.0 s on the card. The PC sampled through QEMU's
gdb stub said where: the SD card's driver 40%, mini-ml 40% (a quarter
of it its collector), the rest of the kernel 20%.

- *The file system's cache from 2 MB to 32 MB.* The cache was smaller
  than mini-ml itself (2.7 MB) and was forgotten whole when full, so
  each compile read the compiler from the card again, a word at a
  time. 7.0 s to 5.1 s.
- *Writes kept and written later*, by 1 MB or each second, by a kernel
  process. 5.1 s to 4.3 s.
- *A program's first heap 4 MB on Plan 9* (C26). 4.3 s to 4.05 s.
- *mini-ar keeps a member's source and names beside its bytes*, so
  that updating an archive no longer reads every object.
- *The recipes without their `mkdir` and `ls`*: up to ten processes a
  unit, a fifth of a library's time in mk's own part.

Together: 4 h 52 min to 2 h 59 min, the libraries 2.3 times faster.

**Late October: the compiler.** mini-ml's code and runtime became
faster for every program, the compiler included: the checked bytes and
the typed comparisons in place (C8 to C11: a compile 0.78 of its
instructions), the collector's scan (C55, C56: 0.85), the start
object's functions compiled by the SSA back end (C43: 0.86), and the
linker's own slow places (C46, C48, C49). None of these was timed on
the card alone.

**November: the kernel**
([plan_9pi_self_speed.md](../plans/plan_9pi_self_speed.md)). The
kernel was more than half of the build's time (57% by its own clock),
its page faults alone 36%. Each
step is make self-quick's time on one core.

- *A program's text is kept after its last process* (Plan 9's cached
  images). The next exec of the same file gets its pages at once,
  where it read them from the file system's cache again at each exec:
  a third of all the pages given were a program's text. 52 s to 32 s,
  the largest single gain, and more than the pages' own cost: QEMU
  also translated each program's code again at each run.
- */boot's programs kept too* (rc, echo, bind), one line: 32 s to 26 s.
- *The SD card by the DMA controller*, one request for a transfer's
  sectors where the driver took each word from a register: 26 s to
  23 s.
- *The file system's searches.* A file made looked for a free inode
  from the first one, a read for each of the card's 5,000; a name
  looked up in a directory made a list of all its entries. 24 s to
  22 s. (t-IX's kernel had the same lookup, and the same fix, three
  days before.)
- *A failed call no longer flushes the card.* A name that is not there
  is a call that fails, and each wrote the waiting blocks: 3,500 opens
  of a build, 20 to 118 ms each.
- *The lock's waiters no longer read the clock at each try*: a
  device's access, which QEMU serves one core at a time.

**November: the cores.** Four cores gave 1.1 times at first: mk did run
four jobs at once, but each took 2.4 times as long, because half of a
compile is the kernel's and the kernel has one lock.

- *The kernel's half made smaller* (all of the above) took the ratio
  to 1.5, then 1.6.
- *A directory's two serial steps.* The dependencies are computed by as
  many mini-ml as there are cores, and the archive is written from the
  objects' bytes where each object was read as a value and written
  again: 1.6 billion instructions for lib_core.a. lib_core: 1.7 times
  on four cores.
- *The kernel built by m-IX's own tools.* ocaml-light's kernel ran out
  of memory in a whole build (its malloc never gives back), one of the
  reasons the build failed each night. The Pi 2's kernel is now
  mini-ml's, with the cores' start, the lock and each core's stacks
  written for it.
- *The memory of four links at once.* A program of mini-ml's held the
  half of its heap in use and the one just emptied: about 310 MB for
  120 alive, and four mini-ld at once did not fit in the Pi 2's
  847 MB. The runtime now gives the emptied half back, and mini-ld
  shares its operands (193 MB alive after loading mini-netscape, where
  it was 305).

The whole build: 27 minutes on four cores against 48 on one, 1.8
times, all 85 directories built, the 2,919 files Linux's byte for
byte.

**Late November: mk, the kernel's lock, the file system's cache.** A
third of the one-core build was in no tool at all, and the kernel's
own clock said why once it counted each process's time.

- *mk's walks* (228996ad). A node of the graph not ready to be made
  was walked again through every path to it, at each walk: in
  editors/emacs/hosts/draw, whose units name each other and all wait for
  the generated ones, 108 walks of 46 million arcs, mk computing all
  the while its recipe ran on the same core. A node looked at and left
  is now left alone for the rest of the walk: 954,000 arcs, the
  directory 78 s where it was 275.
- *A library's list of its units, written with it* (01084bf6). Each
  program's link listed a library's members with mini-ar, which read
  the whole library each time: 388 runs, 250 s. Both together: one
  core 2,881 s to 2,521, four cores 1,620 s to 1,547.
- *The kernel's lock, measured* (ecd81d51, 0861f231, c870037a).
  /dev/waits says how long each core spins for the lock, /dev/lockstat
  what the lock is held for (each system call by its name and device,
  each fault by its kind, each kernel process), and self.yml prints
  both at each run. The four-core build held it 84% of the time, each
  core spinning half of its: the reads and writes of the card's file
  system first, 740 s of 1,444.
- *The file system's cache a clock, up to 128 MB* (38fc7375). Its
  32 MB were forgotten whole when full, 57 times in a build, and what
  the build reads again and again (the compilers, lib_core.a) went
  with the rest. Now one piece is given back at a time, the first not
  used since the clock's hand passed (Multics' second chance), while
  the machine keeps 64 MB free: 472,066 reads of the card to 174,498,
  mk 1,727 s to 1,387, the lock held 1,085 s where it was 1,444.
- *Writes clustered, reads ahead, inodes and names kept* (b722e43a,
  BSD's cluster_write and readahead, Linux's dentries). The card's
  commands went from 174,498 reads to 26,290 and 143,797 writes to
  11,181, and its time did not move: under QEMU the card costs by the
  byte, not by the command. Open's time under the lock 40% less,
  Stat's 45%, the lock held about 5% less. Kept for the boards, where
  a command waits for the card.
- *mini-ld's memory, again* (8708184c). With mk faster, more links ran
  at once, and four mini-ld no longer fitted in the Pi 2's 847 MB: CI
  failed two nights in games. Of mini-netscape's 1.08 million
  instructions, 50,223 lists of operands were different and 56
  opcodes: each is now kept once, and a TEXT's frame and locals moved
  from every instruction into the TEXT's opcode. Live words at the
  link's most, 28 million to 16, the same bytes linked.

## Tried and not kept

The plan records these with their measures. They matter as much as
the gains, since several looked certain from the profile.

- Zeroing a page eight words a turn, and not zeroing a page a fork
  copies whole: nothing. Under QEMU the cost is the number of stores,
  and the zeroing was not where it seemed.
- Pages zeroed ahead while the core is idle: one core is never idle
  in a build.
- rc writing its variables to /env only when changed: the system
  calls halved (158,000 to 79,000) and the time did not move. Those
  were the cheap calls.
- The kernel's lock given back during a card's transfer, twice: a
  second slower each time.
- A table of the names looked up, blocks of 4,096 bytes on the card, a
  program's data pages kept beside its text: each within the runs'
  spread.
- Division in software made shorter: 8.4% of the kernel's instructions
  by mini-qemu's profile, and nothing under QEMU, which runs a loop of
  registers best. Kept for the boards.

One mistake of method is worth keeping too. Three comparisons of
2026-11-17 said "no gain" and had compared a kernel with itself: the
changed files had been copied with times older than the objects, so
nothing was built again. The kernel now shows a stamp, the checksum of
its objects, and tests/self.sh prints it beside each time.

And one of CI's. On 2026-11-23 three runs of self.yml were still going
after three hours, twice the run that passed before, and looked like a
build that hangs. Their logs, read once they were cancelled, said the
build had barely begun: Docker's apt-get had fetched its 388 MB from
Ubuntu's archive at 70 kB/s, up to 100 minutes of it. The image now
takes them from Azure's copy of the archive, where GitHub's runners
are (9a2a1d42). A slow run is read by the image's steps first, then by
the card.

## Where it stands

The goals were 25 minutes on one core and under 10 on four. The build
is at 42 and 23. On 2026-11-19 memory bound the four cores more than
the kernel's lock, some links waiting for pages; mini-ld's memory is
cut since, and what bounds them now is the lock, measured at each run:
held 78% of the four-core build, each core spinning 592 s of mk's
1,387 (and 75% in CI's image). The card's file system is no longer
first among what holds it. The next things to cut, by /dev/lockstat:
the pages zeroed for the programs (fault-zero, about 230 s, 42 GB of
pages for 13,000 programs), the card's transfers, polled with the lock
held (about 390 s), and the mini-ml kernel's own speed (make
self-quick 26 s on one core where ocaml-light's kernel took 21). The
zeroing ahead of time was tried and not kept (above), when a core was
never idle; zeroing outside the lock is another change.

Against t-IX's history (50 minutes to 6): t-IX gained most from its
emulator and its compilers, which were simple and slow, and its four
cores then gave 2 times. m-IX's compiler had been optimized already
for its games, and its emulator is QEMU, so the build's gains came
from the kernel: what it does at each exec, at each fault and at each
access to the card.
