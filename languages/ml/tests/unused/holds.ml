(* Variables all read, or named _ to say they are not: mini-ml compiles
 * it, and OCaml with warnings 26 and 27 as errors. *)

type r = { a : int; b : string }

let first (x, _) = x
let second (_x, y) = y
let get { a; _ } = a
let rec len = function [] -> 0 | _ :: l -> 1 + len l
let sum l = List.fold_left (fun acc x -> acc + x) 0 l
let shown o = match o with Some (n as m) -> n + m | None -> 0
let ignored () = let _unused = 3 in 4
let guarded x = match x with Some n when n > 0 -> "plus" | Some _ | None -> "other"

(* a binding that keeps a variable unused, said as OCaml says it *)
let kept x = let y = x + 1 in x
[@@warning "-26"]

let () =
  print_int (first (1, "a") + String.length (second (2, "bc")) + get { a = 3; b = "" });
  print_int (len [ 1; 2 ] + sum [ 1; 2; 3 ] + shown (Some 2) + ignored () + kept 5);
  print_endline (" " ^ guarded (Some 1))
