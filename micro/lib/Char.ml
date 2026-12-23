(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Chars: ints from 0 to 255, as words.
 *)

let code (c : char) : int = magic_ c

let chr (n : int) : char =
  if n < 0 || n > 255 then invalid_arg "Char.chr" else magic_ n
