(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* What -index must see: a definition of each kind, and its uses here and
 * in Use.ml. Dot in this comment is no definition. *)
type t =
  | Dot
  | Box of box
and box = {
  width : int;
  mutable height : int;
}

exception Flat of string

external add : int -> int -> int = "%addint"

let count : int ref = ref 0
let one = 1

let area (s : t) : int =
  match s with
  | Dot ->
      0
  | Box { width; height = h } ->
      width * h

(* shadowed by the next one, which uses it *)
let grow (b : box) : unit = b.height <- add b.height one

let grow (b : box) : unit =
  incr count;
  if b.width = 0 then raise (Flat "grow");
  grow b

module Sub = struct
  let two = add one one
end

(* a value with the name of a type, whose uses are not the type's *)
let box (side : int) : t = Box { width = side; height = side }

(* two names shadowed, the second one first: each use is of its own *)
let first = 1
let second = 2
let old_second = second
let second = 3
let old_first = first
let first = 4
