(* Matches that miss no case and have no case never used, of each kind
 * Exhaustive checks: mini-ml compiles them, and OCaml with warnings 8
 * and 11 as errors. *)

type shape = Dot | Line of int | Box of int * int
type r = { a : int; b : bool }

(* two types with constructors of the same names *)
module Req = struct type t = Version | Read of int | Clunk end
module Resp = struct type t = Version | Read of string | Error of string | Clunk end
type msg = T of Req.t | R of Resp.t

let area s = match s with Dot -> 0 | Line n -> n | Box (w, h) -> w * h

let name m =
  match m with
  | T Req.Version | R Resp.Version -> "version"
  | T (Req.Read n) -> "read " ^ string_of_int n
  | R (Resp.Read s) -> "data " ^ s
  | R (Resp.Error e) -> "error " ^ e
  | T Req.Clunk | R Resp.Clunk -> "clunk"

let both x y = match x, y with true, true -> 1 | false, _ -> 2 | _, false -> 3
let rec len = function [] -> 0 | _ :: l -> 1 + len l
let first = function
  | { a = 0; _ } -> "zero" | { b = true; _ } -> "yes" | { b = false; _ } -> "no"
let kind c =
  match c with 'a' .. 'z' -> "lower" | 'A' .. 'Z' -> "upper" | _ -> "other"
let sign n = match n with 0 -> "zero" | n when n > 0 -> "plus" | _ -> "minus"
let opt o = match o with Some (Some x) -> x | Some None -> 1 | None -> 0
let (x, y) = (1, 2)

let () =
  print_int (area (Box (2, 3)) + area Dot + area (Line 4)); print_newline ();
  List.iter (fun m -> print_endline (name m))
    [ T Req.Version; R (Resp.Read "hi"); T Req.Clunk ];
  print_int (both true false + len [ 1; 2 ] + opt (Some None) + x + y);
  print_newline ();
  print_endline (first { a = 1; b = true } ^ " " ^ kind 'Q' ^ " " ^ sign (-3))

(* ranges that cover every character: complete *)
let half c = match c with '\000' .. '\127' -> 0 | '\128' .. '\255' -> 1
let () = print_int (half 'a' + half '\200'); print_newline ()

(* a match that misses a case on purpose, said as OCaml says it *)
let only_dot s = match s with Dot -> 0
[@@warning "-8"]
let () = print_int (try only_dot (Line 1) with Match_failure _ -> -1); print_newline ()
