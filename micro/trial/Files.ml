(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Files.mli
 *)

type t = { name : string; contents : string }

let table : (string * string) list ref = ref []

let open_ (_ : Cap.disk) (name : string) : t =
  { name; contents = List.assoc name !table }

let store (_ : Cap.disk) (name : string) (contents : string) : int =
  table := (name, contents) :: List.remove_assoc name !table;
  String.length contents
