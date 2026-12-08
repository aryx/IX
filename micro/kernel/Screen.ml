(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Screen.mli
 *)

let width (_ : Cap.screen) : int = io_ 3 0 0 0
let height (_ : Cap.screen) : int = io_ 3 1 0 0

let show (s : Cap.screen) (pixels : bytes) : unit =
  if Bytes.length pixels <> width s * height s then
    invalid_arg "Screen.show: not a screen's pixels";
  ignore (io_ 3 2 (Mem.addr pixels + 4) 0)
