(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* types whose text is in the interface: they are defined there *)
type color = [%mli]
type point = [%mli]
type own = Own

let origin : point = { x = 0; y = 0; color = Red }
let mine = Own
