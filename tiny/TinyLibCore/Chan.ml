(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Chan.mli: lib_core/commons/Chan.ml's code *)

type origin = [%mli]

type destination = [%mli]

type i = [%mli]

type o = [%mli]

let origin (chani : i) =
  match chani.origin with
  | File f -> Fpath.to_string f
  | Stdin -> "<stdin>"
  | String -> "<string>"
  | Channel -> "<channel>"
  | Network -> "<network>"

let destination (chano : o) =
  match chano.dest with
  | OutFile f -> Fpath.to_string f
  | Stdout -> "<stdout>"
