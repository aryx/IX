(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* KRaw's names on tiny-machine: kruntime.c's bytes and words, kcopy.s's
 * copies, kdraw.s's rows. Given to tiny-ml before the kernel's other
 * units (host/KRaw.ml is the host's, an array; host/KRaw.mli says
 * both). *)

(* An area is a type alone: an object's, which tiny-ml erases, as the
 * caps (plan_tiny_ml_erasure.md). Its value is (), its address one of
 * the numbers below. *)
type 'c area = < >
external area_ : unit -> 'c area = "%identity"

(* the kernel's memory map (TinyKernel.mli's) *)
let image_area : < Kcap.fs; .. > area = area_ ()
let font_area : < Kcap.screen; .. > area = area_ ()
let fs_area : < Kcap.fs; .. > area = area_ ()
let trapframes_area : < Kcap.trapframes; .. > area = area_ ()
let mailbox_area : < Kcap.switch; .. > area = area_ ()
let net_area : < Kcap.network; .. > area = area_ ()
let pages_area : < Kcap.user; .. > area = area_ ()
let bounce_area : < Kcap.user; .. > area = area_ ()
let ring_area : < Kcap.sound; .. > area = area_ ()
let screen_area : < Kcap.screen; .. > area = area_ ()
let user_area : < Kcap.user; .. > area = area_ ()
let fs_at = 0xa00000
let trapframes_at = 0xb40000
let mailbox_at = 0xb41000
let net_at = 0xb50000
let pages_at = 0xb51000
let bounce_at = 0xb60000
let ring_at = 0xc00000

(* The accesses: the machine's externals themselves, KRaw's alone (and
 * KMachine's devices', analyze.dl's rule). Their caps and areas, first,
 * are erased: tiny-ml calls row_copy caps a dst a' src n as kdraw.s's
 * row_copy dst src n. *)
external peekb : < .. > -> 'c area -> int -> int = "peekb"
external pokeb : < .. > -> 'c area -> int -> int -> unit = "pokeb"
external peek : < .. > -> 'c area -> int -> int = "peek"
external poke : < .. > -> 'c area -> int -> int -> unit = "poke"
external copy : < .. > -> 'c area -> int -> 'c area -> int -> int -> unit
  = "k_copy"
external zero : < .. > -> 'c area -> int -> int -> unit = "k_zero"
external row_copy : < .. > -> 'c area -> int -> 'c area -> int -> int -> unit
  = "row_copy"
external row_fill : < .. > -> 'c area -> int -> int -> int -> unit
  = "row_fill"
external row_mask : < .. > -> 'c area -> int -> int -> int -> int -> unit
  = "row_mask"
external row_mix : < .. > -> 'c area -> int -> int -> int -> int -> unit
  = "row_mix"
external glyphs :
  < .. > -> 'c area -> int -> int -> int -> int -> string -> int -> unit
  = "glyphs"
external glyphs_mixed :
  < .. > -> 'c area -> int -> int -> int -> int -> string -> int -> unit
  = "glyphs_mixed"
external mix_table : < .. > -> 'c area -> int -> int -> int -> unit
  = "mix_table"
external row_bytes : < .. > -> 'c area -> string -> int -> int -> int -> unit
  = "k_blit"
external row_string : < .. > -> 'c area -> int -> int -> string = "k_string"
