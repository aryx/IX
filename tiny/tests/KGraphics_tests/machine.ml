(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* Picture.ml on tiny-machine, by tiny-ml (after it, as one
 * program): the picture drawn with the font start.s has, then the
 * machine halted (exit: kruntime.c's, after the lines are written),
 * whose screen tiny-machine -screen writes. *)
open Picture

external font_bits : unit -> int = "font_bits"
external font_size : unit -> int = "font_size"
let () =
  Kcap.main (fun caps -> picture caps (font_bits ()) (font_size ())); exit 0
