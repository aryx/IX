(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Command.mli
 *)

let toplevel () : (string -> string) * (string -> string -> 'a) =
  let a = Mem.entry () in
  if a = 0 then failwith "Command: no toplevel";
  Mem.obj (Mem.peek a)

let run (phrase : string) : string = fst (toplevel ()) phrase
let value (phrase : string) (ty : string) : 'a = snd (toplevel ()) phrase ty
