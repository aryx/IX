(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Pp.mli *)

(*****************************************************************************)
(* type t = [%mli] *)
(*****************************************************************************)

(* the .mli's tokens of t's right side: after type or and, the
 * parameters, t and =, up to the next item *)
let rhs (m : (Lexer.token * int) array) name line =
  let n = Array.length m in
  let tok i = if i < n then fst m.(i) else Lexer.EOF in
  let rec params j =
    match tok j with
    | Lexer.KW "'" -> params (j + 2)
    | Lexer.KW ("(" | "," | ")") -> params (j + 1)
    | _ -> j in
  let rec find i =
    if i >= n then
      Lexer.error (Printf.sprintf "line %d: type %s = [%%mli]: no type %s = ... in the .mli" line name name)
    else match tok i with
      | Lexer.KW ("type" | "and") ->
          let j = params (i + 1) in
          if tok j = Lexer.LID name && tok (j + 1) = Lexer.KW "=" then j + 2 else find (i + 1)
      | _ -> find (i + 1) in
  let rec stop j =
    match tok j with
    | Lexer.KW ("type" | "and" | "exception" | "module" | "external" | "end" | "open")
    | Lexer.LID "val" | Lexer.EOF -> j
    | _ -> stop (j + 1) in
  let a = find 0 in
  Array.to_list (Array.sub m a (stop a - a))

