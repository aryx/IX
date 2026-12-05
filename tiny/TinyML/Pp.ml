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
      Lexer.error (Printf.sprintf
        "line %d: type %s = [%%mli]: no type %s = ... in the .mli"
        line name name)
    else match tok i with
      | Lexer.KW ("type" | "and") ->
          let j = params (i + 1) in
          if tok j = Lexer.LID name && tok (j + 1) = Lexer.KW "=" then j + 2
          else find (i + 1)
      | _ -> find (i + 1) in
  let rec stop j =
    match tok j with
    | Lexer.KW
        ("type" | "and" | "exception" | "module" | "external" | "end"
        | "open")
    | Lexer.LID "val" | Lexer.EOF -> j
    | _ -> stop (j + 1) in
  let a = find 0 in
  Array.to_list (Array.sub m a (stop a - a))

let mli toks read =
  let m = ref None in
  let the_mli () =
    match !m with Some t -> t | None -> let t = read () in m := Some t; t in
  let tok i =
    if i >= 0 && i < Array.length toks then fst toks.(i) else Lexer.EOF in
  (* (the tokens backwards: = [%mli ] after t's name) *)
  let rec go i acc =
    if i >= Array.length toks then Array.of_list (List.rev acc)
    else match tok i, tok (i - 1), tok (i - 2), tok (i + 1) with
      | Lexer.KW "[%mli", Lexer.KW "=", Lexer.LID name, Lexer.KW "]" ->
          let rhs = rhs (the_mli ()) name (snd toks.(i)) in
          go (i + 2) (List.rev_append rhs acc)
      | _ -> go (i + 1) (toks.(i) :: acc) in
  go 0 []

(*****************************************************************************)
(* [%s "prefix" ^ rest] and [%view f p] *)
(*****************************************************************************)

let is_name x = x.[0] = '_' || (x.[0] >= 'a' && x.[0] <= 'z')

(* [%s]'s parts: Some a literal, None a name; and the names, true an
 * int's *)
let parts line (e : Tree.expr) =
  let rec go (e : Tree.expr) =
    match e with
    | Tree.App (Tree.Var ("^", _), [ a; b ]) -> go a @ go b
    | Tree.Const (Tree.CStr s) -> [ (Some s, None) ]
    | Tree.Var (x, _) when is_name x -> [ (None, Some (x, false)) ]
    | Tree.Annot (Tree.Var (x, _), Tree.TE ("int", [])) ->
        [ (None, Some (x, true)) ]
    | _ ->
        Lexer.error (Printf.sprintf
          "line %d: [%%s]: literals and names joined by ^ expected" line) in
  let ps = go e in
  let rec adjacent = function
    | (None, _) :: (None, _) :: _ -> true
    | _ :: rest -> adjacent rest
    | [] -> false in
  if adjacent ps then
    Lexer.error (Printf.sprintf "line %d: [%%s]: two names side by side" line);
  (List.map fst ps, List.filter_map snd ps)

(* [%view f p]'s parts: f, and p, f's last argument, an expression made
 * a pattern; and p's names *)
let view line (e : Tree.expr) =
  let rec pat (e : Tree.expr) : Tree.pat =
    match e with
    | Tree.Var (x, _) when is_name x -> Tree.PVar x
    | Tree.Con (c, es) -> Tree.PCon (c, List.map pat es)
    | Tree.Tuple es -> Tree.PTuple (List.map pat es)
    | Tree.Const c -> Tree.PConst c
    | _ ->
        Lexer.error (Printf.sprintf
          "line %d: [%%view f p]: p a pattern: constructors, tuples, \
           lists, names, constants" line) in
  let rec vars (p : Tree.pat) =
    match p with
    | Tree.PVar x -> [ (x, false) ]
    | Tree.PCon (_, ps) -> List.concat_map vars ps
    | Tree.PTuple ps -> List.concat_map vars ps
    | _ -> [] in
  match e with
  | Tree.App (f, (_ :: _ as args)) ->
      let n = List.length args in
      let f =
        if n = 1 then f
        else Tree.App (f, List.filteri (fun i _ -> i < n - 1) args) in
      let p = pat (List.nth args (n - 1)) in
      (f, p, vars p)
  | _ ->
      Lexer.error (Printf.sprintf
        "line %d: [%%view f p]: a function applied to a pattern expected"
        line)

(* what a clause's [%s] or [%view] tests its variable by *)
type test = Cut of string option list | View of Tree.expr * Tree.pat

let fresh = ref 0

(* the pattern, each [%s] and [%view] a new variable, which found gets
 * with its test and its names *)
let rec cut_pattern found (p : Tree.pat) : Tree.pat =
  let go = cut_pattern found in
  let add test names =
    incr fresh;
    let v = Printf.sprintf "__s%d" !fresh in
    found := (v, test, names) :: !found;
    Tree.PVar v in
  match p with
  | Tree.PExt ("s", e, line) ->
      let ps, names = parts line e in
      add (Cut ps) names
  | Tree.PExt ("view", e, line) ->
      let f, p, names = view line e in
      add (View (f, p)) names
  | Tree.PCon (c, ps) -> Tree.PCon (c, List.map go ps)
  | Tree.PTuple ps -> Tree.PTuple (List.map go ps)
  | Tree.PAlias (p, x) -> Tree.PAlias (go p, x)
  | Tree.POr (a, b) ->
      let before = !found in
      let a = go a in
      let b = go b in
      if !found != before then
        Lexer.error "[%s] and [%view]: not in an or-pattern";
      Tree.POr (a, b)
  | Tree.PAnnot (p, t) -> Tree.PAnnot (go p, t)
  | Tree.PRecord (fs, idxs, n) ->
      Tree.PRecord (List.map (fun (l, p) -> (l, go p)) fs, idxs, n)
  | Tree.PAny | Tree.PVar _ | Tree.PConst _ | Tree.PExt _ -> p

(* the cell of a variable __s12, __c12, in which the guard keeps what it
 * found for the body *)
let cell v = "__c" ^ String.sub v 3 (String.length v - 3)

(* the guard and the body around each test: the guard tests once, and
 * keeps the names' values in the variable's cell (a guard cannot give
 * its names to the body); the body takes them from it, a failure never
 * taken after (tiny-ml refuses a match that misses a case). The cells
 * are the match's: matched() puts let __c12 = ref None before it, each
 * evaluation of the match a cell of its own, so that a call of the
 * same function in the guard does not overwrite it. *)
let cut_clause found g e =
  let con c args = Tree.Con (Tree.resolve_con c, args) in
  let pcon c args = Tree.PCon (Tree.resolve_con c, args) in
  let app f args = Tree.App (Tree.var f, args) in
  let false_ = [ (Tree.PAny, None, Tree.Con ("false", [])) ] in
  let tuple names =
    match names with
    | [] -> Tree.Con ("()", [])
    | [ (x, _) ] -> Tree.var x
    | l -> Tree.Tuple (List.map (fun (x, _) -> Tree.var x) l) in
  let ptuple names =
    match names with
    | [] -> Tree.PCon ("()", [])
    | [ (x, _) ] -> Tree.PVar x
    | l -> Tree.PTuple (List.map (fun (x, _) -> Tree.PVar x) l) in
  let guard (v, test, names) inner =
    let keep =
      Tree.Seq
        (app ":=" [ Tree.var (cell v); con "Some" [ tuple names ] ], inner) in
    match test with
    | View (f, p) ->
        Tree.Match (Tree.App (f, [ Tree.var v ]), (p, None, keep) :: false_)
    | Cut parts ->
        let ints =
          List.fold_right (fun (x, is_int) k ->
            if not is_int then k
            else Tree.Match (app "int_of_string_opt" [ Tree.var x ],
              (pcon "Some" [ Tree.PVar x ], None, k) :: false_))
            names keep in
        let pnames =
          List.fold_right (fun (x, _) l -> Tree.PCon ("::", [ Tree.PVar x; l ]))
            names (Tree.PCon ("[]", [])) in
        let eparts =
          List.fold_right (fun p l ->
            let part = match p with
              | Some s -> con "Some" [ Tree.Const (Tree.CStr s) ]
              | None -> con "None" [] in
            Tree.Con ("::", [ part; l ])) parts (Tree.Con ("[]", [])) in
        Tree.Match (app "Mlinternal.cut" [ eparts; Tree.var v ],
          (pcon "Some" [ pnames ], None, ints) :: false_) in
  let never = app "failwith" [ Tree.Const (Tree.CStr "[%s]") ] in
  let body (v, _, names) inner =
    Tree.Match (app "!" [ Tree.var (cell v) ],
      [ (pcon "Some" [ ptuple names ], None, inner);
        (Tree.PAny, None, never) ]) in
  let g = match g with Some g -> g | None -> Tree.Con ("true", []) in
  (Some (List.fold_right guard found g), List.fold_right body found e)

(*****************************************************************************)
(* The tree *)
(*****************************************************************************)

(* a match, its clauses rewritten, after the cells of their tests *)
let rec matched (wrap : Tree.case list -> Tree.expr) cs =
  let cells = ref [] in
  let cs = List.map (clause cells) cs in
  List.fold_left (fun e c ->
      let none = Tree.Con (Tree.resolve_con "None", []) in
      Tree.Let (Tree.Nonrecursive,
        [ (Tree.PVar c, Tree.App (Tree.var "ref", [ none ])) ], e))
    (wrap cs) !cells

and expr (e : Tree.expr) : Tree.expr =
  let fields fs = List.map (fun (l, e) -> (l, expr e)) fs in
  match e with
  | Tree.Const _ | Tree.Var _ -> e
  | Tree.Con (c, es) -> Tree.Con (c, List.map expr es)
  | Tree.Tuple es -> Tree.Tuple (List.map expr es)
  | Tree.App (f, es) -> Tree.App (expr f, List.map expr es)
  | Tree.Fun (xs, b) -> Tree.Fun (xs, expr b)
  | Tree.Let (r, bs, b) -> Tree.Let (r, binds bs, expr b)
  | Tree.Match (e, cs) ->
      let e = expr e in
      matched (fun cs -> Tree.Match (e, cs)) cs
  | Tree.Try (e, cs) ->
      let e = expr e in
      matched (fun cs -> Tree.Try (e, cs)) cs
  | Tree.If (a, b, c) -> Tree.If (expr a, expr b, expr c)
  | Tree.Seq (a, b) -> Tree.Seq (expr a, expr b)
  | Tree.While (a, b) -> Tree.While (expr a, expr b)
  | Tree.For (x, a, b, up, c) -> Tree.For (x, expr a, expr b, up, expr c)
  | Tree.Record (fs, idxs) -> Tree.Record (fields fs, idxs)
  | Tree.With (e, fs, idxs, n) -> Tree.With (expr e, fields fs, idxs, n)
  | Tree.Dot (e, l, i) -> Tree.Dot (expr e, l, i)
  | Tree.SetDot (e, l, i, v) -> Tree.SetDot (expr e, l, i, expr v)
  | Tree.Annot (e, t) -> Tree.Annot (expr e, t)

and binds bs = List.map (fun (p, e) -> (p, expr e)) bs

and clause cells (p, g, e) =
  let g = Option.map expr g and e = expr e in
  let found = ref [] in
  let p = cut_pattern found p in
  match List.rev !found with
  | [] -> (p, g, e)
  | found ->
      List.iter (fun (v, _, _) -> cells := cell v :: !cells) found;
      let g, e = cut_clause found g e in
      (p, g, e)

let items is =
  List.map (fun (it, line) ->
    match it with
    | Tree.ILet (r, bs) -> (Tree.ILet (r, binds bs), line)
    | _ -> (it, line)) is
