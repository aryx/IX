(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Index_report.mli *)

module D = Datalog

let index_report (caps : < Cap.stdout; .. >) (p : D.t) : unit =
  let lines =
    D.tuples (D.relation p "index" 5)
    |> List.map (fun (t : int array) ->
           let s (i : int) : string = C_report.name p t.(i) in
           (s 0, int_of_string (s 1), s 2, s 3, s 4))
    |> List.sort_uniq compare in
  let values : (string, unit) Hashtbl.t = Hashtbl.create 1024 in
  lines |> List.iter (fun (_, _, what, kind, name) ->
    if what = "DEF" && kind <> "Type" then Hashtbl.replace values name ());
  lines
  |> List.map (fun (file, line, what, kind, name) ->
         let shared = kind = "Type" && Hashtbl.mem values name in
         (file, line, what, kind, if shared then "T__" ^ name else name))
  |> List.iter (fun (file, line, what, kind, name) ->
         Console.print caps
           (Printf.sprintf "%s:%s:%s:%d:%s\n" what kind file line name))
