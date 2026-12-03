(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Common.mli *)

let ( ||| ) o default = match o with Some x -> x | None -> default

type blob = string

(* similar to Failure (and failwith), but Failure is more for stdlib
 * errors while Error is more for program errors (and might also
 * be more mini-analyzer -exn friendly
 *)
exception Error of string

let error s = raise (Error s)
