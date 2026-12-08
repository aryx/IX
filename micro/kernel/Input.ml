(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Input.mli
 *)

type event = Key of char | Mouse of int * int * int | Timeout | End

let wait (_ : Cap.input) (ms : int) : event =
  match io_ 4 0 ms 0 with
  | 0 -> Timeout
  | 1 -> Key (Char.chr (io_ 4 1 0 0))
  | 2 -> Mouse (io_ 4 2 0 0, io_ 4 3 0 0, io_ 4 4 0 0)
  | _ -> End
