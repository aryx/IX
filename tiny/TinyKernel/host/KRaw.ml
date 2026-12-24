(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* tiny-machine's memory, for a program built by OCaml: what
 * KGraphics.ml and the programs over it ask of a machine, so that
 * they run on the host too, where they are tested first
 * (plan_tiny_windows.md). On tiny-machine these names are externals,
 * functions of C (TinyKernel/machine/kruntime.c's peekb and pokeb) and of
 * assembly (TinyKernel/machine/kdraw.s's rows); tiny-ml reads `open KRaw`
 * and leaves it. Here they are an array's, of the machine's 16 MB, an
 * address the same number in both: the screen's 1024 by 768 bytes are at
 * 0xf00000, and [ppm] writes them as tiny-machine -screen does. *)

let mem = Bytes.make 0x1000000 '\000'
let peekb_ a = Char.code (Bytes.get mem a)
let pokeb_ a v = Bytes.set mem a (Char.chr (v land 255))
(* a word, 4 bytes, the low first, as kruntime.c's peek and poke *)
let peek_ a =
  peekb_ a lor (peekb_ (a + 1) lsl 8) lor (peekb_ (a + 2) lsl 16)
  lor (peekb_ (a + 3) lsl 24)
let poke_ a v =
  for k = 0 to 3 do pokeb_ (a + k) ((v lsr (8 * k)) land 255) done

(* a row's n bytes: copied from the first (as kdraw.s's loop: not
 * Bytes.blit, which looks which way to go), filled with a colour, and
 * given a colour where the mask's byte is not 0 *)
let row_copy_ dst src n = for i = 0 to n - 1 do pokeb_ (dst + i) (peekb_ (src + i)) done
let row_fill_ dst colour n = Bytes.fill mem dst n (Char.chr (colour land 255))
let row_mask_ dst colour mask n =
  for i = 0 to n - 1 do
    if peekb_ (mask + i) <> 0 then pokeb_ (dst + i) colour
  done

(* a row's n bytes mixed by a mask's levels: where the mask's byte is
 * not 0, the byte of the table's row of its level (its two high bits)
 * that the pixel's colour is *)
let row_mix_ dst table mask n =
  for i = 0 to n - 1 do
    let m = peekb_ (mask + i) in
    if m <> 0 then
      pokeb_ (dst + i) (peekb_ (table + ((m lsr 6) * 256) + peekb_ (dst + i)))
  done

(* a text's n characters from dst, in an image [width] wide, through the
 * font's mask (1024 wide, character c at column 8c), as kdraw.s's: in a
 * colour, or mixed by a table (glyphs_mixed) *)
let each_glyph row dst width font s n =
  for i = 0 to n - 1 do
    let c = Char.code s.[i] in
    let c = if c > 127 then 63 else c in
    for k = 0 to 15 do
      row (dst + (8 * i) + (k * width)) (font + (k * 1024) + (8 * c))
    done
  done
let glyphs_ dst width colour font s n =
  each_glyph (fun d m -> row_mask_ d colour m 8) dst width font s n
let glyphs_mixed_ dst width table font s n =
  each_glyph (fun d m -> row_mix_ d table m 8) dst width font s n

(* A colour's mixes, at at: 4 rows of 256 bytes, row l's byte k the
 * colour nearest to l thirds of the ink and the rest of colour k (row
 * 0 k, row 3 the ink), the palette's red, green and blue (3 bytes a
 * colour) at palette. Nearest by the squares of the differences, among
 * the 16 a colour can be near: for each q = 4 den + v (den the largest
 * of a colour's two-bit red, green and blue, v how bright), the one
 * whose parts are the mix's rounded, its largest 17 q; q below 4, the
 * grey 17 q. The same as a search of the 256 but for ties (the first q
 * of the least kept), in a sixteenth of the time. *)
let mix_table_ at ink palette =
  let c k i = peekb_ (palette + (3 * k) + i) in
  let nearest r g b =
    let best = ref 0 and dist = ref max_int in
    for q = 0 to 15 do
      let den = q lsr 2 and v = q land 3 and top = 17 * q in
      let part x = if den = 0 then 0 else min den (((x * den) + (top / 2)) / top) in
      let pr = part r and pg = part g and pb = part b in
      let i = (pr * 64) + (v * 16) + (((pg * 4) + pb + v - pr) land 15) in
      let d = ((c i 0 - r) * (c i 0 - r)) + ((c i 1 - g) * (c i 1 - g))
              + ((c i 2 - b) * (c i 2 - b)) in
      if d < !dist then (best := i; dist := d)
    done;
    !best
  in
  for l = 0 to 3 do
    for k = 0 to 255 do
      let part i = ((l * c ink i) + ((3 - l) * c k i) + 1) / 3 in
      pokeb_ (at + (l * 256) + k)
        (if l = 0 then k else if l = 3 then ink
         else nearest (part 0) (part 1) (part 2))
    done
  done

(* a string's n bytes from off, to memory at dst; and memory's n bytes
 * at a, as a string *)
let row_bytes_ s off dst n = Bytes.blit_string s off mem dst n
let row_string_ a n = Bytes.sub_string mem a n

(* k_copy and k_zero: n bytes, a multiple of 4 *)
let copy_ dst src n = Bytes.blit mem src mem dst n
let zero_ a n = Bytes.fill mem a n '\000'

(* the areas and the accesses, checked: TinyKernel/machine/KRaw.ml's *)
type 'c area = { name : string; lo : int; hi : int }

let image_area : < Kcap.fs; .. > area =
  { name = "image"; lo = 0; hi = 0xa00000 }
let font_area : < Kcap.screen; .. > area =
  { name = "font"; lo = 0; hi = 0xa00000 }
let fs_area : < Kcap.fs; .. > area =
  { name = "fs"; lo = 0xa00000; hi = 0xb00000 }
let trapframes_area : < Kcap.trapframes; .. > area =
  { name = "trapframes"; lo = 0xb40000; hi = 0xb41000 }
let mailbox_area : < Kcap.switch; .. > area =
  { name = "mailbox"; lo = 0xb41000; hi = 0xb50000 }
let net_area : < Kcap.network; .. > area =
  { name = "net"; lo = 0xb50000; hi = 0xb51000 }
let pages_area : < Kcap.user; .. > area =
  { name = "pages"; lo = 0xb51000; hi = 0xb60000 }
let bounce_area : < Kcap.user; .. > area =
  { name = "bounce"; lo = 0xb60000; hi = 0xc00000 }
let ring_area : < Kcap.sound; .. > area =
  { name = "ring"; lo = 0xc00000; hi = 0xd00000 }
let screen_area : < Kcap.screen; .. > area =
  { name = "screen"; lo = 0xd00000; hi = 0x1000000 }
let user_area : < Kcap.user; .. > area =
  { name = "user"; lo = 0x2000000; hi = 0xfff0000 }
let fs_at = 0xa00000
let trapframes_at = 0xb40000
let mailbox_at = 0xb41000
let net_at = 0xb50000
let pages_at = 0xb51000
let bounce_at = 0xb60000
let ring_at = 0xc00000

(* n bytes at at inside a, or the kernel stops: a bug of the kernel's.
 * hi - at, not at + n, which past 2^30 is negative in the kernel's
 * 31-bit integers (KMemory's inside) *)
let inside (a : 'c area) at n =
  if not (at >= a.lo && n >= 0 && at <= a.hi && n <= a.hi - at) then
    failwith ("KRaw: outside the " ^ a.name ^ " area: "
              ^ string_of_int n ^ " bytes at " ^ string_of_int at)

(* (A text's glyphs reach 16 rows of the image from dst, and of the font,
 * 1024 wide, from font.) *)
let peekb (_ : 'c) (a : 'c area) at = inside a at 1; peekb_ at
(* not checked: for a range checked once by inside (analyze.dl lists
 * where) *)
let unsafe_peekb (_ : 'c) (_ : 'c area) at = peekb_ at
let unsafe_pokeb (_ : 'c) (_ : 'c area) at v = pokeb_ at v
let unsafe_row_copy (_ : 'c) (_ : 'c area) dst (_ : 'c area) src n =
  row_copy_ dst src n
let unsafe_row_fill (_ : 'c) (_ : 'c area) dst colour n =
  row_fill_ dst colour n
let pokeb (_ : 'c) (a : 'c area) at v = inside a at 1; pokeb_ at v
(* a word at a multiple of 4, as tiny-machine's, which reads the word
 * its address is in *)
let aligned at = if at land 3 <> 0 then failwith "KRaw: a word not aligned"
let peek (_ : 'c) (a : 'c area) at = inside a at 4; aligned at; peek_ at
let poke (_ : 'c) (a : 'c area) at v =
  inside a at 4; aligned at; poke_ at v
let copy (_ : 'c) (da : 'c area) dst (sa : 'c area) src n =
  inside da dst n; inside sa src n; copy_ dst src n
let zero (_ : 'c) (a : 'c area) at n = inside a at n; zero_ at n
let row_copy (_ : 'c) (da : 'c area) dst (sa : 'c area) src n =
  inside da dst n; inside sa src n; row_copy_ dst src n
let row_fill (_ : 'c) (a : 'c area) dst colour n =
  inside a dst n; row_fill_ dst colour n
let row_mask (_ : 'c) (a : 'c area) dst colour mask n =
  inside a dst n; inside a mask n; row_mask_ dst colour mask n
let row_mix (_ : 'c) (a : 'c area) dst table mask n =
  inside a dst n; inside a mask n; inside a table 1024;
  row_mix_ dst table mask n
let glyphs_inside (a : 'c area) dst width font n =
  inside a dst ((15 * width) + (8 * n));
  inside a font ((15 * 1024) + (8 * 128))
let glyphs (_ : 'c) (a : 'c area) dst width colour font s n =
  glyphs_inside a dst width font n; glyphs_ dst width colour font s n
let glyphs_mixed (_ : 'c) (a : 'c area) dst width table font s n =
  glyphs_inside a dst width font n; inside a table 1024;
  glyphs_mixed_ dst width table font s n
let mix_table (_ : 'c) (a : 'c area) at ink palette =
  inside a at 1024; inside a palette 768; mix_table_ at ink palette
let row_bytes (_ : 'c) (a : 'c area) s off dst n =
  inside a dst n; row_bytes_ s off dst n
let row_string (_ : 'c) (a : 'c area) at n =
  inside a at n; row_string_ at n

(* the screen, w by h, as a PPM: the bytes tiny-machine -screen writes,
 * a byte's colour the machine's *)
let ppm w h =
  let b = Buffer.create 1000000 in
  Buffer.add_string b (Printf.sprintf "P6\n%d %d\n255\n" w h);
  for i = 0 to (w * h) - 1 do
    Buffer.add_substring b TinyMachineDevices.colours
      (3 * peekb_ (0xf00000 + i)) 3
  done;
  Buffer.contents b
