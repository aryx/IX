(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Mem.mli
 *)

external peek : int -> int = "peek"
external poke : int -> int -> unit = "poke"
external peek_byte : int -> int = "peekb"
external poke_byte : int -> int -> unit = "pokeb"
external sp : unit -> int = "sp"
external obj : int -> 'a = "obj"
external addr : 'a -> int = "addr"
external blit : int -> int -> int -> unit = "blit"

let hp () : int = io_ 1 0 0 0
let hl () : int = io_ 1 1 0 0
let limit () : int = io_ 1 2 0 0
let size () : int = io_ 1 3 0 0
let set_hp (a : int) : unit = ignore (io_ 1 4 a 0)
let set_hl (a : int) : unit = ignore (io_ 1 5 a 0)
let entry () : int = io_ 1 6 0 0
let set_entry (a : int) : unit = ignore (io_ 1 7 a 0)
