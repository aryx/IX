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

(* the header's words (Compile.hp_word, hl_word, collector_word) *)
let hp () : int = peek 28
let hl () : int = peek 32
let set_hp (a : int) : unit = poke 28 a
let set_hl (a : int) : unit = poke 32 a
let set_collector (f : int -> unit) : unit = poke 8 (addr f)
let limit () : int = io_ 1 2 0 0
let size () : int = io_ 1 3 0 0
let entry () : int = io_ 1 6 0 0
let set_entry (a : int) : unit = ignore (io_ 1 7 a 0)
