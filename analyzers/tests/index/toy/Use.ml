(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* Shape's names, from another unit: by its name, by an alias, by an
 * open, and a local that hides one *)
module S = Shape
open Shape

let low, high = S.add one 1, Shape.Sub.two

let rec draw (l : t list) : int =
  match l with
  | [] -> 0
  | S.Dot :: rest -> draw rest
  | s :: rest -> S.area s + draw rest

let () =
  let one = { width = low; height = high } in
  try grow one; ignore (draw [ Box one; Dot ])
  with Flat _ -> count := !count + 1

let big = box 100

(* the printers derived here have no text: nothing is said of them, and
 * what follows is still at its line *)
type shown = Yes | No of int [@@deriving show]

let after : shown = No Shape.one
