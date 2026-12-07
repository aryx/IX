(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Dead_report.mli *)

module D = Datalog

type kept = Every_program | One_program

let exports : bool ref = ref false

let name = C_report.name
let prefix = C_report.prefix
let where = C_report.where
let ml_function = Ml_report.ml_function

(* -dead: what dead.dl finds, each with where it is written *)
let dead_report (caps : < Cap.stdout; .. >) (p : D.t) (ml : bool) : (string * int * string * string * kept) list =
  let tuples r n = List.map (fun (t : int array) -> Array.map (name p) t) (D.tuples (D.relation p r n)) in
  let unit_of (f : string) : string =
    let stop c = match String.index_opt f c with Some i -> i | None -> String.length f in
    String.sub f 0 (min (stop ':') (stop '.')) in
  let is_own (f : string) : bool =
    (not ml)
    || Hashtbl.mem Ml_front.own (unit_of f)
       && (Hashtbl.length Ml_front.components = 0
           || Hashtbl.mem Ml_front.components (unit_of f)) in
  let file_of u = match Hashtbl.find_opt Ml_front.files u with Some f -> f | None -> u in
  let shown (f : string) : string = if ml then ml_function f else f in
  let lines = Hashtbl.create 101 in
  List.iter (fun t -> Hashtbl.replace lines t.(0) (file_of t.(1), int_of_string t.(2))) (tuples "closure" 3);
  List.iter
    (fun t ->
      let f = t.(0) in
      Hashtbl.replace lines f (match where f (int_of_string t.(1)) with (file, _) when t.(1) = "0" -> (file, 0) | w -> w))
    (tuples "defined" 2);
  let at (f : string) : string * int =
    match Hashtbl.find_opt lines f with
    | Some w -> w
    | None -> ((if ml then file_of (unit_of f) else match Hashtbl.find_opt C_front.owner f with Some x -> x | None -> "?"), 0) in
  let one (f, l, _, msg) =
    if f = "?" then msg else if l > 0 then Printf.sprintf "%s:%d: %s" f l msg else Printf.sprintf "%s: %s" f msg in
  let names r n f = List.sort_uniq compare (List.filter_map (fun t -> if t.(0) = f then Some (shown t.(1)) else None) (tuples r n)) in
  let unnamed = List.map (fun t -> t.(0)) (tuples "never_named" 1) in
  (* (a printer [@@deriving show] made, or a binding it shadows, the one a
   * file writes before its types for a compiler without deriving: the
   * deriver's, not the author's to remove) *)
  let derived (f : string) : bool =
    ml && (let s = shown f in
           Hashtbl.mem Ml_front.derived (match String.index_opt s '/' with Some i -> String.sub s 0 i | None -> s)) in
  let dead = List.filter (fun f -> is_own f && not (derived f)) (List.map (fun t -> t.(0)) (tuples "dead" 1)) in
  let functions =
    List.map
      (fun f ->
        let file, l = at f in
        let why =
          if List.mem f unnamed then "nothing names it"
          else match names "named_in_live" 2 f with
            | [] -> "named only by dead code: " ^ String.concat ", " (names "named_in_dead" 2 f)
            | g -> "in " ^ String.concat ", " g ^ " but no call goes through the pointer" in
        (file, l, "dead " ^ shown f, Printf.sprintf "dead: %s, %s" (shown f) why))
      dead in
  let globals =
    List.filter_map
      (fun t ->
        let g = t.(0) in
        if not (is_own g) then None else
        let file, l = at g in
        Some (file, l, "dead global " ^ shown g, Printf.sprintf "dead global: %s, nothing live names it" (shown g)))
      (tuples "dead_global" 1) in
  let stmts =
    List.map
      (fun t ->
        let file, l = where t.(0) (int_of_string t.(1)) in
        (file, l, Printf.sprintf "dead code %s:%d" file l, Printf.sprintf "dead code: in %s, after a jump" t.(0)))
      (tuples "dead_stmt" 2) in
  let field (f : string) : string option =
    match prefix "_fld__" f, prefix "fld:" f with Some x, _ | _, Some x -> Some x | None, None -> None in
  (* a field or a constructor once, at its first place *)
  let by_function (r : string) (what : string -> string) (msg : string -> string -> string) keep =
    let seen = Hashtbl.create 17 in
    List.filter_map
      (fun t ->
        if is_own t.(1) && keep t.(0) && not (Hashtbl.mem seen t.(0)) then begin
          Hashtbl.add seen t.(0) ();
          let file, l = at t.(1) in
          Some (file, l, what t.(0), msg t.(0) (shown t.(1)))
        end
        else None)
      (List.sort compare (tuples r 2)) in
  let fields =
    by_function "dead_field"
      (fun f -> "dead field " ^ Option.get (field f))
      (fun f g -> Printf.sprintf "dead field: %s stored in %s, nothing live reads it" (Option.get (field f)) g)
      (fun f -> field f <> None) in
  let mutables =
    by_function "never_set"
      (fun f -> "never set " ^ Option.get (field f))
      (fun f g ->
        Printf.sprintf "never set: %s, mutable, built in %s, nothing live sets it"
          (Option.get (field f)) g)
      (fun f -> field f <> None) in
  let constructor (c : string) : string = match prefix "con:" c with Some x -> x | None -> c in
  let constructors =
    by_function "never_built"
      (fun c -> "never built " ^ constructor c)
      (fun c g -> Printf.sprintf "never built: %s, matched in %s" (constructor c) g)
      (fun c -> prefix "con:" c <> None) in
  (* (a type of the program's own: a library's constructor may be built
   * for a C function, or matched by another program) *)
  let unmatched =
    by_function "never_matched"
      (fun c -> "never matched " ^ c)
      (fun c g ->
        Printf.sprintf
          "never matched: %s, built in %s, no pattern tells it apart" c g)
      is_own in
  let const_unbuilt =
    by_function "const_never_built"
      (fun c -> "never built " ^ c)
      (fun c g -> Printf.sprintf "never built: %s, matched in %s" c g)
      is_own in
  (* (an exception by its global, Main.Error, caml_exn_Not_found; those
   * the runtime raises unseen by the facts not said: a division's, an
   * index's, the stack's) *)
  let exn_name (e : string) : string =
    match prefix "caml_exn_" e with Some x -> x | None -> e in
  let runtime (e : string) : bool =
    List.mem (exn_name e)
      [ "Division_by_zero"; "Invalid_argument"; "Stack_overflow"; "Out_of_memory";
        "Match_failure"; "Assert_failure"; "Sys_blocked_io" ] in
  let unraised =
    by_function "never_raised"
      (fun e -> "never raised " ^ exn_name e)
      (fun e g ->
        Printf.sprintf "never raised: %s, caught in %s, nothing live raises it"
          (exn_name e) g)
      (fun e -> not (runtime e)) in
  let unused_exns =
    List.filter_map
      (fun t ->
        let e = t.(0) in
        if not (is_own e) then None
        else
          Some (file_of (unit_of e), 0, "never raised " ^ e,
                Printf.sprintf "never raised: %s, nothing live raises or catches it" e))
      (tuples "exn_unused" 1) in
  (* (an .mli's name only its unit reads, live: its readers' units, M of
   * M.f, M:init, M:fun at line 3, M.f's inner M.f') *)
  let readers = Hashtbl.create 101 in
  List.iter (fun t -> Hashtbl.add readers t.(0) (unit_of t.(1)))
    (tuples "read_live" 2);
  let only_inside =
    List.filter_map
      (fun t ->
        let g = t.(0) in
        let us = Hashtbl.find_all readers g in
        if not (is_own g) || us = [] || List.exists (fun u -> u <> unit_of g) us
        then None
        else
          let file, l = at g in
          Some (file, l, "exported only for itself " ^ shown g,
                Printf.sprintf "exported, used only in its unit: %s" (shown g)))
      (if !exports then List.sort_uniq compare (tuples "exported" 1) else []) in
  (* (where the program calls it) *)
  let for_testing =
    List.filter_map
      (fun t ->
        let f = t.(0) and g = t.(1) in
        if not (is_own g) then None else
        let file, l = at g in
        Some (file, l, Printf.sprintf "used for testing %s in %s" (shown f) (shown g),
              Printf.sprintf "used for testing: %s, [@@for_testing], but %s calls it" (shown f) (shown g)))
      (tuples "used_for_testing" 2) in
  let kept (f, l, _, msg) = not (Allowed.allowed "dead" f l msg) in
  let all =
    List.sort_uniq compare
      (List.filter kept
         (functions @ globals @ stmts @ fields @ mutables @ constructors
          @ unmatched @ const_unbuilt @ unraised @ unused_exns @ only_inside)) in
  let for_testing = List.sort_uniq compare (List.filter kept for_testing) in
  List.iter (fun x -> Console.print caps (one x ^ "\n")) (all @ for_testing);
  Console.print caps
    (Printf.sprintf "%d functions dead (%d nothing names), %d only through a pointer; %d globals, %d fields, %d never set, %d constructors, %d never matched, %d exceptions, %d statements%s\n"
       (List.length dead) (List.length (List.filter (fun f -> is_own f && not (derived f)) unnamed)) (List.length (tuples "through_pointer" 1))
       (List.length globals) (List.length fields) (List.length mutables)
       (List.length constructors + List.length const_unbuilt) (List.length unmatched)
       (List.length unraised + List.length unused_exns) (List.length stmts)
       (if !exports then
          Printf.sprintf "; %d exported for their unit only"
            (List.length only_inside)
        else ""));
  List.map (fun (f, l, w, m) -> (f, l, w, m, Every_program)) all
  @ List.map (fun (f, l, w, m) -> (f, l, w, m, One_program)) for_testing
