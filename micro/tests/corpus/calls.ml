(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Calls: functions known where they are called or not, given all their
 * arguments, fewer or more, in tail position or not.
 *)

let say (s : string) (n : int) : unit =
  print_endline (s ^ " " ^ string_of_int n)

let three (a : int) (b : int) (c : int) : int = (100 * a) + (10 * b) + c

(* more arguments than the function has: it returns one *)
let pick (a : int) (b : int) : int -> int -> int =
  if a < b then fun c d -> three a c d else fun c d -> three b d c

(* Tail calls between functions of one, two, three and five arguments,
 * a million of them: the stack must not grow. *)
let rec one (n : int) : int = if n = 0 then 1 else five (n - 1) 2 3 4 5

and two (n : int) (x : int) : int = if n = 0 then x else one (n - 1)

and tri (n : int) (x : int) (y : int) : int =
  if n = 0 then x - y else two (n - 1) (x + y)

and five (n : int) (a : int) (b : int) (c : int) (d : int) : int =
  if n = 0 then three a b (c + d)
  else begin
    let x = a + b in
    let y = c - d in
    tri (n - 1) x y
  end

(* a tail call of a function that is not known *)
let twice (f : int -> int -> int) (x : int) : int = f (f x 1) 2

let apply (f : int -> int -> int) (x : int) (y : int) : int = f x y

(* Local functions, with variables of the functions around them: sum and
 * add are known in next, which captures them. *)
let local (k : int) (l : int list) : int =
  let add (a : int) (b : int) : int = (a * k) + b in
  let rec sum (acc : int) (l : int list) : int =
    match l with
    | [] -> acc
    | x :: rest ->
        let next (y : int) (l : int list) : int = sum (add acc y) l in
        next x rest
  in
  sum 0 l

(* A name that was a function's, and no longer is. *)
let shadowed (f : int) : int =
  let g (a : int) (b : int) : int = a + (b * f) in
  let h = g 1 in
  let g (a : int) : int = a * 10 in
  let three = fun (x : int) -> g x + h x in
  match h 2 with g -> three g

(* A tail call is not one under a handler. *)
let rec guarded (n : int) (a : int) (b : int) : int =
  if n = 0 then raise (Failure (string_of_int (a - b)))
  else
    try if n land 1 = 0 then guarded (n - 1) b a else three n a b / (n - 1)
    with Division_by_zero -> guarded 0 a b

(* with locals above the frame, and more arguments than the caller *)
let deep (n : int) : int =
  let a = n + 1 in
  let b = a * 2 in
  match (a, b) with
  | c, d when c > d -> five 0 a b c d
  | c, d ->
      let e = c + d in
      five e a b c d

let order (a : int) (b : int) (c : int) (d : int) (e : int) (f : int) : unit =
  List.iter (say "order") [ a; b; c; d; e; f ]

let start (n : int) : unit = order n (n + 1) (n + 2) (n + 3) (n + 4) (n + 5)

let () =
  say "three" (three 1 2 3);
  say "pick" (pick 1 2 3 4);
  say "pick" (pick 2 1 3 4);
  let p = pick 5 6 in
  say "pick" (p 7 8);
  let t = three 4 in
  say "partial" (t 5 6);
  let t = t 7 in
  say "partial" (t 8 + t 9);
  say "tail" (one 1000000);
  say "tail" (one 1000001);
  say "tail" (one 1000002);
  say "twice" (twice (three 1) 2);
  say "apply" (apply (fun a b -> a - b) 10 3);
  say "apply" (apply ( + ) 10 3);
  say "apply" (apply (three 3) 1 2);
  say "local" (local 10 [ 1; 2; 3; 4 ]);
  say "shadowed" (shadowed 3);
  (try say "guarded" (guarded 4 5 6) with Failure s -> print_endline s);
  (try say "guarded" (guarded 1 9 6) with Failure s -> print_endline s);
  say "deep" (deep 3);
  start 1;
  say "fold" (List.fold_left (fun a b -> (a * 2) + b) 1 [ 1; 2; 3 ]);
  say "fold" (List.fold_left max 1 [ 1; 7; 3 ])
