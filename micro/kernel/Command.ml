(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Command.mli
 *)

let toplevel ()
    : (string -> string) * (string -> string -> 'a) * (string -> string)
      * (string -> (string * string) list) =
  let a = Mem.entry () in
  if a = 0 then failwith "Command: no toplevel";
  Mem.obj (Mem.peek a)

let run (phrase : string) : string =
  let f, _, _, _ = toplevel () in
  f phrase

let value (phrase : string) (ty : string) : 'a =
  let _, f, _, _ = toplevel () in
  f phrase ty

let answer (phrase : string) : string =
  let _, _, f, _ = toplevel () in
  f phrase

let names (prefix : string) : (string * string) list =
  let _, _, _, f = toplevel () in
  f prefix
