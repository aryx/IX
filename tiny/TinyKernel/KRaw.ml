(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* KRaw's names on tiny-machine: kruntime.c's bytes and words, kcopy.s's
 * copies, kdraw.s's rows. Given to tiny-ml before the kernel's other
 * units (host/KRaw.ml is the host's, an array; host/KRaw.mli says
 * both). *)

(* An area is a region of the memory map (TinyKernel.mli's), its type
 * the cap it needs, its value its bounds: every access checks its
 * addresses are inside, then calls the machine's external. A cap is
 * erased by tiny-ml (plan_tiny_ml_erasure.md), an area is not. *)
type 'c area = { lo : int; hi : int; name : string }

let image_area : < Kcap.fs; .. > area =
  { lo = 0; hi = 0xa00000; name = "image" }
let font_area : < Kcap.screen; .. > area =
  { lo = 0; hi = 0xa00000; name = "font" }
let fs_area : < Kcap.fs; .. > area =
  { lo = 0xa00000; hi = 0xb00000; name = "fs" }
let trapframes_area : < Kcap.trapframes; .. > area =
  { lo = 0xb40000; hi = 0xb41000; name = "trapframes" }
let mailbox_area : < Kcap.switch; .. > area =
  { lo = 0xb41000; hi = 0xb50000; name = "mailbox" }
let net_area : < Kcap.network; .. > area =
  { lo = 0xb50000; hi = 0xb51000; name = "net" }
let pages_area : < Kcap.user; .. > area =
  { lo = 0xb51000; hi = 0xb60000; name = "pages" }
let bounce_area : < Kcap.user; .. > area =
  { lo = 0xb60000; hi = 0xc00000; name = "bounce" }
let ring_area : < Kcap.sound; .. > area =
  { lo = 0xc00000; hi = 0xd00000; name = "ring" }
let screen_area : < Kcap.screen; .. > area =
  { lo = 0xd00000; hi = 0x1000000; name = "screen" }
let user_area : < Kcap.user; .. > area =
  { lo = 0x2000000; hi = 0xfff0000; name = "user" }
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

(* The machine's externals themselves, KRaw's alone (and KMachine's
 * devices', analyze.dl's rule). Their caps, first, are erased: tiny-ml
 * calls row_copy_ caps dst src n as kdraw.s's row_copy dst src n. *)
(* A byte's and a word's check their area themselves, in C, with no
 * call of inside: KFS reads its blocks a byte at a time. *)
external peekb : < .. > -> 'c area -> int -> int = "area_peekb"
external pokeb : < .. > -> 'c area -> int -> int -> unit = "area_pokeb"
external peek : < .. > -> 'c area -> int -> int = "area_peek"
external poke : < .. > -> 'c area -> int -> int -> unit = "area_poke"
(* The same bytes, not checked: for a loop over a range checked once by
 * inside, in the functions analyze.dl lists, each with why. A cap and
 * an area still, but the address can be anywhere. *)
external unsafe_peekb : < .. > -> 'c area -> int -> int = "unsafe_peekb"
external unsafe_pokeb : < .. > -> 'c area -> int -> int -> unit =
  "unsafe_pokeb"
external unsafe_row_copy :
  < .. > -> 'c area -> int -> 'c area -> int -> int -> unit = "unsafe_row_copy"
external unsafe_row_fill : < .. > -> 'c area -> int -> int -> int -> unit =
  "unsafe_row_fill"
external copy_ : < .. > -> int -> int -> int -> unit = "k_copy"
external zero_ : < .. > -> int -> int -> unit = "k_zero"
external row_copy_ : < .. > -> int -> int -> int -> unit = "row_copy"
external row_fill_ : < .. > -> int -> int -> int -> unit = "row_fill"
external row_mask_ : < .. > -> int -> int -> int -> int -> unit = "row_mask"
external row_mix_ : < .. > -> int -> int -> int -> int -> unit = "row_mix"
external glyphs_ : < .. > -> int -> int -> int -> int -> string -> int -> unit
  = "glyphs"
external glyphs_mixed_ :
  < .. > -> int -> int -> int -> int -> string -> int -> unit = "glyphs_mixed"
external mix_table_ : < .. > -> int -> int -> int -> unit = "mix_table"
external row_bytes_ : < .. > -> string -> int -> int -> int -> unit = "k_blit"
external row_string_ : < .. > -> int -> int -> string = "k_string"

(* The accesses, checked. A text's glyphs reach 16 rows of the image
 * from dst, and of the font (1024 wide) from font. *)
let copy caps (da : 'c area) dst (sa : 'c area) src n =
  inside da dst n; inside sa src n; copy_ caps dst src n
let zero caps (a : 'c area) at n = inside a at n; zero_ caps at n
let row_copy caps (da : 'c area) dst (sa : 'c area) src n =
  inside da dst n; inside sa src n; row_copy_ caps dst src n
let row_fill caps (a : 'c area) dst colour n =
  inside a dst n; row_fill_ caps dst colour n
let row_mask caps (a : 'c area) dst colour mask n =
  inside a dst n; inside a mask n; row_mask_ caps dst colour mask n
let row_mix caps (a : 'c area) dst table mask n =
  inside a dst n; inside a mask n; inside a table 1024;
  row_mix_ caps dst table mask n
let glyphs_inside (a : 'c area) dst width font n =
  inside a dst ((15 * width) + (8 * n));
  inside a font ((15 * 1024) + (8 * 128))
let glyphs caps (a : 'c area) dst width colour font s n =
  glyphs_inside a dst width font n; glyphs_ caps dst width colour font s n
let glyphs_mixed caps (a : 'c area) dst width table font s n =
  glyphs_inside a dst width font n; inside a table 1024;
  glyphs_mixed_ caps dst width table font s n
let mix_table caps (a : 'c area) at ink palette =
  inside a at 1024; inside a palette 768; mix_table_ caps at ink palette
let row_bytes caps (a : 'c area) s off dst n =
  inside a dst n; row_bytes_ caps s off dst n
let row_string caps (a : 'c area) at n = inside a at n; row_string_ caps at n
