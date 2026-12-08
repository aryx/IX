(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

let code (c : char) : int = magic_ c

let chr (n : int) : char =
  if lt_ n 0 || lt_ 255 n then invalid_arg "Char.chr" else magic_ n
