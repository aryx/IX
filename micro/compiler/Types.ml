(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Types.mli
 *)

(*****************************************************************************)
(* Types *)
(*****************************************************************************)

(* A type: a variable, a constructor applied ("int", "list", "->",
 * "*", "Files.t"), or the i-th parameter of a declaration or of a
 * toplevel's type, which each use replaces by a fresh variable. *)
type ty = Tvar of tvar | Tcon of string * ty list | Tgen of int
and tvar = { mutable tlink : ty option; tid : int }

(* (a variant's kind is Dabstract: the checker asks only whether a type
 * is an alias, to expand, or a record, to find its fields) *)
type kind = Dabstract | Dalias of ty | Drecord

(* A constructor: its type's name and parameters, its arguments. *)
type cdecl = { ctype : string; cparams : int; cargs : ty list }

(* A field: its record's name and parameters, its type, mutable. *)
type fdecl = { ftype : string; fparams : int; fty : ty; fmut : bool }

(* The program's names so far, qualified (List.map, Shape.Circle), and
 * the current toplevel's type variables ('a). *)
type state = {
  mutable modname : string;
  mutable file : string;
  mutable line : int;
  mutable nvar : int;
  mutable tyvars : (string * ty) list;
  mutable values : (string * ty) list;
  mutable kinds : (string * kind) list;
  mutable cdecls : (string * cdecl) list;
  mutable fdecls : (string * fdecl) list;
  mutable phrase : bool;  (* a toplevel's phrase: no signature wanted *)
}

let error (st : state) (msg : string) : 'a =
  raise (Lexer.Error (st.file, st.line, msg))

let con (n : string) : ty = Tcon (n, [])
let arrow (a : ty) (b : ty) : ty = Tcon ("->", [ a; b ])

let fresh (st : state) : ty =
  st.nvar <- st.nvar + 1;
  Tvar { tlink = None; tid = st.nvar }

let rec fresh_n (st : state) (n : int) : ty list =
  if n = 0 then [] else fresh st :: fresh_n st (n - 1)

let rec find (n : string) (l : (string * 'a) list) : 'a option =
  match l with
  | [] -> None
  | (m, x) :: rest -> if m = n then Some x else find n rest

let unzip (l : ('a * 'b) list) : 'a list * 'b list =
  (List.map fst l, List.map snd l)

let rec repr (t : ty) : ty =
  match t with
  | Tvar v -> ( match v.tlink with Some u -> repr u | None -> t)
  | _ -> t

(* A type for a message; its variables 'a, 'b in the order they come,
 * names shared by the types of one message. *)
let rec show (names : (int * string) list ref) (t : ty) : string =
  let show_all (sep : string) (ts : ty list) : string =
    String.concat sep (List.map (show names) ts)
  in
  match repr t with
  | Tvar v -> (
      try List.assoc v.tid !names
      with Not_found ->
        let a = "'" ^ String.make 1 (Char.chr (97 + List.length !names)) in
        names := (v.tid, a) :: !names;
        a)
  | Tgen i -> "'" ^ string_of_int i
  | Tcon ("->", [ a; b ]) ->
      (match repr a with
       | Tcon ("->", _) -> "(" ^ show names a ^ ")"
       | _ -> show names a)
      ^ " -> " ^ show names b
  | Tcon ("*", ts) -> String.concat " * " (List.map (atom names) ts)
  | Tcon (n, []) -> n
  | Tcon (n, [ t ]) -> atom names t ^ " " ^ n
  | Tcon (n, ts) -> "(" ^ show_all ", " ts ^ ") " ^ n

(* t, in parentheses if an arrow or a tuple, as OCaml prints it. *)
and atom (names : (int * string) list ref) (t : ty) : string =
  match repr t with
  | Tcon ("->", _) | Tcon ("*", _) -> "(" ^ show names t ^ ")"
  | _ -> show names t

(* t, its parameters replaced by args *)
let rec subst (args : ty list) (t : ty) : ty =
  match repr t with
  | Tgen i -> List.nth args i
  | Tcon (n, ts) -> Tcon (n, List.map (subst args) ts)
  | t -> t

let instantiate (st : state) (t : ty) : ty =
  let vars = ref [] in
  let rec inst (t : ty) : ty =
    match repr t with
    | Tgen i -> (
        try List.assoc i !vars
        with Not_found ->
          let v = fresh st in
          vars := (i, v) :: !vars;
          v)
    | Tcon (n, ts) -> Tcon (n, List.map inst ts)
    | t -> t
  in
  inst t

(* A toplevel's type: its variables become parameters. *)
let generalize (t : ty) : ty =
  let vars = ref [] in
  let rec gen (t : ty) : ty =
    match repr t with
    | Tvar v -> (
        try List.assoc v.tid !vars
        with Not_found ->
          let g = Tgen (List.length !vars) in
          vars := (v.tid, g) :: !vars;
          g)
    | Tcon (n, ts) -> Tcon (n, List.map gen ts)
    | t -> t
  in
  gen t

(*****************************************************************************)
(* Unification *)
(*****************************************************************************)

(* An abbreviation's type, one step. *)
let expand (st : state) (t : ty) : ty option =
  match t with
  | Tcon (n, args) -> (
      match find n st.kinds with
      | Some (Dalias body) -> Some (subst args body)
      | _ -> None)
  | _ -> None

let rec occurs (v : tvar) (t : ty) : bool =
  match repr t with
  | Tvar w -> w == v
  | Tcon (_, ts) -> List.exists (occurs v) ts
  | Tgen _ -> false

let rec unify (st : state) (a : ty) (b : ty) : unit =
  let a = repr a and b = repr b in
  match (a, b) with
  | Tvar v, Tvar w when v == w -> ()
  | Tvar v, _ -> bind st v b
  | _, Tvar v -> bind st v a
  | Tcon (n, xs), Tcon (m, ys) when n = m && List.length xs = List.length ys ->
      List.iter2 (unify st) xs ys
  | _ -> (
      match expand st a with
      | Some a -> unify st a b
      | None -> (
          match expand st b with
          | Some b -> unify st a b
          | None ->
              let names = ref [] in
              let a = show names a in
              let b = show names b in
              error st ("a type " ^ a ^ " where " ^ b ^ " is wanted")))

and bind (st : state) (v : tvar) (t : ty) : unit =
  if occurs v t then error st ("a cyclic type " ^ show (ref []) t);
  v.tlink <- Some t

(* t with its abbreviations expanded, at its head *)
let rec head (st : state) (t : ty) : ty =
  match expand st (repr t) with Some t -> head st t | None -> repr t

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

let qualified (name : string) : bool = String.contains name '.'

(* Where the module of a qualified name ends. *)
let rec last_dot (name : string) (i : int) : int =
  if i < 0 || name.[i] = '.' then i else last_dot name (i - 1)

let base (name : string) : string =
  let i = last_dot name (String.length name - 1) in
  String.sub name (i + 1) (String.length name - i - 1)

let module_of (name : string) : string =
  let i = last_dot name (String.length name - 1) in
  if i < 0 then "" else String.sub name 0 i

let assoc (n : string) (l : (string * 'a) list) : (string * 'a) option =
  match find n l with Some x -> Some (n, x) | None -> None

(* A name as written to its qualified name: itself (a built-in, or
 * qualified), the module's own, Stdlib's; a constructor or a field
 * (any) of another module, unqualified, if one module only has it, as
 * OCaml finds it by the type. *)
let resolve (st : state) (l : (string * 'a) list) (name : string)
    (what : string) (any : bool) : string * 'a =
  let suffix = "." ^ name in
  let ends (n : string) : bool =
    let k = String.length n - String.length suffix in
    k > 0 && String.sub n k (String.length suffix) = suffix
  in
  let candidates () : (string * 'a) list =
    if any && not (qualified name) then List.filter (fun (n, _) -> ends n) l
    else []
  in
  match assoc name l with
  | Some x -> x
  | None -> (
      match assoc (st.modname ^ suffix) l with
      | Some x when not (qualified name) -> x
      | _ -> (
          match assoc ("Stdlib" ^ suffix) l with
          | Some x when not (qualified name) -> x
          | _ -> (
              match candidates () with
              | [ x ] -> x
              | [] -> error st ("unbound " ^ what ^ " " ^ name)
              | _ ->
                  error st
                    ("the " ^ what ^ " " ^ name
                     ^ " is of several modules: say which"))))

let builtins : (string * int) list =
  [ ("int", 0); ("char", 0); ("string", 0); ("bytes", 0); ("bool", 0);
    ("unit", 0); ("exn", 0); ("list", 1); ("array", 1) ]

let type_name (st : state) (n : string) : string =
  if List.mem_assoc n builtins then n
  else fst (resolve st st.kinds n "type" false)

(* A type as written; its variables the toplevel's (st.tyvars). *)
let rec of_tree (st : state) (t : Tree.ty) : ty =
  match t with
  | Tree.Tyvar a -> (
      try List.assoc a st.tyvars
      with Not_found ->
        let v = fresh st in
        st.tyvars <- (a, v) :: st.tyvars;
        v)
  | Tree.Tycon (n, args) -> Tcon (type_name st n, List.map (of_tree st) args)
  | Tree.Tyarrow (a, b) -> arrow (of_tree st a) (of_tree st b)
  | Tree.Tytuple ts -> Tcon ("*", List.map (of_tree st) ts)

let int_t : ty = con "int"
let bool_t : ty = con "bool"
let unit_t : ty = con "unit"

(*****************************************************************************)
(* Constructors and fields *)
(*****************************************************************************)

(* The constructor c applied: its qualified name, its arguments' types,
 * its result's type. *)
let constr (st : state) (c : string) : string * ty list * ty =
  let q, d = resolve st st.cdecls c "constructor" true in
  let params = fresh_n st d.cparams in
  (q, List.map (subst params) d.cargs, Tcon (d.ctype, params))

(* The field f of a record of type t: its qualified name, its
 * declaration, the record's type parameters. *)
let field (st : state) (t : ty) (f : string) : string * fdecl * ty list =
  match head st t with
  | Tcon (n, args) when find n st.kinds = Some Drecord -> (
      let q = module_of n ^ "." ^ base f in
      match find q st.fdecls with
      | Some d when d.ftype = n -> (q, d, args)
      | _ -> error st ("the type " ^ n ^ " has no field " ^ f))
  | _ ->
      let q, d = resolve st st.fdecls f "field" true in
      let params = fresh_n st d.fparams in
      unify st t (Tcon (d.ftype, params));
      (q, d, params)

(* A constructor's arguments, as many as its declaration's: C (a, b)
 * of a C of one argument is C of the tuple. *)
let args_for (st : state) (c : string) (n : int) (args : 'a list)
    (tuple : 'a list -> 'a) : 'a list =
  let args = if n = 1 && List.length args > 1 then [ tuple args ] else args in
  if List.length args <> n then
    error st
      ("the constructor " ^ c ^ " wants " ^ string_of_int n ^ " arguments");
  args

(*****************************************************************************)
(* Patterns *)
(*****************************************************************************)

(* p checked against t: p with its names qualified, and the names it
 * binds with their types. *)
let rec pat (st : state) (p : Tree.pat) (t : ty)
    : Tree.pat * (string * ty) list =
  match p with
  | Tree.Pany -> (p, [])
  | Tree.Pvar x -> (p, [ (x, t) ])
  | Tree.Pint _ -> unify st t int_t; (p, [])
  | Tree.Pchar _ -> unify st t (con "char"); (p, [])
  | Tree.Pstring _ -> unify st t (con "string"); (p, [])
  | Tree.Pconstr (c, ps) ->
      let q, targs, tres = constr st c in
      unify st t tres;
      let ps =
        (* C _ for a C of several arguments *)
        if ps = [ Tree.Pany ] then List.map (fun _ -> Tree.Pany) targs
        else args_for st c (List.length targs) ps (fun ps -> Tree.Ptuple ps)
      in
      let ps, bs = pats st ps targs in
      (Tree.Pconstr (q, ps), bs)
  | Tree.Ptuple ps ->
      let ts = fresh_n st (List.length ps) in
      unify st t (Tcon ("*", ts));
      let ps, bs = pats st ps ts in
      (Tree.Ptuple ps, bs)
  | Tree.Precord fs ->
      let fs, bs =
        unzip
          (List.map
             (fun (f, p) ->
               let q, d, args = field st t f in
               let p, bs = pat st p (subst args d.fty) in
               ((q, p), bs))
             fs)
      in
      (Tree.Precord fs, List.concat bs)
  | Tree.Por (a, b) ->
      let a, ba = pat st a t in
      let b, bb = pat st b t in
      if ba @ bb <> [] then error st "an or-pattern with variables";
      (Tree.Por (a, b), [])
  | Tree.Ptyped (p, ty) ->
      unify st t (of_tree st ty);
      pat st p t

and pats (st : state) (ps : Tree.pat list) (ts : ty list)
    : Tree.pat list * (string * ty) list =
  match (ps, ts) with
  | p :: ps, t :: ts ->
      let p, b = pat st p t in
      let ps, bs = pats st ps ts in
      (p :: ps, b @ bs)
  | _ -> ([], [])

(*****************************************************************************)
(* Expressions *)
(*****************************************************************************)

(* The comparisons that are an instruction on ints, chars and bools. *)
let int_ops : (string * string) list =
  [ ("Stdlib.=", "Stdlib.=="); ("Stdlib.<>", "Stdlib.!=");
    ("Stdlib.<", "Stdlib.lt_"); ("Stdlib.>", "Stdlib.gt_");
    ("Stdlib.<=", "Stdlib.le_"); ("Stdlib.>=", "Stdlib.ge_") ]

let is_word (st : state) (t : ty) : bool =
  match head st t with
  | Tcon ("int", []) | Tcon ("char", []) | Tcon ("bool", []) -> true
  | _ -> false

(* The capability a phrase gives for t from its env, the toplevel's
 * (Toplevel.mli): the record, or one of its fields. *)
let capability (st : state) (t : ty) : Tree.expr option =
  match head st t with
  | Tcon ("Cap.t", []) -> Some (Tree.Var "env")
  | Tcon ("Cap.disk", []) -> Some (Tree.Field (Tree.Var "env", "disk"))
  | Tcon ("Cap.screen", []) -> Some (Tree.Field (Tree.Var "env", "screen"))
  | Tcon ("Cap.input", []) -> Some (Tree.Field (Tree.Var "env", "input"))
  | _ -> None

(* e's type, and e with its global names qualified; env: the locals. *)
let rec expr (st : state) (env : (string * ty) list) (e : Tree.expr)
    : ty * Tree.expr =
  match e with
  | Tree.Int _ -> (int_t, e)
  | Tree.Char _ -> (con "char", e)
  | Tree.String _ -> (con "string", e)
  | Tree.Var x -> var st env x true
  | Tree.Constr (c, es) ->
      let q, targs, tres = constr st c in
      let es = args_for st c (List.length targs) es (fun es -> Tree.Tuple es) in
      (tres, Tree.Constr (q, List.map2 (check st env) es targs))
  | Tree.Apply (f, args) ->
      let tf, f =
        match (f, args) with
        | Tree.Var x, a :: _ when st.phrase ->
            (* a capability given already: none added *)
            var st env x (capability st (fst (expr st env a)) = None)
        | _ -> expr st env f
      in
      let tr, args =
        List.fold_left
          (fun (tf, done_) a ->
            let ta, a = expr st env a in
            let r = fresh st in
            unify st (arrow ta r) tf;
            (r, done_ @ [ (a, ta) ]))
          (tf, []) args
      in
      let f =
        match (f, args) with
        | Tree.Var op, [ (_, ta); _ ]
          when List.mem_assoc op int_ops && is_word st ta ->
            Tree.Var (List.assoc op int_ops)
        | _ -> f
      in
      (tr, Tree.Apply (f, List.map fst args))
  | Tree.Fun (x, ann, body) ->
      let tx = match ann with Some t -> of_tree st t | None -> fresh st in
      let tb, body = expr st ((x, tx) :: env) body in
      (arrow tx tb, Tree.Fun (x, ann, body))
  | Tree.Let (false, bs, body) ->
      let bs = List.map (fun (x, e) -> (x, expr st env e)) bs in
      let env = List.map (fun (x, (t, _)) -> (x, t)) bs @ env in
      let t, body = expr st env body in
      (t, Tree.Let (false, List.map (fun (x, (_, e)) -> (x, e)) bs, body))
  | Tree.Let (true, bs, body) ->
      let env = List.map (fun (x, _) -> (x, fresh st)) bs @ env in
      let bs =
        List.map (fun (x, e) -> (x, check st env e (List.assoc x env))) bs
      in
      let t, body = expr st env body in
      (t, Tree.Let (true, bs, body))
  | Tree.Match (e, cs, ln) ->
      let te, e = expr st env e in
      let r = fresh st in
      (r, Tree.Match (e, cases st env cs te r, ln))
  | Tree.Try (e, cs, ln) ->
      let t, e = expr st env e in
      (t, Tree.Try (e, cases st env cs (con "exn") t, ln))
  | Tree.If (c, a, b) ->
      let c = check st env c bool_t in
      let t, a = expr st env a in
      (t, Tree.If (c, a, check st env b t))
  | Tree.Seq (a, b) ->
      let _, a = expr st env a in
      let t, b = expr st env b in
      (t, Tree.Seq (a, b))
  | Tree.Tuple es ->
      let ts, es = unzip (List.map (expr st env) es) in
      (Tcon ("*", ts), Tree.Tuple es)
  | Tree.Record fs ->
      let t = fresh st in
      (t, Tree.Record (fields st env t fs))
  | Tree.With (r, fs) ->
      let t, r = expr st env r in
      (t, Tree.With (r, fields st env t fs))
  | Tree.Field (r, f) ->
      let t, r = expr st env r in
      let q, d, args = field st t f in
      (subst args d.fty, Tree.Field (r, q))
  | Tree.Setfield (r, f, v) ->
      let t, r = expr st env r in
      let q, d, args = field st t f in
      if not d.fmut then error st ("the field " ^ f ^ " is not mutable");
      (unit_t, Tree.Setfield (r, q, check st env v (subst args d.fty)))
  | Tree.While (c, body) ->
      let c = check st env c bool_t in
      let _, body = expr st env body in
      (unit_t, Tree.While (c, body))
  | Tree.For (i, a, up, b, body) ->
      let a = check st env a int_t and b = check st env b int_t in
      let _, body = expr st ((i, int_t) :: env) body in
      (unit_t, Tree.For (i, a, up, b, body))
  | Tree.Annot (e, ann) ->
      let t = of_tree st ann in
      (t, Tree.Annot (check st env e t, ann))

(* The name x: a local, or a global qualified. In a phrase, a global
 * whose first parameter is a capability is given it when give, so that
 * a command is written as Oberon's, Edit.store for Edit.store env,
 * Files.list for Files.list env.disk. *)
and var (st : state) (env : (string * ty) list) (x : string) (give : bool)
    : ty * Tree.expr =
  match find x env with
  | Some t -> (t, Tree.Var x)
  | None -> (
      let q, t = resolve st st.values x "value" false in
      let t = instantiate st t in
      match head st t with
      | Tcon ("->", [ a; r ]) when give && st.phrase -> (
          match capability st a with
          | Some c -> (r, Tree.Apply (Tree.Var q, [ snd (expr st env c) ]))
          | None -> (t, Tree.Var q))
      | _ -> (t, Tree.Var q))

and check (st : state) (env : (string * ty) list) (e : Tree.expr) (t : ty)
    : Tree.expr =
  let te, e = expr st env e in
  unify st te t;
  e

and fields (st : state) (env : (string * ty) list) (t : ty)
    (fs : (string * Tree.expr) list) : (string * Tree.expr) list =
  List.map
    (fun (f, e) ->
      let q, d, args = field st t f in
      (q, check st env e (subst args d.fty)))
    fs

(* The cases against a value of type t, their bodies of type r. *)
and cases (st : state) (env : (string * ty) list) (cs : Tree.case list) (t : ty)
    (r : ty) : Tree.case list =
  List.map
    (fun (c : Tree.case) ->
      let p, bs = pat st c.cpat t in
      let env = bs @ env in
      let g =
        match c.cguard with
        | Some g -> Some (check st env g bool_t)
        | None -> None
      in
      let body = check st env c.cbody r in
      let case : Tree.case = { cpat = p; cguard = g; cbody = body } in
      case)
    cs

(*****************************************************************************)
(* Toplevel *)
(*****************************************************************************)

(* Whether e says its type: a signature on every toplevel definition
 * (language.md), each parameter's and the result's. *)
let rec signed (e : Tree.expr) : bool =
  match e with
  | Tree.Annot _ -> true
  | Tree.Fun (_, Some _, body) -> signed body
  | Tree.Match (Tree.Var _, [ c ], _) -> signed c.cbody (* a pattern *)
  | _ -> false

let define (st : state) (x : string) (t : ty) : unit =
  st.values <- (st.modname ^ "." ^ x, t) :: st.values

let declare (st : state) (ds : Tree.tydef list) : unit =
  (* the names first, for the types that refer to each other *)
  List.iter (fun (d : Tree.tydef) ->
      st.kinds <- (st.modname ^ "." ^ d.tname, Dabstract) :: st.kinds) ds;
  List.iter
    (fun (d : Tree.tydef) ->
      let name = st.modname ^ "." ^ d.tname in
      let n = List.length d.tparams in
      st.tyvars <- List.mapi (fun i a -> (a, Tgen i)) d.tparams;
      let kind =
        match d.tkind with
        | Tree.Abstract -> Dabstract
        | Tree.Alias t -> Dalias (of_tree st t)
        | Tree.Variant cs ->
            List.iter
              (fun (c, args) ->
                let args = List.map (of_tree st) args in
                let cd = { ctype = name; cparams = n; cargs = args } in
                st.cdecls <- (st.modname ^ "." ^ c, cd) :: st.cdecls)
              cs;
            Dabstract
        | Tree.Recordty fs ->
            List.iter
              (fun (f, m, t) ->
                let t = of_tree st t in
                let fd = { ftype = name; fparams = n; fty = t; fmut = m } in
                st.fdecls <- (st.modname ^ "." ^ f, fd) :: st.fdecls)
              fs;
            Drecord
      in
      st.kinds <- (name, kind) :: st.kinds)
    ds

let item (st : state) (it : Tree.item) : Tree.item =
  st.tyvars <- [];
  match it with
  | Tree.Itype ds -> declare st ds; it
  | Tree.Iexn (c, args) ->
      let args = List.map (of_tree st) args in
      let cd = { ctype = "exn"; cparams = 0; cargs = args } in
      st.cdecls <- (st.modname ^ "." ^ c, cd) :: st.cdecls;
      it
  | Tree.Iext (x, t, _) -> define st x (generalize (of_tree st t)); it
  | Tree.Ival _ -> it
  | Tree.Ilet (r, bs, line) ->
      st.line <- line;
      List.iter
        (fun (x, e) ->
          if x <> "_" && not st.phrase && not (signed e) then
            error st
              ("the toplevel " ^ x
               ^ " wants its signature: annotate its parameters"
               ^ " and its result"))
        bs;
      let ts = List.map (fun _ -> fresh st) bs in
      if r then List.iter2 (define st) (List.map fst bs) ts;
      let bs = List.map2 (fun (x, e) t -> (x, check st [] e t)) bs ts in
      List.iter2
        (fun (x, _) t -> if x <> "_" then define st x (generalize t))
        bs ts;
      Tree.Ilet (r, bs, line)

let create () : state =
  let v = Tgen 0 in
  let builtin (c : string) (ty : string) (n : int) (args : ty list)
      : string * cdecl =
    (c, { ctype = ty; cparams = n; cargs = args })
  in
  { modname = ""; file = ""; line = 0; nvar = 0; tyvars = []; values = [];
    kinds = [];
    cdecls =
      [ builtin "true" "bool" 0 []; builtin "false" "bool" 0 [];
        builtin "()" "unit" 0 []; builtin "[]" "list" 1 [];
        builtin "::" "list" 1 [ v; Tcon ("list", [ v ]) ] ];
    fdecls = []; phrase = false }

let check_module (st : state) (file : string) (modname : string)
    (items : Tree.item list) : Tree.item list =
  st.file <- file;
  st.modname <- modname;
  st.line <- 0;
  List.map (item st) items

(* A phrase of the toplevel, the module modname's items, without the
 * rule of signatures; the type of its value it. *)
let check_phrase (st : state) (modname : string) (items : Tree.item list)
    : Tree.item list * ty =
  st.phrase <- true;
  let items =
    try check_module st modname modname items
    with e -> st.phrase <- false; raise e
  in
  st.phrase <- false;
  (items, List.assoc (modname ^ ".it") st.values)

let show_type (t : ty) : string = show (ref []) t
let values (st : state) : (string * ty) list = st.values

(*****************************************************************************)
(* Interfaces *)
(*****************************************************************************)

(* t with its variables made rigid: each a type of its own, that
 * unifies with nothing else. *)
let rec rigid (t : ty) : ty =
  match repr t with
  | Tvar v -> Tcon ("'" ^ string_of_int v.tid, [])
  | Tcon (n, ts) -> Tcon (n, List.map rigid ts)
  | t -> t

(* The value x that the interface says is a t: the module's type must
 * be at least as general (its instance unifies with t, t's variables
 * rigid). Its name and its type for the next modules, the
 * interface's. *)
let check_val (st : state) (x : string) (t : Tree.ty) (line : int)
    : string * ty =
  st.line <- line;
  st.tyvars <- [];
  let want = of_tree st t in
  let q = st.modname ^ "." ^ x in
  match find q st.values with
  | None -> error st (x ^ " is in the interface, not in the module")
  | Some s ->
      let given = instantiate st s in
      (try unify st given (rigid want)
       with Lexer.Error _ ->
         let names = ref [] in
         let w = show names want in
         error st
           (x ^ " is a " ^ show names (instantiate st s)
            ^ " in the module, a " ^ w ^ " in the interface"));
      (q, generalize want)

(* An abstract type of the interface: its definition, its constructors
 * and its fields hidden from the next modules. *)
let hide_type (st : state) (d : Tree.tydef) : unit =
  match d.tkind with
  | Tree.Abstract ->
      let name = st.modname ^ "." ^ d.tname in
      st.kinds <- (name, Dabstract) :: st.kinds;
      st.cdecls <- List.filter (fun (_, c) -> c.ctype <> name) st.cdecls;
      st.fdecls <- List.filter (fun (_, f) -> f.ftype <> name) st.fdecls
  | _ -> ()

let check_interface (st : state) (file : string) (modname : string)
    (items : Tree.item list) : unit =
  st.file <- file;
  st.modname <- modname;
  let exported =
    List.fold_left
      (fun acc (it : Tree.item) ->
        match it with
        | Tree.Ival (x, t, line) -> check_val st x t line :: acc
        | Tree.Iext (x, _, _) -> (
            let q = modname ^ "." ^ x in
            match find q st.values with
            | Some t -> (q, t) :: acc
            | None -> error st (x ^ " is in the interface, not in the module"))
        | Tree.Itype ds -> List.iter (hide_type st) ds; acc
        | _ -> acc)
      [] items
  in
  let others =
    List.filter (fun (q, _) -> module_of q <> modname) st.values
  in
  st.values <- exported @ others
