(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Texts.mli
 *)

(* The characters in one string, made anew at each edit: a text of u-IX
 * is a page or two, and a string is the simplest model. *)
type t = { mutable s : string }

let create (s : string) : t = { s }
let contents (t : t) : string = t.s
let length (t : t) : int = String.length t.s
let get (t : t) (i : int) : char = t.s.[i]
let sub (t : t) (a : int) (b : int) : string = String.sub t.s a (b - a)

let insert (t : t) (at : int) (s : string) : unit =
  t.s <- sub t 0 at ^ s ^ sub t at (length t)

let delete (t : t) (a : int) (b : int) : unit =
  t.s <- sub t 0 a ^ sub t b (length t)

let line (t : t) (at : int) : int * int =
  let rec back (i : int) : int =
    if i > 0 && t.s.[i - 1] <> '\n' then back (i - 1) else i
  in
  let rec forth (i : int) : int =
    if i < length t && t.s.[i] <> '\n' then forth (i + 1) else i
  in
  (back at, forth at)
