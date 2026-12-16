(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Small functions made where they are called (Compile's inline): the
 * same results as calls, whatever the caller's names and the names
 * defined again later.
 *)

let say (s : string) (n : int) : unit =
  print_endline (s ^ " " ^ string_of_int n)

let base : int = 1000
let minus (x : int) (y : int) : int = x - y
let add_base (x : int) : int = x + base

(* the arguments named as the parameters, swapped *)
let swapped (y : int) (x : int) : int = minus x y

(* the arguments evaluated the last first, as a call's *)
let trace : int list ref = ref []
let note (n : int) : int = trace := n :: !trace; n

(* g defined again: f still calls the first g, and so does f's copy *)
let g (x : int) : int = x + 1
let f (x : int) : int = g x
let g (x : int) : int = x * 100

(* h defined from the h before it *)
let h (x : int) : int = x + 1
let h (x : int) : int = h x * 2

(* in a tail position, a million times: the stack must not grow *)
let step (n : int) : int = n - 1
let rec down (n : int) : int = if n = 0 then 0 else down (step n)

let () =
  say "minus" (minus 10 3);
  say "add_base" (add_base 5);
  say "swapped" (swapped 3 10);
  let x = 2 and y = 30 in
  say "caller's x y" (minus y x);
  say "caller's y x" (minus x y);
  ignore (minus (note 1) (note 2));
  say "order" (List.hd !trace);
  say "f" (f 5);
  say "g" (g 5);
  say "h" (h 5);
  say "down" (down 1000000)
