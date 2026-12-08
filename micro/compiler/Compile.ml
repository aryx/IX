(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Compile.mli
 *)

(*****************************************************************************)
(* What is emitted *)
(*****************************************************************************)

type operand = Num of int | Lab of string

type item =
  | Label of string
  | Ins of Opcode.t * operand
  | Word of operand

(* What a global name is: a slot (its label), or a primitive of the
 * machine (its name, its arity). *)
type value = Gslot of string | Gprim of string * int

(* A constructor: its tag (its rank among the constant ones, or among
 * those with arguments), its arity; for an exception, the label of its
 * identity and, if it has no argument, of its value (a static block). *)
type cinfo = { ctag : int; carity : int; cexn : string; cvalue : string }

(* A record's field: its index, the record's size. *)
type finfo = { findex : int; fsize : int }

type state = {
  mutable modname : string;
  mutable file : string;
  mutable code : item list;  (* the current function's, reversed *)
  mutable funs : item list;  (* the functions done, reversed *)
  mutable data : item list;  (* reversed *)
  mutable nlabel : int;
  mutable values : (string * value) list;
  mutable constrs : (string * cinfo) list;
  mutable fields : (string * finfo) list;
}

(* A local name: a slot of the frame, the argument, a free variable (its
 * field in the closure), or the function itself. *)
type var = Vlocal of int | Varg | Venv of int | Vself

(* The names in scope, and how many words the frame has pushed. Until
 * micro-ml has types, rtypes says for a parameter annotated by a record
 * type its module, the one whose fields r.f means (Texts.t and Files.t
 * both have contents). *)
type env = {
  vars : (string * var) list;
  depth : int;
  rtypes : (string * string) list;
}

exception Error of string * string

let error (st : state) (msg : string) : 'a = raise (Error (st.file, msg))

let emit (st : state) (op : Opcode.t) (x : int) : unit =
  st.code <- Ins (op, Num x) :: st.code

let emit_lab (st : state) (op : Opcode.t) (l : string) : unit =
  st.code <- Ins (op, Lab l) :: st.code

let label (st : state) (l : string) : unit = st.code <- Label l :: st.code

let new_label (st : state) : string =
  st.nlabel <- st.nlabel + 1;
  "L" ^ string_of_int st.nlabel

let int_word (n : int) : int = (2 * n) + 1
let unit_word : int = 1

let push (env : env) : env = { env with depth = env.depth + 1 }
let pushn (env : env) (n : int) : env = { env with depth = env.depth + n }

(*****************************************************************************)
(* Data *)
(*****************************************************************************)

let header (size : int) (tag : int) : int = (size * 1024) + tag

(* A static block: its header, then its words; its label the first's. *)
let block (st : state) (tag : int) (words : operand list) : string =
  let l = new_label st in
  st.data <- Label l :: Word (Num (header (List.length words) tag)) :: st.data;
  List.iter (fun w -> st.data <- Word w :: st.data) words;
  l

let string_words (s : string) : operand list =
  let n = String.length s in
  let byte (i : int) : int = if i < n then Char.code s.[i] else 0 in
  let rec words (i : int) : operand list =
    if i >= n then []
    else
      Num (byte i + (byte (i + 1) * 256) + (byte (i + 2) * 65536)
           + (byte (i + 3) * 16777216))
      :: words (i + 4)
  in
  Num (int_word n) :: words 0

let string_block (st : state) (s : string) : string =
  block st 252 (string_words s)

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

let qualified (name : string) : bool = String.contains name '.'

let rec find_suffix (suffix : string) (l : (string * 'a) list) : 'a list =
  match l with
  | [] -> []
  | (n, x) :: rest ->
      let k = String.length n - String.length suffix in
      let others = find_suffix suffix rest in
      if k > 0 && n.[k - 1] = '.'
         && String.sub n k (String.length suffix) = suffix
      then x :: others
      else others

(* A global name: as written if qualified, else the module's own, else
 * Stdlib's; a field or a constructor of another module, unqualified,
 * if one module only has it. *)
let lookup (st : state) (l : (string * 'a) list) (name : string) (what : string)
    : 'a =
  if qualified name then
    try List.assoc name l
    with Not_found -> error st ("unbound " ^ what ^ " " ^ name)
  else
    try List.assoc (st.modname ^ "." ^ name) l
    with Not_found -> (
      try List.assoc ("Stdlib." ^ name) l
      with Not_found -> (
        match find_suffix name l with
        | [ x ] -> x
        | [] -> error st ("unbound " ^ what ^ " " ^ name)
        | _ ->
            error st
              ("the " ^ what ^ " " ^ name ^ " of several modules: say which")))

let constr (st : state) (c : string) : cinfo =
  match c with
  | "false" | "()" | "[]" -> { ctag = 0; carity = 0; cexn = ""; cvalue = "" }
  | "true" -> { ctag = 1; carity = 0; cexn = ""; cvalue = "" }
  | "::" -> { ctag = 0; carity = 2; cexn = ""; cvalue = "" }
  | _ -> lookup st st.constrs c "constructor"

(*****************************************************************************)
(* Free variables *)
(*****************************************************************************)

let rec pat_vars (p : Tree.pat) : string list =
  match p with
  | Tree.Pvar x -> [ x ]
  | Tree.Pconstr (_, ps) -> List.concat (List.map pat_vars ps)
  | Tree.Ptuple ps -> List.concat (List.map pat_vars ps)
  | Tree.Precord fs -> List.concat (List.map (fun (_, p) -> pat_vars p) fs)
  | Tree.Ptyped (p, _) -> pat_vars p
  | Tree.Por _ | Tree.Pany | Tree.Pint _ | Tree.Pchar _ | Tree.Pstring _ -> []

(* The names e uses that bound does not bind, each once, unqualified
 * ones only (a qualified name is a global). *)
let rec free (bound : string list) (e : Tree.expr) (acc : string list)
    : string list =
  match e with
  | Tree.Int _ | Tree.Char _ | Tree.String _ -> acc
  | Tree.Var x ->
      if qualified x || List.mem x bound || List.mem x acc then acc
      else x :: acc
  | Tree.Constr (_, es) -> free_list bound es acc
  | Tree.Tuple es -> free_list bound es acc
  | Tree.Apply (f, es) -> free_list bound (f :: es) acc
  | Tree.Fun (x, _, b) -> free (x :: bound) b acc
  | Tree.Let (r, bs, b) ->
      let names = List.map fst bs in
      let inner = names @ bound in
      let acc = free_list (if r then inner else bound) (List.map snd bs) acc in
      free inner b acc
  | Tree.Match (e, cs, _) -> free_cases bound cs (free bound e acc)
  | Tree.Try (e, cs, _) -> free_cases bound cs (free bound e acc)
  | Tree.If (a, b, c) -> free_list bound [ a; b; c ] acc
  | Tree.Seq (a, b) -> free_list bound [ a; b ] acc
  | Tree.While (a, b) -> free_list bound [ a; b ] acc
  | Tree.Record fs -> free_list bound (List.map snd fs) acc
  | Tree.With (r, fs) -> free_list bound (r :: List.map snd fs) acc
  | Tree.Field (r, _) -> free bound r acc
  | Tree.Annot (r, _) -> free bound r acc
  | Tree.Setfield (r, _, v) -> free_list bound [ r; v ] acc
  | Tree.For (i, a, _, b, body) ->
      free (i :: bound) body (free_list bound [ a; b ] acc)

and free_list (bound : string list) (es : Tree.expr list) (acc : string list)
    : string list =
  List.fold_left (fun acc e -> free bound e acc) acc es

and free_cases (bound : string list) (cs : Tree.case list) (acc : string list)
    : string list =
  List.fold_left
    (fun acc (c : Tree.case) ->
      let bound = pat_vars c.cpat @ bound in
      let acc = match c.cguard with Some g -> free bound g acc | None -> acc in
      free bound c.cbody acc)
    acc cs

(*****************************************************************************)
(* Patterns *)
(*****************************************************************************)

(* Where a part of the value matched is: a slot, then fields. *)
type access = { aslot : int; apath : int list }

let load (st : state) (a : access) : unit =
  emit st Opcode.Local a.aslot;
  List.iter (fun i -> emit st Opcode.Field i) a.apath

let sub (a : access) (i : int) : access = { a with apath = a.apath @ [ i ] }

let field_of (st : state) (f : string) : finfo = lookup st st.fields f "field"

(* A constructor's patterns as many as its arguments: C (a, b) where C
 * has one argument, a tuple, is C of that tuple. *)
let pat_args (ci : cinfo) (ps : Tree.pat list) : Tree.pat list =
  if ci.carity = 1 && List.length ps > 1 then [ Tree.Ptuple ps ] else ps

(* The code that goes to fail unless the value at a matches p; it binds
 * nothing (bindings: below). *)
let rec test (st : state) (p : Tree.pat) (a : access) (fail : string) : unit =
  match p with
  | Tree.Pany | Tree.Pvar _ -> ()
  | Tree.Ptyped (p, _) -> test st p a fail
  | Tree.Pint n -> compare_to st a (int_word n) fail
  | Tree.Pchar n -> compare_to st a (int_word n) fail
  | Tree.Pstring s ->
      emit_lab st Opcode.Const (string_block st s);
      load st a;
      emit_lab st Opcode.Global (global_slot st "Stdlib.=");
      emit st Opcode.Call 0;
      emit st Opcode.Call 0;
      emit_lab st Opcode.Jumpf fail
  | Tree.Pconstr (c, ps) ->
      let ci = constr st c in
      if ci.cexn <> "" then begin
        load st a;
        emit st Opcode.Field 0;
        emit_lab st Opcode.Const ci.cexn;
        emit st Opcode.Eq 0;
        emit_lab st Opcode.Jumpf fail;
        test_args st ci ps a 1 fail
      end
      else if ci.carity = 0 then compare_to st a (int_word ci.ctag) fail
      else begin
        load st a;
        emit st Opcode.Isint 0;
        emit_lab st Opcode.Jumpt fail;
        load st a;
        emit st Opcode.Tag 0;
        emit st Opcode.Const (int_word ci.ctag);
        emit st Opcode.Eq 0;
        emit_lab st Opcode.Jumpf fail;
        test_args st ci ps a 0 fail
      end
  | Tree.Ptuple ps -> List.iteri (fun i p -> test st p (sub a i) fail) ps
  | Tree.Precord fs ->
      List.iter (fun (f, p) -> test st p (sub a (field_of st f).findex) fail) fs
  | Tree.Por (p1, p2) ->
      if pat_vars p <> [] then error st "an or-pattern with variables";
      let alt = new_label st and ok = new_label st in
      test st p1 a alt;
      emit_lab st Opcode.Jump ok;
      label st alt;
      test st p2 a fail;
      label st ok

and compare_to (st : state) (a : access) (w : int) (fail : string) : unit =
  load st a;
  emit st Opcode.Const w;
  emit st Opcode.Eq 0;
  emit_lab st Opcode.Jumpf fail

and test_args (st : state) (ci : cinfo) (ps : Tree.pat list) (a : access)
    (first : int) (fail : string) : unit =
  List.iteri (fun i p -> test st p (sub a (first + i)) fail) (pat_args ci ps)

and global_slot (st : state) (name : string) : string =
  match lookup st st.values name "value" with
  | Gslot l -> l
  | Gprim _ -> error st (name ^ " is a primitive")

(* The names p binds, each with where its value is. *)
let rec bindings (st : state) (p : Tree.pat) (a : access)
    : (string * access) list =
  match p with
  | Tree.Pvar x -> [ (x, a) ]
  | Tree.Ptyped (p, _) -> bindings st p a
  | Tree.Pconstr (c, ps) ->
      let ci = constr st c in
      let first = if ci.cexn <> "" then 1 else 0 in
      List.concat
        (List.mapi
           (fun i p -> bindings st p (sub a (first + i))) (pat_args ci ps))
  | Tree.Ptuple ps ->
      List.concat (List.mapi (fun i p -> bindings st p (sub a i)) ps)
  | Tree.Precord fs ->
      List.concat
        (List.map
           (fun (f, p) -> bindings st p (sub a (field_of st f).findex)) fs)
  | Tree.Por _ | Tree.Pany | Tree.Pint _ | Tree.Pchar _ | Tree.Pstring _ -> []

(*****************************************************************************)
(* The primitives *)
(*****************************************************************************)

(* The instructions of a primitive, its arguments pushed, the first
 * deepest; the result left on the stack. *)
let prim (st : state) (p : string) : unit =
  let i (op : Opcode.t) : unit = emit st op 0 in
  match p with
  | "add" -> i Opcode.Add
  | "sub" -> i Opcode.Sub
  | "mul" -> i Opcode.Mul
  | "div" -> i Opcode.Div
  | "mod" -> i Opcode.Mod
  | "neg" -> i Opcode.Neg
  | "land" -> i Opcode.And
  | "lor" -> i Opcode.Or
  | "lxor" -> i Opcode.Xor
  | "lsl" -> i Opcode.Lsl
  | "lsr" -> i Opcode.Lsr
  | "asr" -> i Opcode.Asr
  | "eq" -> i Opcode.Eq
  | "ne" -> i Opcode.Ne
  | "lt" -> i Opcode.Lt
  | "le" -> i Opcode.Le
  | "gt" -> i Opcode.Gt
  | "ge" -> i Opcode.Ge
  | "not" ->
      emit st Opcode.Const 1;
      i Opcode.Eq
  | "identity" -> ()
  | "field0" -> emit st Opcode.Field 0
  | "setfield0" ->
      emit st Opcode.Setfield 0;
      emit st Opcode.Const unit_word
  | "makeref" -> emit st Opcode.Alloc 256
  | "getidx" -> i Opcode.Getidx
  | "setidx" ->
      i Opcode.Setidx;
      emit st Opcode.Const unit_word
  | "getbyte" -> i Opcode.Getbyte
  | "setbyte" ->
      i Opcode.Setbyte;
      emit st Opcode.Const unit_word
  | "make" -> emit st Opcode.Make 0
  | "makestr" -> i Opcode.Makestr
  | "tag" -> i Opcode.Tag
  | "size" -> i Opcode.Size
  | "isint" -> i Opcode.Isint
  | "raise" -> i Opcode.Raise
  | "io" -> i Opcode.Io
  | "peek" -> i Opcode.Peek
  | "poke" ->
      i Opcode.Poke;
      emit st Opcode.Const unit_word
  | "peekb" -> i Opcode.Peekb
  | "pokeb" ->
      i Opcode.Pokeb;
      emit st Opcode.Const unit_word
  | "sp" ->
      emit st Opcode.Pop 1;
      i Opcode.Sp
  | _ -> error st ("no primitive " ^ p)

let rec arity (t : Tree.ty) : int =
  match t with Tree.Tyarrow (_, r) -> 1 + arity r | _ -> 0

(*****************************************************************************)
(* Expressions *)
(*****************************************************************************)

let rec find_var (x : string) (vars : (string * var) list) : var option =
  match vars with
  | [] -> None
  | (y, v) :: rest -> if x = y then Some v else find_var x rest

(* The primitive a name is, unless a local hides it. *)
let prim_of (st : state) (env : env) (x : string) : (string * int) option =
  match find_var x env.vars with
  | Some _ -> None
  | None -> (
      match lookup st st.values x "value" with
      | Gprim (p, n) -> Some (p, n)
      | Gslot _ -> None)

(* fun _e1 ... _en -> p _e1 ... _en: a primitive as a value *)
let rec eta (x : string) (n : int) (i : int) (args : Tree.expr list)
    : Tree.expr =
  if i > n then Tree.Apply (Tree.Var x, List.rev args)
  else
    let a = "_e" ^ string_of_int i in
    Tree.Fun (a, None, eta x n (i + 1) (Tree.Var a :: args))

let rec expr (st : state) (env : env) (e : Tree.expr) (tail : bool) : unit =
  match e with
  | Tree.Int n -> emit st Opcode.Const (int_word n)
  | Tree.Char n -> emit st Opcode.Const (int_word n)
  | Tree.String s -> emit_lab st Opcode.Const (string_block st s)
  | Tree.Var x -> var st env x
  | Tree.Constr (c, es) -> construct st env c es
  | Tree.Apply (f, args) -> apply st env f args tail
  | Tree.Fun _ -> ignore (closure st env "" e [])
  | Tree.Annot (e, _) -> expr st env e tail
  | Tree.Let (false, bs, body) ->
      let d = env.depth in
      push_all st env (List.map snd bs);
      let vars = List.mapi (fun i (x, _) -> (x, Vlocal (d + i))) bs in
      let n = List.length bs in
      let vars = List.rev vars @ env.vars in
      expr st { env with vars; depth = d + n } body tail;
      slide st d (n - 1)
  | Tree.Let (true, bs, body) -> let_rec st env bs body tail
  | Tree.Match (e, cs, ln) ->
      expr st env e false;
      cases st (push env) env.depth cs tail (fun () -> match_failure st ln)
  | Tree.Try (e, cs, _) ->
      let handler = new_label st and fin = new_label st in
      let d = env.depth in
      emit_lab st Opcode.Pushtrap handler;
      expr st (pushn env 3) e false;
      emit st Opcode.Poptrap 0;
      emit_lab st Opcode.Jump fin;
      label st handler;
      cases st (push env) d cs tail (fun () ->
          emit st Opcode.Local d;
          emit st Opcode.Raise 0);
      label st fin
  | Tree.If (c, a, b) ->
      let other = new_label st and fin = new_label st in
      expr st env c false;
      emit_lab st Opcode.Jumpf other;
      expr st env a tail;
      emit_lab st Opcode.Jump fin;
      label st other;
      expr st env b tail;
      label st fin
  | Tree.Seq (a, b) ->
      expr st env a false;
      emit st Opcode.Pop 1;
      expr st env b tail
  | Tree.Tuple es ->
      push_all st env es;
      emit st Opcode.Alloc (List.length es * 256)
  | Tree.Record fs ->
      let size = (field_of st (fst (List.hd fs))).fsize in
      let sorted =
        List.sort
          (fun (a, _) (b, _) ->
            compare (field_of st a).findex (field_of st b).findex)
          fs
      in
      if List.length fs <> size then error st "a record with fields missing";
      push_all st env (List.map snd sorted);
      emit st Opcode.Alloc (size * 256)
  | Tree.With (r, fs) ->
      let size = (field_of st (fst (List.hd fs))).fsize in
      let t = env.depth in
      expr st env r false;
      for i = 0 to size - 1 do
        let env = pushn env (1 + i) in
        match List.filter (fun (f, _) -> (field_of st f).findex = i) fs with
        | (_, e) :: _ -> expr st env e false
        | [] ->
            emit st Opcode.Local t;
            emit st Opcode.Field i
      done;
      emit st Opcode.Alloc (size * 256);
      emit st Opcode.Setlocal t
  | Tree.Field (r, f) ->
      expr st env r false;
      emit st Opcode.Field (field_at st env r f).findex
  | Tree.Setfield (r, f, v) ->
      expr st env r false;
      expr st (push env) v false;
      emit st Opcode.Setfield (field_at st env r f).findex;
      emit st Opcode.Const unit_word
  | Tree.While (c, body) ->
      let loop = new_label st and fin = new_label st in
      label st loop;
      expr st env c false;
      emit_lab st Opcode.Jumpf fin;
      expr st env body false;
      emit st Opcode.Pop 1;
      emit_lab st Opcode.Jump loop;
      label st fin;
      emit st Opcode.Const unit_word
  | Tree.For (x, a, up, b, body) ->
      let loop = new_label st and fin = new_label st in
      let d = env.depth in
      expr st env a false;
      expr st (push env) b false;
      label st loop;
      emit st Opcode.Local d;
      emit st Opcode.Local (d + 1);
      emit st (if up then Opcode.Gt else Opcode.Lt) 0;
      emit_lab st Opcode.Jumpt fin;
      let vars = (x, Vlocal d) :: env.vars in
      expr st { env with vars; depth = d + 2 } body false;
      emit st Opcode.Pop 1;
      emit st Opcode.Local d;
      emit st Opcode.Const (int_word 1);
      emit st (if up then Opcode.Add else Opcode.Sub) 0;
      emit st Opcode.Setlocal d;
      emit_lab st Opcode.Jump loop;
      label st fin;
      emit st Opcode.Pop 2;
      emit st Opcode.Const unit_word

(* The field f of r: of the module of r's annotation if r is a name
 * that has one. *)
and field_at (st : state) (env : env) (r : Tree.expr) (f : string) : finfo =
  match r with
  | Tree.Var x when (not (qualified f)) && List.mem_assoc x env.rtypes ->
      field_of st (List.assoc x env.rtypes ^ "." ^ f)
  | _ -> field_of st f

(* The values of es pushed, each a word deeper. *)
and push_all (st : state) (env : env) (es : Tree.expr list) : unit =
  List.iteri (fun i e -> expr st (pushn env i) e false) es

(* The result on top, the n words under it and the slot d's word
 * dropped: the result in slot d. *)
and slide (st : state) (d : int) (n : int) : unit =
  emit st Opcode.Setlocal d;
  if n > 0 then emit st Opcode.Pop n

and var (st : state) (env : env) (x : string) : unit =
  match find_var x env.vars with
  | Some (Vlocal k) -> emit st Opcode.Local k
  | Some Varg -> emit st Opcode.Arg 0
  | Some (Venv i) -> emit st Opcode.Env i
  | Some Vself -> emit st Opcode.Clo 0
  | None -> (
      match lookup st st.values x "value" with
      | Gslot l -> emit_lab st Opcode.Global l
      | Gprim (_, n) -> expr st env (eta x n 1 []) false)

and construct (st : state) (env : env) (c : string) (es : Tree.expr list)
    : unit =
  let ci = constr st c in
  let es =
    if ci.carity = 1 && List.length es > 1 then [ Tree.Tuple es ] else es
  in
  if List.length es <> ci.carity then
    error st ("the constructor " ^ c ^ " wants " ^ string_of_int ci.carity
              ^ " arguments");
  if ci.cexn <> "" then
    if es = [] then emit_lab st Opcode.Const ci.cvalue
    else begin
      emit_lab st Opcode.Const ci.cexn;
      expr st (push env) (List.hd es) false;
      emit st Opcode.Alloc 512
    end
  else if ci.carity = 0 then emit st Opcode.Const (int_word ci.ctag)
  else begin
    push_all st env es;
    emit st Opcode.Alloc ((ci.carity * 256) + ci.ctag)
  end

and apply (st : state) (env : env) (f : Tree.expr) (args : Tree.expr list)
    (tail : bool) : unit =
  let p = match f with Tree.Var x -> prim_of st env x | _ -> None in
  match p with
  | Some (p, n) when List.length args >= n ->
      let now = List.filteri (fun i _ -> i < n) args in
      let later = List.filteri (fun i _ -> i >= n) args in
      if later = [] then begin
        push_all st env now;
        prim st p
      end
      else begin
        push_all st env (List.rev later);
        let env = pushn env (List.length later) in
        push_all st env now;
        prim st p;
        calls st (List.length later) tail
      end
  | _ ->
      push_all st env (List.rev args);
      expr st (pushn env (List.length args)) f false;
      calls st (List.length args) tail

and calls (st : state) (n : int) (tail : bool) : unit =
  for i = 1 to n do
    emit st (if tail && i = n then Opcode.Tailcall else Opcode.Call) 0
  done

and strip (e : Tree.expr) : Tree.expr =
  match e with Tree.Annot (e, _) -> strip e | _ -> e

(* A closure of f (a Fun) pushed; self, its own name, if it is
 * recursive. Its free variables named in later are not defined yet: a
 * placeholder for each, and their fields returned, to be set. *)
and closure (st : state) (env : env) (self : string) (f : Tree.expr)
    (later : string list) : (int * string) list =
  let x, t, body =
    match strip f with
    | Tree.Fun (x, t, b) -> (x, t, b)
    | _ -> error st "let rec of a value"
  in
  let fvs =
    List.filter
      (fun y -> y <> self && (find_var y env.vars <> None || List.mem y later))
      (List.rev (free (if self = "" then [ x ] else [ x; self ]) body []))
  in
  let code = new_label st in
  lambda st env.rtypes self fvs (x, t) body code;
  emit_lab st Opcode.Const code;
  List.iteri
    (fun i y ->
      let env = pushn env (i + 1) in
      if List.mem y later then emit st Opcode.Const unit_word else var st env y)
    fvs;
  emit st Opcode.Alloc (((List.length fvs + 1) * 256) + 247);
  List.concat
    (List.mapi
       (fun i y -> if List.mem y later then [ (i + 1, y) ] else []) fvs)

(* The code of a function, compiled apart, at the label code. *)
and lambda (st : state) (outer : (string * string) list) (self : string)
    (fvs : string list) ((x, t) : string * Tree.ty option) (body : Tree.expr)
    (code : string) : unit =
  let saved = st.code in
  st.code <- [ Label code ];
  let vars =
    ((x, Varg) :: List.mapi (fun i y -> (y, Venv (i + 1))) fvs)
    @ if self = "" then [] else [ (self, Vself) ]
  in
  let rtypes =
    match t with
    | Some (Tree.Tycon (n, _)) when qualified n ->
        [ (x, String.sub n 0 (String.index n '.')) ]
    | Some (Tree.Tycon (_, _)) -> [ (x, st.modname) ]
    | _ -> []
  in
  let rtypes = rtypes @ List.filter (fun (y, _) -> List.mem y fvs) outer in
  expr st { vars; depth = 0; rtypes } body true;
  emit st Opcode.Ret 0;
  st.funs <- st.code @ st.funs;
  st.code <- saved

and let_rec (st : state) (env : env) (bs : (string * Tree.expr) list)
    (body : Tree.expr) (tail : bool) : unit =
  let d = env.depth in
  let n = List.length bs in
  let names = List.map fst bs in
  let patches =
    List.mapi (fun i (x, f) -> closure st (pushn env i) x f names) bs
  in
  let vars = List.mapi (fun i x -> (x, Vlocal (d + i))) names in
  let env = { env with vars = List.rev vars @ env.vars; depth = d + n } in
  List.iteri
    (fun i fields ->
      List.iter
        (fun (k, y) ->
          emit st Opcode.Local (d + i);
          var st (push env) y;
          emit st Opcode.Setfield k)
        fields)
    patches;
  expr st env body tail;
  slide st d (n - 1)

(* The cases of a match or a handler: the value in slot s, on top. *)
and cases (st : state) (env : env) (s : int) (cs : Tree.case list) (tail : bool)
    (failure : unit -> unit) : unit =
  let fin = new_label st in
  List.iter
    (fun (c : Tree.case) ->
      let next = new_label st in
      let a = { aslot = s; apath = [] } in
      test st c.cpat a next;
      let bs = bindings st c.cpat a in
      List.iter (fun (_, a) -> load st a) bs;
      let k = List.length bs in
      let vars = List.mapi (fun i (x, _) -> (x, Vlocal (s + 1 + i))) bs in
      let vars = List.rev vars @ env.vars in
      let cenv = { env with vars; depth = s + 1 + k } in
      (match c.cguard with
       | Some g ->
           let gfail = new_label st and ok = new_label st in
           expr st cenv g false;
           emit_lab st Opcode.Jumpf gfail;
           emit_lab st Opcode.Jump ok;
           label st gfail;
           if k > 0 then emit st Opcode.Pop k;
           emit_lab st Opcode.Jump next;
           label st ok
       | None -> ());
      expr st cenv c.cbody tail;
      slide st s k;
      emit_lab st Opcode.Jump fin;
      label st next)
    cs;
  failure ();
  label st fin

and match_failure (st : state) (ln : int) : unit =
  emit_lab st Opcode.Const (constr st "Stdlib.Match_failure").cexn;
  emit_lab st Opcode.Const (string_block st st.file);
  emit st Opcode.Const (int_word ln);
  emit st Opcode.Const (int_word 0);
  emit st Opcode.Alloc 768;
  emit st Opcode.Alloc 512;
  emit st Opcode.Raise 0

(*****************************************************************************)
(* Toplevel *)
(*****************************************************************************)

let register_type (st : state) (d : Tree.tydef) : unit =
  match d.tkind with
  | Tree.Variant cs ->
      let consts = List.filter (fun (_, args) -> args = []) cs in
      let blocks = List.filter (fun (_, args) -> args <> []) cs in
      let add (i : int) ((c, args) : string * Tree.ty list) : unit =
        st.constrs <-
          ( st.modname ^ "." ^ c,
            { ctag = i; carity = List.length args; cexn = ""; cvalue = "" } )
          :: st.constrs
      in
      List.iteri add consts;
      List.iteri add blocks
  | Tree.Recordty fs ->
      let n = List.length fs in
      List.iteri
        (fun i (f, _, _) ->
          st.fields <-
            (st.modname ^ "." ^ f, { findex = i; fsize = n }) :: st.fields)
        fs
  | Tree.Abstract | Tree.Alias _ -> ()

let register_exn (st : state) (c : string) (args : Tree.ty list) : unit =
  let name = if st.modname = "Stdlib" then c else st.modname ^ "." ^ c in
  let id = string_block st name in
  let value = if args = [] then block st 0 [ Lab id ] else "" in
  if List.length args > 1 then
    error st ("the exception " ^ c ^ " has several arguments");
  st.constrs <-
    ( st.modname ^ "." ^ c,
      { ctag = 0; carity = List.length args; cexn = id; cvalue = value } )
    :: st.constrs

let rec is_fun (e : Tree.expr) : bool =
  match e with Tree.Fun _ -> true | Tree.Annot (e, _) -> is_fun e | _ -> false

(* A toplevel function: a static closure, its slot holding it. *)
let static_fun (st : state) (x : string) (f : Tree.expr) : unit =
  match strip f with
  | Tree.Fun (a, t, body) ->
      let code = new_label st in
      let clo = block st 247 [ Lab code ] in
      let slot = List.assoc (st.modname ^ "." ^ x) st.values in
      (match slot with
       | Gslot l -> st.data <- Word (Lab clo) :: Label l :: st.data
       | Gprim _ -> ());
      lambda st [] "" [] (a, t) body code
  | _ -> ()

let new_slot (st : state) (x : string) : string =
  let l = new_label st in
  st.values <- (st.modname ^ "." ^ x, Gslot l) :: st.values;
  l

let item (st : state) (it : Tree.item) : unit =
  let env = { vars = []; depth = 0; rtypes = [] } in
  match it with
  | Tree.Itype ds -> List.iter (register_type st) ds
  | Tree.Iexn (c, args) -> register_exn st c args
  | Tree.Iext (x, t, p) ->
      st.values <- (st.modname ^ "." ^ x, Gprim (p, arity t)) :: st.values
  | Tree.Ival _ -> ()
  | Tree.Ilet (_, bs, _) when List.for_all (fun (_, e) -> is_fun e) bs ->
      List.iter (fun (x, _) -> ignore (new_slot st x)) bs;
      List.iter (fun (x, f) -> static_fun st x f) bs
  | Tree.Ilet (_, bs, _) ->
      List.iter
        (fun (x, e) ->
          expr st env e false;
          if x = "_" then emit st Opcode.Pop 1
          else begin
            let l = new_label st in
            st.data <- Word (Num unit_word) :: Label l :: st.data;
            emit_lab st Opcode.Setglobal l;
            st.values <- (st.modname ^ "." ^ x, Gslot l) :: st.values
          end)
        bs

let create () : state =
  { modname = ""; file = ""; code = [ Label "main" ]; funs = []; data = [];
    nlabel = 0; values = []; constrs = []; fields = [] }

let compile_module (st : state) (file : string) (modname : string)
    (items : Tree.item list) : unit =
  st.file <- file;
  st.modname <- modname;
  List.iter (item st) items

let finish (st : state) : item list =
  emit st Opcode.Const (int_word 0);
  emit st Opcode.Halt 0;
  List.rev st.code @ List.rev st.funs @ List.rev st.data

(*****************************************************************************)
(* The image *)
(*****************************************************************************)

let size_of (i : item) : int =
  match i with Label _ -> 0 | Ins _ -> 8 | Word _ -> 4

(* The image's words: its size, where it starts, then its items, their
 * labels replaced by their addresses. *)
let assemble (items : item list) : int list =
  let addrs = Hashtbl.create 1024 in
  let at = ref 8 in
  List.iter
    (fun i ->
      (match i with Label l -> Hashtbl.replace addrs l !at | _ -> ());
      at := !at + size_of i)
    items;
  let value (o : operand) : int =
    match o with Num n -> n | Lab l -> Hashtbl.find addrs l
  in
  let words =
    List.concat
      (List.map
         (fun i ->
           match i with
           | Label _ -> []
           | Ins (op, o) -> [ Opcode.code op; value o ]
           | Word o -> [ value o ])
         items)
  in
  !at :: Hashtbl.find addrs "main" :: words

let show_operand (o : operand) : string =
  match o with Num n -> string_of_int n | Lab l -> l

(* The items as micro-machine's text. *)
let text (items : item list) : string =
  String.concat ""
    (List.map
       (fun i ->
         match i with
         | Label l -> l ^ ":\n"
         | Ins (op, o) -> "  " ^ Opcode.name op ^ " " ^ show_operand o ^ "\n"
         | Word o -> "  .word " ^ show_operand o ^ "\n")
       items)
