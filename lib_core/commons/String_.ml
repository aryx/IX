(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See String_.mli *)

let drop_prefix s n =
  if n >= String.length s then "" else String.sub s n (String.length s - n)
