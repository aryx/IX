(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Exhaustive.mli *)

exception Error of int * string

(* a pattern as the check sees it: a constructor's head is a key, its
 * number among its type's or an exception's symbol; a tuple's is "*",
 * a record's "{}" *)
type p =
  | Any
  | Con of string * p list
  | Lit of Ast.constant
  | Range of char * char
  | Alt of p * p

(* the constructors of each key, for a column's completeness: None for
 * an exception's, a tuple's and a record's (always complete) *)
let infos : (string, int option) Hashtbl.t = Hashtbl.create 64

(* (by its type too: Request.Version and Response.Version are two) *)
let key (c : Scope.cons) =
  let _, _, res = c.ctype in
  let ty = match res with Scope.Tconstr (d, _) -> d.tpath | _ -> "?" in
  let n = Some (c.nconst + c.nblock) in
  let k, n =
    match c.kind with
    | Scope.Const i -> (Printf.sprintf "%s.%s#%d" ty c.cname i, n)
    | Scope.Block t -> (Printf.sprintf "%s.%s[%d]" ty c.cname t, n)
    | Scope.Exn g -> ("!" ^ g.gsym, None) in
  Hashtbl.replace infos k n;
  k

let anys n = List.init n (fun _ -> Any)

let rec norm (p : Scope.pattern) : p =
  match p with
  | Scope.Pany | Scope.Pvar _ -> Any
  | Scope.Palias (p, _) | Scope.Pconstraint (p, _) -> norm p
  | Scope.Pconst k -> Lit k
  | Scope.Prange (a, b) -> Range (a, b)
  | Scope.Ptuple ps -> Con ("*", List.map norm ps)
  | Scope.Pcons (c, ps) ->
      (* (C _ stands for all of C's arguments) *)
      let ps =
        if List.length ps = c.arity then List.map norm ps else anys c.arity in
      Con (key c, ps)
  | Scope.Precord [] -> Any
  | Scope.Precord ((l, _) :: _ as fs) ->
      let fields = Array.make l.size Any in
      List.iter (fun ((l : Scope.label), p) -> fields.(l.pos) <- norm p) fs;
      Con ("{}", Array.to_list fields)
  | Scope.Por (a, b) -> Alt (norm a, norm b)

(* the rows with their or-patterns at the head made two rows *)
let rec expand rows =
  List.concat_map (fun r ->
    match r with
    | Alt (a, b) :: rest -> expand [ a :: rest; b :: rest ]
    | _ -> [ r ]) rows

(* the rows that a value made by constructor c (n arguments) can match,
 * its arguments first; the rows that a literal k can match; the rows
 * that a value of none of the column's heads can match *)
let specialize c n rows =
  List.concat_map (fun r ->
    match r with
    | Con (c', ps) :: rest -> if c' = c then [ ps @ rest ] else []
    | Any :: rest -> [ anys n @ rest ]
    | _ -> []) (expand rows)

let specialize_lit k rows =
  List.concat_map (fun r ->
    match r, k with
    | Lit k' :: rest, _ -> if k' = k then [ rest ] else []
    | Range (a, b) :: rest, Ast.Char c ->
        if a <= c && c <= b then [ rest ] else []
    | Any :: rest, _ -> [ rest ]
    | _ -> []) (expand rows)

let default rows =
  List.concat_map (fun r ->
    match r with Any :: rest -> [ rest ] | _ -> []) (expand rows)

(* the heads of the rows' first column, each once with its arity; and
 * whether they are all of their type's *)
let heads rows =
  List.fold_left (fun acc r ->
    match r with
    | Con (c, ps) :: _ when not (List.mem_assoc c acc) ->
        acc @ [ (c, List.length ps) ]
    | _ -> acc) [] (expand rows)

let complete hs =
  match hs with
  | [] -> false
  | (c, _) :: _ -> (
      c = "*" || c = "{}"
      || match Hashtbl.find_opt infos c with
         | Some (Some n) -> List.length hs = n
         | _ -> false)

(* whether the first column has characters *)
let chars rows =
  List.exists (fun r ->
    match r with
    | Lit (Ast.Char _) :: _ | Range _ :: _ -> true
    | _ -> false) (expand rows)

(* whether a row v matches a value that none of the rows matches *)
let rec useful rows v =
  match v with
  | [] -> rows = []
  | Alt (a, b) :: rest -> useful rows (a :: rest) || useful rows (b :: rest)
  | Con (c, ps) :: rest ->
      useful (specialize c (List.length ps) rows) (ps @ rest)
  | Lit k :: rest -> useful (specialize_lit k rows) rest
  | Range (a, b) :: rest -> some_char rows rest (Char.code a) (Char.code b)
  (* (the characters are 256: a column of them is complete when each is
   * matched) *)
  | Any :: rest when chars rows -> some_char rows rest 0 255
  | Any :: rest ->
      let hs = heads rows in
      if complete hs then
        List.exists (fun (c, n) -> useful (specialize c n rows) (anys n @ rest))
          hs
      else useful (default rows) rest

(* whether a character from lo to hi makes the row useful *)
and some_char rows rest lo hi =
  lo <= hi
  && (useful (specialize_lit (Ast.Char (Char.chr lo)) rows) rest
      || some_char rows rest (lo + 1) hi)

let check_cases loc (cases : Scope.case list) =
  let rows =
    List.fold_left (fun rows (p, g, _) ->
      let r = [ norm p ] in
      if not (useful rows r) then
        raise (Error (loc, "a case that is never used"));
      if g = None then rows @ [ r ] else rows) [] cases in
  if useful rows [ Any ] then
    raise (Error (loc, "a match that misses a case"))

let check_let loc p =
  if useful [ [ norm p ] ] [ Any ] then
    raise (Error (loc, "a let whose pattern misses a case"))

let rec expr (e : Scope.expr) =
  match e.e with
  | Scope.Evar _ | Scope.Econst _ -> ()
  | Scope.Elet (_, bs, b) -> binds bs; expr b
  | Scope.Efunction cs -> check_cases e.loc cs; cases cs
  | Scope.Ematch (x, cs) -> expr x; check_cases e.loc cs; cases cs
  | Scope.Etry (x, cs) -> expr x; cases cs
  | Scope.Eapply (f, es) -> expr f; List.iter expr es
  | Scope.Etuple es | Scope.Econs (_, es) | Scope.Earray es -> List.iter expr es
  | Scope.Erecord (_, fs) -> List.iter (fun (_, e) -> expr e) fs
  | Scope.Ewith (x, _, fs) -> expr x; List.iter (fun (_, e) -> expr e) fs
  | Scope.Efield (x, _) | Scope.Eassert x | Scope.Econstraint (x, _) -> expr x
  | Scope.Esetfield (a, _, b) | Scope.Eseq (a, b) | Scope.Ewhile (a, b) ->
      expr a; expr b
  | Scope.Eif (a, b, c) -> expr a; expr b; Option.iter expr c
  | Scope.Efor (_, a, b, _, c) -> expr a; expr b; expr c

and cases cs = List.iter (fun (_, g, b) -> Option.iter expr g; expr b) cs

(* (a binding marked [@@warning "-8"] or "-11" is not checked, as in
 * OCaml: Annotations.partials) *)
and binds bs =
  List.iter (fun (p, (e : Scope.expr)) ->
    if not (Hashtbl.mem Annotations.partials e.span) then begin
      check_let e.loc p; expr e end) bs

let unit_ items =
  List.iter (fun (it : Scope.item) ->
    match it with
    | Scope.Ieval e -> expr e
    | Scope.Ivalue (_, bs, _) -> binds bs
    | Scope.Iexception _ | Scope.Iexternal _ -> ()) items
