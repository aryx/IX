(*s: micro/compiler/Types.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The type checker: Hindley-Milner, as OCaml's without its modules,
 * objects and labels. Every toplevel definition says its type (its
 * parameters' and its result's, language.md), so a toplevel is checked
 * against its signature and is the only one generalized: a local let
 * is monomorphic, as in the corpus.
 *
 * It also rewrites the tree so that Compile needs no types: every
 * global name qualified (map in List is List.map, Some is
 * Stdlib.Some), each field by its record's type (f.contents is
 * Files.contents when f is a Files.t), = < on ints, chars and bools the
 * machine's instruction instead of compare's call, and the annotations
 * removed.
 *
 * The errors are Lexer.Error's, at the line of the toplevel
 * definition.
 *
 * dropped:
 * Against tiny-ml's checker (TinyML's Types): the check that a match
 * covers every case and uses each (Maranget's usefulness), which
 * tiny-ml still does for u-IX's sources on the host; a local let
 * generalized (Remy's levels); a toplevel's type inferred, where here it
 * is written; and the compiled interfaces (.tmi), the loader keeping the
 * tables in memory instead (Load).
 *)

(*****************************************************************************)
(* Types *)
(*****************************************************************************)

(*s: type [[Types.ty]] *)
(* A type: a variable, a constructor applied ("int", "list", "->",
 * "*", "Files.t"), or the i-th parameter of a declaration or of a
 * toplevel's type, which each use replaces by a fresh variable. *)
type ty = Tvar of tvar | Tcon of string * ty list | Tgen of int
and tvar = { mutable tlink : ty option; tid : int }
(*e: type [[Types.ty]] *)

(*s: types [[Types]] declarations *)
(* (the checker asks only whether a type is an alias, to expand, or a
 * record, to find its fields) *)
type kind = Dvariant | Dalias of ty | Drecord

(* A constructor: its type's name and parameters, its arguments. *)
type cdecl = { ctype : string; cparams : int; cargs : ty list }

(* A field: its record's name and parameters, its type, mutable. *)
type fdecl = { ftype : string; fparams : int; fty : ty; fmut : bool }
(*e: types [[Types]] declarations *)

(*s: type [[Types.state]] *)
(* The program's names so far, qualified (List.map, Shape.Circle), and
 * the current toplevel's type variables ('a). *)
type state = {
  mutable modname : string;
  mutable file : string;
  mutable line : int;
  mutable nvar : int;
  mutable tyvars : (string * ty) list;
  values : (string, ty) Hashtbl.t;
  kinds : (string, kind) Hashtbl.t;
  cdecls : (string, cdecl) Hashtbl.t;
  fdecls : (string, fdecl) Hashtbl.t;
  (*s: [[Types.state]] phrases field *)
  mutable phrase : bool;  (* a toplevel's phrase: no signature wanted *)
  (*e: [[Types.state]] phrases field *)
  (* a phrase, or a module loaded after the boot (Load.again): it may not
   * go around the types as the kernel does (resolve) *)
  mutable guarded : bool;
}
(*e: type [[Types.state]] *)

(*s: function [[Types.error]] *)
let error (st : state) (msg : string) : 'a =
  raise (Lexer.Error (st.file, st.line, msg))
(*e: function [[Types.error]] *)

(*s: functions [[Types]] making types *)
let con (n : string) : ty = Tcon (n, [])
let arrow (a : ty) (b : ty) : ty = Tcon ("->", [ a; b ])

let fresh (st : state) : ty =
  st.nvar <- st.nvar + 1;
  Tvar { tlink = None; tid = st.nvar }

let rec fresh_n (st : state) (n : int) : ty list =
  if n = 0 then [] else fresh st :: fresh_n st (n - 1)
(*e: functions [[Types]] making types *)

(*s: function [[Types.unzip]] *)
let unzip (l : ('a * 'b) list) : 'a list * 'b list =
  (List.map fst l, List.map snd l)
(*e: function [[Types.unzip]] *)

(*s: function [[Types.repr]] *)
let rec repr (t : ty) : ty =
  match t with
  | Tvar v -> ( match v.tlink with Some u -> repr u | None -> t)
  | _ -> t
(*e: function [[Types.repr]] *)

(*s: function [[Types.map_vars]] *)
(* t, each of its variables and parameters replaced by f's type. *)
let rec map_vars (f : ty -> ty) (t : ty) : ty =
  match repr t with
  | Tcon (n, ts) -> Tcon (n, List.map (map_vars f) ts)
  | t -> f t
(*e: function [[Types.map_vars]] *)

(*s: function [[Types.once]] *)
(* What make gave for the key k the first time, kept in made. *)
let once (made : (int * 'a) list ref) (k : int) (make : unit -> 'a) : 'a =
  match List.assoc_opt k !made with
  | Some x -> x
  | None ->
      let x = make () in
      made := (k, x) :: !made;
      x
(*e: function [[Types.once]] *)

(*s: function [[Types.show]] *)
(* A type for a message; its variables 'a, 'b in the order they come,
 * names shared by the types of one message. *)
let rec show (names : (int * string) list ref) (t : ty) : string =
  match repr t with
  | Tvar v ->
      once names v.tid (fun () ->
          "'" ^ String.make 1 (Char.chr (97 + List.length !names)))
  | Tgen i -> "'" ^ string_of_int i
  | Tcon ("->", [ a; b ]) ->
      (match repr a with
       | Tcon ("->", _) -> "(" ^ show names a ^ ")"
       | _ -> show names a)
      ^ " -> " ^ show names b
  | Tcon ("*", ts) -> String.concat " * " (List.map (atom names) ts)
  | Tcon (n, []) -> n
  | Tcon (n, [ t ]) -> atom names t ^ " " ^ n
  | Tcon (n, ts) ->
      "(" ^ String.concat ", " (List.map (show names) ts) ^ ") " ^ n
(*e: function [[Types.show]] *)

(*s: function [[Types.atom]] *)
(* t, in parentheses if an arrow or a tuple, as OCaml prints it. *)
and atom (names : (int * string) list ref) (t : ty) : string =
  match repr t with
  | Tcon ("->", _) | Tcon ("*", _) -> "(" ^ show names t ^ ")"
  | _ -> show names t
(*e: function [[Types.atom]] *)

(*s: function [[Types.subst]] *)
(* [subst args t]: t, its parameters replaced by args. *)
let subst (args : ty list) (t : ty) : ty =
  map_vars (fun t -> match t with Tgen i -> List.nth args i | _ -> t) t
(*e: function [[Types.subst]] *)

(*s: functions [[Types]] instantiate and generalize *)
let instantiate (st : state) (t : ty) : ty =
  let vars = ref [] in
  map_vars
    (fun t ->
      match t with Tgen i -> once vars i (fun () -> fresh st) | _ -> t)
    t

(* A toplevel's type: its variables become parameters. *)
let generalize (t : ty) : ty =
  let vars = ref [] in
  map_vars
    (fun t ->
      match t with
      | Tvar v -> once vars v.tid (fun () -> Tgen (List.length !vars))
      | _ -> t)
    t
(*e: functions [[Types]] instantiate and generalize *)

(*****************************************************************************)
(* Unification *)
(*****************************************************************************)

(*s: function [[Types.expand]] *)
(* An abbreviation's type, one step. *)
let expand (st : state) (t : ty) : ty option =
  match t with
  | Tcon (n, args) -> (
      match Hashtbl.find_opt st.kinds n with
      | Some (Dalias body) -> Some (subst args body)
      | _ -> None)
  | _ -> None
(*e: function [[Types.expand]] *)

(*s: function [[Types.occurs]] *)
let rec occurs (v : tvar) (t : ty) : bool =
  match repr t with
  | Tvar w -> w == v
  | Tcon (_, ts) -> List.exists (occurs v) ts
  | Tgen _ -> false
(*e: function [[Types.occurs]] *)

(*s: functions [[Types]] unify and bind *)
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
(*e: functions [[Types]] unify and bind *)

(*s: function [[Types.head]] *)
(* [head st t]: t with its abbreviations expanded, at its head. *)
let rec head (st : state) (t : ty) : ty =
  match expand st (repr t) with Some t -> head st t | None -> repr t
(*e: function [[Types.head]] *)

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

(*s: functions [[Types]] parts of a name *)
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
(*e: functions [[Types]] parts of a name *)

(*s: function [[Types.resolve]] *)
(* A name as written to its qualified name: itself if it is qualified;
 * else the module's own, Stdlib's, a built-in; a constructor or a field
 * (any) of another module, unqualified, if one module only has it, as
 * OCaml finds it by the type. A name that ends in _ is its module's own,
 * which makes a capability one (Cap); but Stdlib's, such as magic_, are
 * for who knows: the library and the kernel. Who is guarded names
 * neither those nor Mem, the memory by address (but its readings of
 * the machine's state, which the page Machine.md shows), nor declares
 * an external (item): else a phrase could make a capability of an int,
 * (magic_ 0 : Cap.disk), or poke Cap's word that says it gave them. *)
let rec resolve (st : state) (l : (string, 'a) Hashtbl.t) (name : string)
    (what : string) (any : bool) : string * 'a =
  let suffix = "." ^ name in
  let tried =
    if qualified name then [ name ]
    else [ st.modname ^ suffix; "Stdlib" ^ suffix; name ]
  in
  let q, x =
    match first_in l tried with
    | Some found -> found
    | None -> (
        match if any && not (qualified name) then of_others l name else [] with
        | [ x ] -> x
        | [] -> error st ("unbound " ^ what ^ " " ^ name)
        | _ ->
            error st
              ("the " ^ what ^ " " ^ name
               ^ " is of several modules: say which"))
  in
  let own = q.[String.length q - 1] = '_' and m = module_of q in
  (match () with
   | _ when own && not (List.mem m [ st.modname; "Stdlib" ]) ->
       error st (q ^ " is its module's own")
   | _ when st.guarded && own && m = "Stdlib" ->
       error st (q ^ " is the kernel's")
   | _ when st.guarded && m = "Mem"
            && not (List.mem q [ "Mem.size"; "Mem.hp"; "Mem.limit" ]) ->
       error st (q ^ " is the kernel's")
   | _ -> ());
  (q, x)
(*e: function [[Types.resolve]] *)

(*s: functions [[Types]] searching a name *)
(* [first_in l names]: the first of names that l has, with what l has
 * for it. *)
and first_in (l : (string, 'a) Hashtbl.t) (names : string list)
    : (string * 'a) option =
  match names with
  | [] -> None
  | n :: rest -> (
      match Hashtbl.find_opt l n with
      | Some x -> Some (n, x)
      | None -> first_in l rest)

(* [of_others l name]: the names of l of any module whose base is name,
 * with what l has for them. *)
and of_others (l : (string, 'a) Hashtbl.t) (name : string)
    : (string * 'a) list =
  Hashtbl.fold
    (fun (n : string) (x : 'a) (acc : (string * 'a) list) ->
      if base n = name && qualified n then (n, x) :: acc else acc)
    l []
(*e: functions [[Types]] searching a name *)

(*s: constants [[Types]] built-in types *)
let builtins : (string * int) list =
  [ ("int", 0); ("char", 0); ("string", 0); ("bytes", 0); ("bool", 0);
    ("unit", 0); ("exn", 0); ("list", 1); ("array", 1) ]
(*e: constants [[Types]] built-in types *)

(*s: function [[Types.type_name]] *)
let type_name (st : state) (n : string) : string =
  if List.mem_assoc n builtins then n
  else fst (resolve st st.kinds n "type" false)
(*e: function [[Types.type_name]] *)

(*s: function [[Types.of_tree]] *)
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
(*e: function [[Types.of_tree]] *)

(*s: constants [[Types]] basic types *)
let int_t : ty = con "int"
let bool_t : ty = con "bool"
let unit_t : ty = con "unit"
(*e: constants [[Types]] basic types *)

(*****************************************************************************)
(* Constructors and fields *)
(*****************************************************************************)

(*s: function [[Types.constr]] *)
(* The constructor c applied: its qualified name, its arguments' types,
 * its result's type. *)
let constr (st : state) (c : string) : string * ty list * ty =
  let q, d = resolve st st.cdecls c "constructor" true in
  let params = fresh_n st d.cparams in
  (q, List.map (subst params) d.cargs, Tcon (d.ctype, params))
(*e: function [[Types.constr]] *)

(*s: function [[Types.field]] *)
(* The field f of a record of type t: its qualified name, its
 * declaration, the record's type parameters. *)
let field (st : state) (t : ty) (f : string) : string * fdecl * ty list =
  match head st t with
  | Tcon (n, args) when Hashtbl.find_opt st.kinds n = Some Drecord -> (
      let q = module_of n ^ "." ^ base f in
      match Hashtbl.find_opt st.fdecls q with
      | Some d when d.ftype = n -> (q, d, args)
      | _ -> error st ("the type " ^ n ^ " has no field " ^ f))
  | _ ->
      let q, d = resolve st st.fdecls f "field" true in
      let params = fresh_n st d.fparams in
      unify st t (Tcon (d.ftype, params));
      (q, d, params)
(*e: function [[Types.field]] *)

(*s: function [[Types.args_for]] *)
(* A constructor's arguments, as many as its declaration's: C (a, b)
 * of a C of one argument is C of the tuple. *)
let args_for (st : state) (c : string) (n : int) (args : 'a list)
    (tuple : 'a list -> 'a) : 'a list =
  let args = if n = 1 && List.length args > 1 then [ tuple args ] else args in
  if List.length args <> n then
    error st
      ("the constructor " ^ c ^ " wants " ^ string_of_int n ^ " arguments");
  args
(*e: function [[Types.args_for]] *)

(*****************************************************************************)
(* Patterns *)
(*****************************************************************************)

(*s: function [[Types.pat]] *)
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
  | Tree.Por (a, b) ->
      let a, ba = pat st a t in
      let b, bb = pat st b t in
      if ba @ bb <> [] then error st "an or-pattern with variables";
      (Tree.Por (a, b), [])
  | Tree.Ptyped (p, ty) ->
      unify st t (of_tree st ty);
      pat st p t
(*e: function [[Types.pat]] *)

(*s: function [[Types.pats]] *)
and pats (st : state) (ps : Tree.pat list) (ts : ty list)
    : Tree.pat list * (string * ty) list =
  match (ps, ts) with
  | p :: ps, t :: ts ->
      let p, b = pat st p t in
      let ps, bs = pats st ps ts in
      (p :: ps, b @ bs)
  | _ -> ([], [])
(*e: function [[Types.pats]] *)

(*****************************************************************************)
(* Expressions *)
(*****************************************************************************)

(*s: constant [[Types.int_ops]] *)
(* The comparisons that are an instruction on ints, chars and bools. *)
let int_ops : (string * string) list =
  [ ("Stdlib.=", "Stdlib.=="); ("Stdlib.<>", "Stdlib.!=");
    ("Stdlib.<", "Stdlib.lt_"); ("Stdlib.>", "Stdlib.gt_");
    ("Stdlib.<=", "Stdlib.le_"); ("Stdlib.>=", "Stdlib.ge_") ]
(*e: constant [[Types.int_ops]] *)

(*s: function [[Types.is_word]] *)
let is_word (st : state) (t : ty) : bool =
  match head st t with
  | Tcon ("int", []) | Tcon ("char", []) | Tcon ("bool", []) -> true
  | _ -> false
(*e: function [[Types.is_word]] *)

(*s: function [[Types.capability]] *)
(* The capability a phrase gives for t from its env, the toplevel's
 * (Toplevel): the record, or one of its fields. *)
let capability (st : state) (t : ty) : Tree.expr option =
  match head st t with
  | Tcon ("Cap.t", []) -> Some (Tree.Var "env")
  | Tcon (n, []) when List.mem n [ "Cap.disk"; "Cap.read"; "Cap.screen";
                     "Cap.input"; "Cap.net"; "Cap.clock"; "Cap.audio" ] ->
      Some (Tree.Field (Tree.Var "env", base n))
  | _ -> None
(*e: function [[Types.capability]] *)

(*s: function [[Types.expr]] *)
(* e's type, and e with its global names qualified; env: the locals. *)
let rec expr (st : state) (env : (string * ty) list) (e : Tree.expr)
    : ty * Tree.expr =
  match e with
  (*s: [[Types.expr()]] cases, constants and names *)
  | Tree.Int _ -> (int_t, e)
  | Tree.Char _ -> (con "char", e)
  | Tree.String _ -> (con "string", e)
  | Tree.Var x -> var st env x true
  (*e: [[Types.expr()]] cases, constants and names *)
  (*s: [[Types.expr()]] cases, constructors *)
  | Tree.Constr (c, es) ->
      let q, targs, tres = constr st c in
      let es = args_for st c (List.length targs) es (fun es -> Tree.Tuple es) in
      (tres, Tree.Constr (q, List.map2 (check st env) es targs))
  (*e: [[Types.expr()]] cases, constructors *)
  (*s: [[Types.expr()]] cases, applications *)
  | Tree.Apply (f, args) ->
      let tf, f =
        match (f, args) with
        (*s: [[Types.expr()]] case of a command *)
        | Tree.Var x, a :: _ when st.phrase ->
            (* a capability given already: none added *)
            var st env x (capability st (fst (expr st env a)) = None)
        (*e: [[Types.expr()]] case of a command *)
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
  (*e: [[Types.expr()]] cases, applications *)
  (*s: [[Types.expr()]] cases, functions and definitions *)
  | Tree.Fun (x, ann, body) ->
      let tx = match ann with Some t -> of_tree st t | None -> fresh st in
      let tb, body = expr st ((x, tx) :: env) body in
      (arrow tx tb, Tree.Fun (x, ann, body))
  | Tree.Let (bs, body) ->
      let bs = List.map (fun (x, e) -> (x, expr st env e)) bs in
      let env = List.map (fun (x, (t, _)) -> (x, t)) bs @ env in
      let t, body = expr st env body in
      (t, Tree.Let (List.map (fun (x, (_, e)) -> (x, e)) bs, body))
  | Tree.Letrec (f, e, body) ->
      let tf = fresh st in
      let env = (f, tf) :: env in
      let e = check st env e tf in
      let t, body = expr st env body in
      (t, Tree.Letrec (f, e, body))
  (*e: [[Types.expr()]] cases, functions and definitions *)
  (*s: [[Types.expr()]] cases, match and try *)
  | Tree.Match (e, cs, ln) ->
      let te, e = expr st env e in
      let r = fresh st in
      (r, Tree.Match (e, cases st env cs te r, ln))
  | Tree.Try (e, cs, ln) ->
      let t, e = expr st env e in
      (t, Tree.Try (e, cases st env cs (con "exn") t, ln))
  (*e: [[Types.expr()]] cases, match and try *)
  (*s: [[Types.expr()]] cases, conditional and sequence *)
  | Tree.If (c, a, b) ->
      let c = check st env c bool_t in
      let t, a = expr st env a in
      (t, Tree.If (c, a, check st env b t))
  | Tree.Seq (a, b) ->
      let _, a = expr st env a in
      let t, b = expr st env b in
      (t, Tree.Seq (a, b))
  (*e: [[Types.expr()]] cases, conditional and sequence *)
  (*s: [[Types.expr()]] cases, tuples and records *)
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
  (*e: [[Types.expr()]] cases, tuples and records *)
  (*s: [[Types.expr()]] cases, loops *)
  | Tree.While (c, body) ->
      let c = check st env c bool_t in
      let _, body = expr st env body in
      (unit_t, Tree.While (c, body))
  | Tree.For (i, a, b, body) ->
      let a = check st env a int_t and b = check st env b int_t in
      let _, body = expr st ((i, int_t) :: env) body in
      (unit_t, Tree.For (i, a, b, body))
  (*e: [[Types.expr()]] cases, loops *)
  (*s: [[Types.expr()]] cases, annotations *)
  | Tree.Annot (e, ann) ->
      let t = of_tree st ann in
      (t, check st env e t)
  (*e: [[Types.expr()]] cases, annotations *)
(*e: function [[Types.expr]] *)

(*s: function [[Types.var]] *)
(* The name x: a local, or a global qualified. *)
and var (st : state) (env : (string * ty) list) (x : string) (give : bool)
    : ty * Tree.expr =
  match List.assoc_opt x env with
  | Some t -> (t, Tree.Var x)
  | None -> (
      let q, t = resolve st st.values x "value" false in
      let t = instantiate st t in
      match head st t with
      (*s: [[Types.var()]] case of a command *)
      (* In a phrase, a global whose first parameter is a capability is
       * given it when give, so that a command is written as Oberon's,
       * Edit.save for Edit.save env.disk, Files.list for Files.list
       * env.read. *)
      | Tcon ("->", [ a; r ]) when give && st.phrase -> (
          match capability st a with
          | Some c -> (r, Tree.Apply (Tree.Var q, [ snd (expr st env c) ]))
          | None -> (t, Tree.Var q))
      (*e: [[Types.var()]] case of a command *)
      | _ -> (t, Tree.Var q))
(*e: function [[Types.var]] *)

(*s: function [[Types.check]] *)
and check (st : state) (env : (string * ty) list) (e : Tree.expr) (t : ty)
    : Tree.expr =
  let te, e = expr st env e in
  unify st te t;
  e
(*e: function [[Types.check]] *)

(*s: function [[Types.fields]] *)
and fields (st : state) (env : (string * ty) list) (t : ty)
    (fs : (string * Tree.expr) list) : (string * Tree.expr) list =
  List.map
    (fun (f, e) ->
      let q, d, args = field st t f in
      (q, check st env e (subst args d.fty)))
    fs
(*e: function [[Types.fields]] *)

(*s: function [[Types.cases]] *)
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
      ({ cpat = p; cguard = g; cbody = body } : Tree.case))
    cs
(*e: function [[Types.cases]] *)

(*****************************************************************************)
(* Toplevel *)
(*****************************************************************************)

(*s: function [[Types.signed]] *)
(* Whether e says its type: a signature on every toplevel definition
 * (language.md), each parameter's and the result's. *)
let rec signed (e : Tree.expr) : bool =
  match e with
  | Tree.Annot _ -> true
  | Tree.Fun (_, Some _, body) -> signed body
  | Tree.Match (Tree.Var _, [ c ], _) -> signed c.cbody (* a pattern *)
  | _ -> false
(*e: function [[Types.signed]] *)

(*s: function [[Types.check_general]] *)
(* Each 'a of a signature must still be any type, when the definition is
 * checked: a variable, and not another one's. *)
let rec check_general (st : state) (vars : (string * ty) list) : unit =
  match vars with
  | [] -> ()
  | (a, t) :: rest -> (
      match repr t with
      | Tvar _ when not (List.exists (fun (_, u) -> repr u == repr t) rest) ->
          check_general st rest
      | t -> error st ("the signature's '" ^ a ^ " is a " ^ show (ref []) t))
(*e: function [[Types.check_general]] *)

(*s: function [[Types.has_var]] *)
let rec has_var (t : ty) : bool =
  match repr t with
  | Tvar _ -> true
  | Tcon (_, ts) -> List.exists has_var ts
  | Tgen _ -> false
(*e: function [[Types.has_var]] *)

(*s: function [[Types.is_value]] *)
(* Whether e is a value as written, a function or a constant, which
 * computes nothing and so makes no ref. *)
let rec is_value (e : Tree.expr) : bool =
  match e with
  | Tree.Int _ | Tree.Char _ | Tree.String _ | Tree.Var _ | Tree.Fun _ -> true
  | Tree.Constr (_, es) -> List.for_all is_value es
  | Tree.Tuple es -> List.for_all is_value es
  | Tree.Annot (e, _) -> is_value e
  | _ -> false
(*e: function [[Types.is_value]] *)

(*s: function [[Types.check_value]] *)
(* OCaml's value restriction: only a value as written is of any type.
 * let r : 'a list ref = ref [] is one ref for all its uses, which could
 * be given ints and read as strings. *)
let check_value (st : state) (x : string) (e : Tree.expr) (t : ty) : unit =
  if has_var t && not (is_value e) then
    error st
      ("the toplevel " ^ x ^ " is computed: its type " ^ show (ref []) t
       ^ " cannot have a variable")
(*e: function [[Types.check_value]] *)

(*s: function [[Types.define]] *)
let define (st : state) (x : string) (t : ty) : unit =
  Hashtbl.replace st.values (st.modname ^ "." ^ x) t
(*e: function [[Types.define]] *)

(*s: function [[Types.declare]] *)
let declare (st : state) (ds : Tree.tydef list) : unit =
  (* the names first, for the types that refer to each other *)
  List.iter (fun (d : Tree.tydef) ->
      Hashtbl.replace st.kinds (st.modname ^ "." ^ d.tname) Dvariant) ds;
  List.iter
    (fun (d : Tree.tydef) ->
      let name = st.modname ^ "." ^ d.tname in
      let n = List.length d.tparams in
      st.tyvars <- List.mapi (fun i a -> (a, Tgen i)) d.tparams;
      let kind =
        match d.tkind with
        | Tree.Alias t -> Dalias (of_tree st t)
        | Tree.Variant cs ->
            List.iter
              (fun (c, args) ->
                let args = List.map (of_tree st) args in
                let cd = { ctype = name; cparams = n; cargs = args } in
                Hashtbl.replace st.cdecls (st.modname ^ "." ^ c) cd)
              cs;
            Dvariant
        | Tree.Recordty fs ->
            List.iter
              (fun (f, m, t) ->
                let t = of_tree st t in
                let fd = { ftype = name; fparams = n; fty = t; fmut = m } in
                Hashtbl.replace st.fdecls (st.modname ^ "." ^ f) fd)
              fs;
            Drecord
      in
      Hashtbl.replace st.kinds name kind)
    ds
(*e: function [[Types.declare]] *)

(*s: function [[Types.item]] *)
let item (st : state) (it : Tree.item) : Tree.item =
  st.tyvars <- [];
  match it with
  | Tree.Itype ds -> declare st ds; it
  | Tree.Iexn (c, args) ->
      let args = List.map (of_tree st) args in
      let cd = { ctype = "exn"; cparams = 0; cargs = args } in
      Hashtbl.replace st.cdecls (st.modname ^ "." ^ c) cd;
      it
  | Tree.Iext _ when st.guarded -> error st "an external is the kernel's"
  | Tree.Iext (x, t, _) -> define st x (generalize (of_tree st t)); it
  | Tree.Ilet (r, bs, line) ->
      st.line <- line;
      List.iter
        (fun (x, e) ->
          if x <> "_" && not (signed e)
             (*s: [[Types.item()]] but not in a phrase *)
             && not st.phrase
             (*e: [[Types.item()]] but not in a phrase *)
          then
            error st
              ("the toplevel " ^ x
               ^ " wants its signature: annotate its parameters"
               ^ " and its result"))
        bs;
      let ts = List.map (fun _ -> fresh st) bs in
      if r then List.iter2 (define st) (List.map fst bs) ts;
      let bs = List.map2 (fun (x, e) t -> (x, check st [] e t)) bs ts in
      check_general st st.tyvars;
      List.iter2
        (fun (x, e) t ->
          if x <> "_" then (check_value st x e t; define st x (generalize t)))
        bs ts;
      Tree.Ilet (r, bs, line)
(*e: function [[Types.item]] *)

(*s: constant [[Types.builtin_constrs]] *)
(* The constructors of the built-in types: bool's, unit's, list's. *)
let builtin_constrs : (string * cdecl) list =
  [ ("true", { ctype = "bool"; cparams = 0; cargs = [] });
    ("false", { ctype = "bool"; cparams = 0; cargs = [] });
    ("()", { ctype = "unit"; cparams = 0; cargs = [] });
    ("[]", { ctype = "list"; cparams = 1; cargs = [] });
    ("::", { ctype = "list"; cparams = 1;
             cargs = [ Tgen 0; Tcon ("list", [ Tgen 0 ]) ] }) ]
(*e: constant [[Types.builtin_constrs]] *)

(*s: function [[Types.create]] *)
let create () : state =
  let cdecls = Hashtbl.create 1024 in
  builtin_constrs |> List.iter (fun (c, d) -> Hashtbl.replace cdecls c d);
  {
    modname = ""; file = ""; line = 0; nvar = 0; tyvars = [];
    values = Hashtbl.create 4096; kinds = Hashtbl.create 1024; cdecls;
    fdecls = Hashtbl.create 1024; guarded = false;
    (*s: [[Types.create()]] phrases *)
    phrase = false;
    (*e: [[Types.create()]] phrases *)
  }
(*e: function [[Types.create]] *)

(*s: function [[Types.check_module]] *)
(* [check_module st file modname items]: the items with their names
 * qualified. *)
let check_module (st : state) (file : string) (modname : string)
    (items : Tree.item list) : Tree.item list =
  st.file <- file;
  st.modname <- modname;
  st.line <- 0;
  List.map (item st) items
(*e: function [[Types.check_module]] *)

(*****************************************************************************)
(* A module loaded again *)
(*****************************************************************************)

(*s: functions [[Types]] a module loaded again *)
(* A copy of the table l, without the names of the module m. *)
let drop (m : string) (l : (string, 'a) Hashtbl.t) : (string, 'a) Hashtbl.t =
  let kept = Hashtbl.create 4096 in
  Hashtbl.fold
    (fun (n : string) (x : 'a) (() : unit) ->
      if module_of n <> m then Hashtbl.replace kept n x)
    l ();
  kept

(* A state apart from st, which stays as it is, without the module m. *)
let without (st : state) (m : string) : state =
  { st with values = drop m st.values; kinds = drop m st.kinds;
    cdecls = drop m st.cdecls; fdecls = drop m st.fdecls }

(* A module but m with a name in l that uses says uses m's types, or
 * found. *)
let user_in (m : string) (l : (string, 'a) Hashtbl.t) (uses : 'a -> bool)
    (found : string) : string =
  Hashtbl.fold
    (fun (n : string) (x : 'a) (found : string) ->
      if module_of n <> m && uses x then module_of n else found)
    l found

(* [uses m t]: whether t is made of one of m's types. *)
let rec uses (m : string) (t : ty) : bool =
  match repr t with
  | Tcon (n, ts) -> module_of n = m || List.exists (uses m) ts
  | _ -> false

(* A module whose types are made of m's, "" if none. If m came back with
 * its types changed, that module would still give values of the old
 * ones, taken for the new. *)
let user (st : state) (m : string) : string =
  let alias (k : kind) : bool =
    match k with Dalias t -> uses m t | _ -> false
  in
  user_in m st.values (uses m)
    (user_in m st.kinds alias
       (user_in m st.cdecls (fun (d : cdecl) -> List.exists (uses m) d.cargs)
          (user_in m st.fdecls (fun (d : fdecl) -> uses m d.fty) "")))
(*e: functions [[Types]] a module loaded again *)

(*****************************************************************************)
(* The toplevel's phrases *)
(*****************************************************************************)

(*s: function [[Types.check_phrase]] *)
(* A phrase of the toplevel, the module modname's items, without the
 * rule of signatures; the type of its value it, a name which no other
 * phrase can use. *)
let check_phrase (st : state) (modname : string) (items : Tree.item list)
    : Tree.item list * ty =
  st.phrase <- true;
  st.guarded <- true;
  let items =
    try check_module st modname modname items
    with e -> st.phrase <- false; raise e
  in
  st.phrase <- false;
  let t = Hashtbl.find st.values (modname ^ ".it") in
  Hashtbl.remove st.values (modname ^ ".it");
  (items, t)
(*e: function [[Types.check_phrase]] *)

(*s: functions [[Types]] for the toplevel *)
let show_type (t : ty) : string = show (ref []) t

(* The values checked so far, each by its qualified name ("Utils.ls"),
 * in no order (Toplevel.names sorts them). *)
let values (st : state) : (string * ty) list =
  Hashtbl.fold
    (fun (x : string) (t : ty) (acc : (string * ty) list) -> (x, t) :: acc)
    st.values []
(*e: functions [[Types]] for the toplevel *)
(*e: micro/compiler/Types.ml *)
