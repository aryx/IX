(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Texts.mli
 *)

type look = Plain | Heading | Strong | Emphasis | Code

(* The characters in one string, made anew at each edit: a text of u-IX
 * is a page or two, and a string is the simplest model. The looks are
 * a second string, a byte a character. *)
type t = { mutable s : string; mutable looks : string }

let code (l : look) : char =
  match l with
  | Plain -> 'p'
  | Heading -> 'h'
  | Strong -> 's'
  | Emphasis -> 'e'
  | Code -> 'c'

let create (s : string) : t = { s; looks = String.make (String.length s) 'p' }
let contents (t : t) : string = t.s
let length (t : t) : int = String.length t.s
let get (t : t) (i : int) : char = t.s.[i]
let sub (t : t) (a : int) (b : int) : string = String.sub t.s a (b - a)

let look (t : t) (i : int) : look =
  match t.looks.[i] with
  | 'h' -> Heading
  | 's' -> Strong
  | 'e' -> Emphasis
  | 'c' -> Code
  | _ -> Plain

let cut (s : string) (a : int) (b : int) : string * string =
  (String.sub s 0 a, String.sub s b (String.length s - b))

let set_look (t : t) (a : int) (b : int) (l : look) : unit =
  let before, after = cut t.looks a b in
  t.looks <- before ^ String.make (b - a) (code l) ^ after

let insert (t : t) (at : int) (s : string) : unit =
  let l = if at > 0 then t.looks.[at - 1] else 'p' in
  let before, after = cut t.s at at in
  t.s <- before ^ s ^ after;
  let before, after = cut t.looks at at in
  t.looks <- before ^ String.make (String.length s) l ^ after

let delete (t : t) (a : int) (b : int) : unit =
  let before, after = cut t.s a b in
  t.s <- before ^ after;
  let before, after = cut t.looks a b in
  t.looks <- before ^ after

let line (t : t) (at : int) : int * int =
  let rec back (i : int) : int =
    if i > 0 && t.s.[i - 1] <> '\n' then back (i - 1) else i
  in
  let rec forth (i : int) : int =
    if i < length t && t.s.[i] <> '\n' then forth (i + 1) else i
  in
  (back at, forth at)
