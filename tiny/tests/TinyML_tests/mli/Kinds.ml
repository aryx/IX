(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* type t = [%mli] (TinyML's Pp): a variant, a record with a parameter,
 * a second name, each the .mli's declaration *)

type kind = [%mli]
type 'a entry = [%mli]
type 'a pair = [%mli]

let size e = match e.kind with File -> 1 | Dir n -> n
let both ((a, b) : int pair) = a + b

let () =
  print_int (size { name = "d"; kind = Dir 3; extra = () });
  print_int (both (4, 5));
  print_newline ()