let mli toks read =
  let m = ref None in
  let the_mli () = match !m with Some t -> t | None -> let t = read () in m := Some t; t in
  let tok i = if i >= 0 && i < Array.length toks then fst toks.(i) else Lexer.EOF in
  (* (the tokens backwards: = [%mli ] after t's name) *)
  let rec go i acc =
    if i >= Array.length toks then Array.of_list (List.rev acc)
    else match tok i, tok (i - 1), tok (i - 2), tok (i + 1) with
      | Lexer.KW "[%mli", Lexer.KW "=", Lexer.LID name, Lexer.KW "]" ->
          go (i + 2) (List.rev_append (rhs (the_mli ()) name (snd toks.(i))) acc)
      | _ -> go (i + 1) (toks.(i) :: acc) in
  go 0 []

(*****************************************************************************)
(* [%s "prefix" ^ rest] *)
(*****************************************************************************)

(* the payload's parts: Some a literal, None a name; and the names, true
 * an int's *)
let parts line (e : Tree.expr) =
  let rec go (e : Tree.expr) =
    match e with
    | Tree.App (Tree.Var ("^", _), [ a; b ]) -> go a @ go b
    | Tree.Const (Tree.CStr s) -> [ (Some s, None) ]
    | Tree.Var (x, _) when x.[0] = '_' || (x.[0] >= 'a' && x.[0] <= 'z') -> [ (None, Some (x, false)) ]
    | Tree.Annot (Tree.Var (x, _), Tree.TE ("int", [])) -> [ (None, Some (x, true)) ]
    | _ ->
        Lexer.error (Printf.sprintf "line %d: [%%s]: literals and names joined by ^ expected" line) in
  let ps = go e in
  let rec adjacent = function
    | (None, _) :: (None, _) :: _ -> true
    | _ :: rest -> adjacent rest
    | [] -> false in
  if adjacent ps then Lexer.error (Printf.sprintf "line %d: [%%s]: two names side by side" line);
  (List.map fst ps, List.filter_map snd ps)

let fresh = ref 0

(* the pattern, each [%s] a new variable, which found gets with its parts *)
let rec cut_pattern found (p : Tree.pat) : Tree.pat =
  let go = cut_pattern found in
  match p with
  | Tree.PExt ("s", e, line) ->
      incr fresh;
      let v = Printf.sprintf "__s%d" !fresh in
      let ps, names = parts line e in
      found := (v, ps, names) :: !found;
      Tree.PVar v
  | Tree.PCon (c, ps) -> Tree.PCon (c, List.map go ps)
  | Tree.PTuple ps -> Tree.PTuple (List.map go ps)
  | Tree.PAlias (p, x) -> Tree.PAlias (go p, x)
  | Tree.POr (a, b) ->
      let before = !found in
      let a = go a in
      let b = go b in
      if !found != before then Lexer.error "[%s]: not in an or-pattern";
      Tree.POr (a, b)
  | Tree.PAnnot (p, t) -> Tree.PAnnot (go p, t)
  | Tree.PRecord (fs, idxs, n) -> Tree.PRecord (List.map (fun (l, p) -> (l, go p)) fs, idxs, n)
  | Tree.PAny | Tree.PVar _ | Tree.PConst _ | Tree.PExt _ -> p

(* the guard and the body around each string's cut: in the guard, false
 * when it does not cut; in the body, a failure never taken (tiny-ml
 * refuses a match that misses a case) *)
let cut_clause found g e =
  let con c args = Tree.Con (Tree.resolve_con c, args) in
  let pcon c args = Tree.PCon (Tree.resolve_con c, args) in
  let wrap fail (v, parts, names) inner =
    let ints =
      List.fold_right (fun (x, is_int) k ->
        if not is_int then k
        else Tree.Match (Tree.App (Tree.var "int_of_string_opt", [ Tree.var x ]),
          (pcon "Some" [ Tree.PVar x ], None, k) :: fail)) names inner in
    let pnames =
      List.fold_right (fun (x, _) l -> Tree.PCon ("::", [ Tree.PVar x; l ]))
        names (Tree.PCon ("[]", [])) in
    let eparts =
      List.fold_right (fun p l ->
        let part = match p with
          | Some s -> con "Some" [ Tree.Const (Tree.CStr s) ]
          | None -> con "None" [] in
        Tree.Con ("::", [ part; l ])) parts (Tree.Con ("[]", [])) in
    Tree.Match (Tree.App (Tree.var "Mlinternal.cut", [ eparts; Tree.var v ]),
      (pcon "Some" [ pnames ], None, ints) :: fail) in
  let false_ = [ (Tree.PAny, None, Tree.Con ("false", [])) ] in
  let never = [ (Tree.PAny, None, Tree.App (Tree.var "failwith", [ Tree.Const (Tree.CStr "[%s]") ])) ] in
  let g = match g with Some g -> g | None -> Tree.Con ("true", []) in
  (Some (List.fold_right (wrap false_) found g), List.fold_right (wrap never) found e)

(*****************************************************************************)
(* The tree *)
(*****************************************************************************)

let rec expr (e : Tree.expr) : Tree.expr =
  match e with
  | Tree.Const _ | Tree.Var _ -> e
  | Tree.Con (c, es) -> Tree.Con (c, List.map expr es)
  | Tree.Tuple es -> Tree.Tuple (List.map expr es)
  | Tree.App (f, es) -> Tree.App (expr f, List.map expr es)
  | Tree.Fun (xs, b) -> Tree.Fun (xs, expr b)
  | Tree.Let (r, bs, b) -> Tree.Let (r, binds bs, expr b)
  | Tree.Match (e, cs) -> Tree.Match (expr e, List.map clause cs)
  | Tree.Try (e, cs) -> Tree.Try (expr e, List.map clause cs)
  | Tree.If (a, b, c) -> Tree.If (expr a, expr b, expr c)
  | Tree.Seq (a, b) -> Tree.Seq (expr a, expr b)
  | Tree.While (a, b) -> Tree.While (expr a, expr b)
  | Tree.For (x, a, b, up, c) -> Tree.For (x, expr a, expr b, up, expr c)
  | Tree.Record (fs, idxs) -> Tree.Record (List.map (fun (l, e) -> (l, expr e)) fs, idxs)
  | Tree.With (e, fs, idxs, n) -> Tree.With (expr e, List.map (fun (l, e) -> (l, expr e)) fs, idxs, n)
  | Tree.Dot (e, l, i) -> Tree.Dot (expr e, l, i)
  | Tree.SetDot (e, l, i, v) -> Tree.SetDot (expr e, l, i, expr v)
  | Tree.Annot (e, t) -> Tree.Annot (expr e, t)

and binds bs = List.map (fun (p, e) -> (p, expr e)) bs

and clause (p, g, e) =
  let g = Option.map expr g and e = expr e in
  let found = ref [] in
  let p = cut_pattern found p in
  if !found = [] then (p, g, e)
  else let g, e = cut_clause (List.rev !found) g e in (p, g, e)

let items is =
  List.map (fun (it, line) ->
    match it with
    | Tree.ILet (r, bs) -> (Tree.ILet (r, binds bs), line)
    | _ -> (it, line)) is
