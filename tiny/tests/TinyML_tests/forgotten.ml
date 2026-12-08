(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* What tiny-ml reads and erases (TinyML_test.sh, its last check): ix's
 * capabilities, an object's type in an annotation or declared under a
 * name, a coercion to one, () given as caps; and a type's second name.
 * The functions' code is that of plain.ml, its twin without them, to
 * the byte, for both machines: the parameters are erased, and so are
 * the arguments (plan_tiny_ml_erasure.md). Not OCaml's to build: its
 * Cap is not here. *)
type caps = < Cap.fork; Cap.exec; Cap.stdout; .. >
type shape = Dot | Line of points
and points = (int * int) list
let rec count (ps : points) = match ps with [] -> 0 | _ :: l -> 1 + count l
let size (s : shape) = match s with Dot -> 1 | Line ps -> count ps
let twice (caps : caps) (n : int) = n + n
let run (caps : < Cap.stdout; .. >) n = print_int (twice (caps :> caps) n)
let () = run () (size (Line [ 1, 2; 3, 4 ]) + size Dot)
