(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Comments_report.mli *)

module D = Datalog

let comments_report (caps : < Cap.stdout; .. >) (p : D.t) : string list =
  let tuples (r : string) (n : int) : string array list =
    List.map (fun (t : int array) -> Array.map (C_report.name p) t)
      (D.tuples (D.relation p r n)) in
  (* (a symbol as written: M.f() a function's, M.t# a type's, M.t#x a
   * field's) *)
  let written (r : string) : string =
    if String.contains r '#' then r else r ^ "()" in
  let unit_of (r : string) : string = String.sub r 0 (String.index r '.') in
  (* (a relation's tuples, file and line first, each a line) *)
  let say (r : string) (n : int) (msg : string array -> string) :
      string list =
    List.map
      (fun (t : string array) ->
        Printf.sprintf "%s:%s: comment: %s" t.(0) t.(1) (msg t))
      (tuples r n) in
  let lines =
    say "wrong_ref" 4 (fun t -> written t.(2) ^ " is not in " ^ t.(3))
    @ say "no_unit" 3 (fun t ->
          written t.(2) ^ ": no unit " ^ unit_of t.(2) ^ " found")
    @ say "not_function" 4 (fun t ->
          t.(2) ^ "(), not a function in " ^ t.(3))
    @ say "no_interface" 3 (fun t -> "See " ^ t.(2) ^ ".mli, there is none")
    @ say "header_name" 3 (fun t ->
          Printf.sprintf "[%s ...], no val %s under it" t.(2) t.(2))
    @ say "header_args" 5 (fun t ->
          Printf.sprintf "[%s ...] gives %s arguments, %s takes %s" t.(2)
            t.(3) t.(2) t.(4)) in
  let lines = List.sort_uniq compare lines in
  List.iter (fun (l : string) -> Console.print caps (l ^ "\n")) lines;
  lines
