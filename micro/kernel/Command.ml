(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Command.mli
 *)

let run (phrase : string) : string =
  let a = Mem.entry () in
  if a = 0 then failwith "Command.run: no toplevel";
  let eval : string -> string = Mem.obj (Mem.peek a) in
  eval phrase
