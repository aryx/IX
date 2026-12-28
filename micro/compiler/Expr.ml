(*s: micro/compiler/Expr.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The code generator's expressions (Compile): a match's patterns, then
 * an expression's code: its names, its calls, known or not, in tail
 * position or not, its primitives, closures and cases.
 *)

(*****************************************************************************)
(* Patterns *)
(*****************************************************************************)

(*s: functions [[Expr]] access to a part of a value *)
(* Where a part of the value matched is: a slot, then fields. *)
type access = { aslot : int; apath : int list }

let load (st : Emit.state) (a : access) : unit =
  Emit.emit st Opcode.Local a.aslot;
  List.iter (fun i -> Emit.field st i) a.apath

let sub (a : access) (i : int) : access = { a with apath = a.apath @ [ i ] }
(*e: functions [[Expr]] access to a part of a value *)

(*s: function [[Expr.field_of]] *)
let field_of (st : Emit.state) (f : string) : Emit.finfo =
  Emit.lookup st st.fields f "field"
(*e: function [[Expr.field_of]] *)

(*s: function [[Expr.parts]] *)
(* The parts of the value that p's own patterns match, each with its
 * field's index: an exception's arguments come after its identity. *)
let parts (st : Emit.state) (p : Tree.pat) : (int * Tree.pat) list =
  match p with
  | Tree.Pconstr (c, ps) ->
      let first = if (Emit.constr st c).cexn <> "" then 1 else 0 in
      List.mapi (fun i p -> (first + i, p)) ps
  | Tree.Ptuple ps -> List.mapi (fun i p -> (i, p)) ps
  | _ -> []
(*e: function [[Expr.parts]] *)

(*s: function [[Expr.test]] *)
(* The code that goes to fail unless the value at a matches p; it binds
 * nothing (bindings: below). *)
let rec test (st : Emit.state) (p : Tree.pat) (a : access) (fail : string)
    : unit =
  (match p with
  | Tree.Pany | Tree.Pvar _ | Tree.Ptuple _ | Tree.Ptyped _ -> ()
  | Tree.Pint n -> compare_to st a n fail
  | Tree.Pchar n -> compare_to st a n fail
  | Tree.Pstring s ->
      Emit.emit_lab st Opcode.Const (Emit.string_block st s);
      load st a;
      call_global st "Stdlib.=";
      Emit.emits st [ (Opcode.Const, 1); (Opcode.Asr, 0) ];
      Emit.emit_lab st Opcode.Jumpz fail
  | Tree.Pconstr (c, _) ->
      let ci = Emit.constr st c in
      (match () with
       | _ when ci.cexn <> "" ->
           load st a;
           Emit.field st 0;
           Emit.emit_lab st Opcode.Const ci.cexn;
           Emit.emit st Opcode.Eq 0;
           Emit.emit_lab st Opcode.Jumpz fail
       | _ when ci.carity = 0 -> compare_to st a ci.ctag fail
       | _ ->
           load st a;
           Emit.emits st [ (Opcode.Const, 1); (Opcode.And, 0) ];
           Emit.emit_lab st Opcode.Jumpnz fail;
           load st a;
           Emit.emits st Emit.header_tag;
           Emit.emit st Opcode.Const ci.ctag;
           Emit.emit st Opcode.Eq 0;
           Emit.emit_lab st Opcode.Jumpz fail)
  | Tree.Por (p1, p2) ->
      let alt = Emit.new_label st and ok = Emit.new_label st in
      test st p1 a alt;
      Emit.emit_lab st Opcode.Jump ok;
      Emit.label st alt;
      test st p2 a fail;
      Emit.label st ok);
  List.iter (fun (i, p) -> test st p (sub a i) fail) (parts st p)
(*e: function [[Expr.test]] *)

(*s: function [[Expr.compare_to]] *)
and compare_to (st : Emit.state) (a : access) (n : int) (fail : string) : unit =
  load st a;
  Emit.emit_int st Opcode.Const n;
  Emit.emit st Opcode.Eq 0;
  Emit.emit_lab st Opcode.Jumpz fail
(*e: function [[Expr.compare_to]] *)

(*s: function [[Expr.call_global]] *)
(* The call of a toplevel function, its arguments pushed. *)
and call_global (st : Emit.state) (name : string) : unit =
  match Emit.global_value st name with
  | Emit.Gslot (l, Some (code, _)) ->
      Emit.emit_lab st Opcode.Global l;
      Emit.emit_lab st Opcode.Call code
  | _ -> Emit.error st (name ^ " is not a function")
(*e: function [[Expr.call_global]] *)

(*s: function [[Expr.bindings]] *)
(* The names p binds, each with where its value is. *)
let rec bindings (st : Emit.state) (p : Tree.pat) (a : access)
    : (string * access) list =
  match p with
  | Tree.Pvar x -> [ (x, a) ]
  | _ ->
      List.concat
        (List.map (fun (i, p) -> bindings st p (sub a i)) (parts st p))
(*e: function [[Expr.bindings]] *)

(*****************************************************************************)
(* Expressions *)
(*****************************************************************************)

(*s: function [[Expr.find_var]] *)
(* The local x, None for a global. A name of a function around this one
 * is captured the first time it is met: the closure's next field. So
 * the closure's fields are known once its code is compiled, without a
 * pass for the free variables (as Lua's compiler does). *)
let find_var (x : string) (env : Emit.env) : Emit.var option =
  let v =
    match List.assoc_opt x env.vars with
    | None -> List.assoc_opt x !(env.captured)
    | v -> v
  in
  match v with
  | None when List.mem_assoc x env.outer ->
      let field = Emit.Venv (List.length !(env.captured) + 1) in
      let v =
        match List.assoc x env.outer with
        | Emit.Vknown (k, _) -> Emit.Vknown (k, field)
        | _ -> field
      in
      env.captured := !(env.captured) @ [ (x, v) ];
      Some v
  | v -> v
(*e: function [[Expr.find_var]] *)

(*s: function [[Expr.known]] *)
(* The function e names, when it is known. *)
let known (st : Emit.state) (env : Emit.env) (e : Tree.expr)
    : Emit.known option =
  match e with
  | Tree.Var x -> (
      match find_var x env with
      | Some (Emit.Vknown (k, _)) -> Some k
      | Some _ -> None
      | None -> (
          match Emit.global_value st x with
          | Emit.Gslot (_, k) -> k
          | Emit.Gprim _ -> None))
  | _ -> None
(*e: function [[Expr.known]] *)

(*s: function [[Expr.params]] *)
(* The parameters of the function e, all it has before its body. *)
let rec params (e : Tree.expr) : string list * Tree.expr =
  match e with
  | Tree.Fun (x, _, b) ->
      let xs, body = params b in
      (x :: xs, body)
  | _ -> ([], e)
(*e: function [[Expr.params]] *)

(*s: function [[Expr.full_prim]] *)
(* The primitive e calls with all its arguments, and these. *)
let full_prim (st : Emit.state) (env : Emit.env) (e : Tree.expr)
    : (string * Tree.expr list) option =
  match e with
  | Tree.Apply (Tree.Var x, es) when find_var x env = None -> (
      match Emit.global_value st x with
      | Emit.Gprim (p, n) when n = List.length es -> Some (p, es)
      | _ -> None)
  | _ -> None
(*e: function [[Expr.full_prim]] *)

(*s: function [[Expr.eta]] *)
(* [eta x n 1 []]: fun _e1 ... _en -> x _e1 ... _en, the primitive x
 * as a value. *)
let rec eta (x : string) (n : int) (i : int) (args : Tree.expr list)
    : Tree.expr =
  if i > n then Tree.Apply (Tree.Var x, List.rev args)
  else
    let a = "_e" ^ string_of_int i in
    Tree.Fun (a, None, eta x n (i + 1) (Tree.Var a :: args))
(*e: function [[Expr.eta]] *)

(*s: function [[Expr.alias]] *)
(* opti: when the arguments of an inlined call are all locals of the
 * caller, none is copied: each parameter names its argument's slot
 * (Stdlib.compare's is_string_ a). [alias env (p, a)]: p's slot, if a
 * is a local. *)
let alias (env : Emit.env) ((p, a) : string * Tree.expr)
    : (string * Emit.var) list =
  match a with
  | Tree.Var y -> (
      match List.assoc_opt y env.vars with Some v -> [ (p, v) ] | None -> [])
  | _ -> []
(*e: function [[Expr.alias]] *)

(*s: function [[Expr.jump_if]] *)
(* [jump_if st on l]: the jump to l when the machine's word on top is on
 * (1 for true). *)
let jump_if (st : Emit.state) (on : bool) (l : string) : unit =
  Emit.emit_lab st (if on then Opcode.Jumpnz else Opcode.Jumpz) l
(*e: function [[Expr.jump_if]] *)

(*s: function [[Expr.push_var]] *)
(* The local v pushed. *)
let rec push_var (st : Emit.state) (v : Emit.var) : unit =
  match v with
  | Emit.Vlocal k -> Emit.emit st Opcode.Local k
  | Emit.Varg i -> Emit.emit st Opcode.Local (Emit.arg_slot i)
  | Emit.Venv i ->
      Emit.emit st Opcode.Local Emit.clo_slot;
      Emit.field st i
  | Emit.Vself -> Emit.emit st Opcode.Local Emit.clo_slot
  | Emit.Vknown (_, v) -> push_var st v
(*e: function [[Expr.push_var]] *)

(*s: function [[Expr.expr]] *)
let rec expr (st : Emit.state) (env : Emit.env) (e : Tree.expr) (tail : bool)
    : unit =
  match e with
  (*s: [[Expr.expr()]] cases, constants and names *)
  | Tree.Int n -> Emit.emit_int st Opcode.Const n
  | Tree.Char n -> Emit.emit_int st Opcode.Const n
  | Tree.String s -> Emit.emit_lab st Opcode.Const (Emit.string_block st s)
  | Tree.Var x -> var st env x
  (*e: [[Expr.expr()]] cases, constants and names *)
  (*s: [[Expr.expr()]] cases, constructors and calls *)
  | Tree.Constr (c, es) -> construct st env c es
  | Tree.Apply (f, args) -> apply st env f args tail
  (*e: [[Expr.expr()]] cases, constructors and calls *)
  (*s: [[Expr.expr()]] cases, functions *)
  | Tree.Fun (x, _, b) ->
      let code = Emit.new_label st in
      make_closure st env code (lambda st env [] [ x ] b code)
  (*e: [[Expr.expr()]] cases, functions *)
  (*s: [[Expr.expr()]] cases, annotations *)
  | Tree.Annot (e, _) -> expr st env e tail  (* none: Types removed them *)
  (*e: [[Expr.expr()]] cases, annotations *)
  (*s: [[Expr.expr()]] cases, definitions *)
  | Tree.Let (bs, body) ->
      let d = env.depth in
      let vars =
        List.mapi (fun i (x, e) -> (x, bound st (Emit.pushn env i) "" e)) bs
      in
      let n = List.length bs in
      let vars = List.rev vars @ env.vars in
      expr st { env with vars; depth = d + n } body tail;
      slide st d (n - 1)
  | Tree.Letrec (f, e, body) ->
      let d = env.depth in
      let vars = (f, bound st env f e) :: env.vars in
      expr st { env with vars; depth = d + 1 } body tail;
      slide st d 0
  (*e: [[Expr.expr()]] cases, definitions *)
  (*s: [[Expr.expr()]] cases, match *)
  | Tree.Match (e, cs, ln) ->
      expr st env e false;
      cases st (Emit.push env) env.depth cs tail (fun () ->
          let raise_it = Tree.Var "Stdlib.match_failure_" in
          let where = [ Tree.String st.file; Tree.Int ln ] in
          expr st (Emit.push env) (Tree.Apply (raise_it, where)) false)
  (*e: [[Expr.expr()]] cases, match *)
  (*s: [[Expr.expr()]] cases, try *)
  | Tree.Try (e, cs, _) ->
      let handler = Emit.new_label st and fin = Emit.new_label st in
      let d = env.depth in
      Emit.push_trap st handler;
      expr st (Emit.pushn env 3) e false;
      (* the handler popped, the result in its first slot *)
      Emit.emits st
        [ (Opcode.Local, d + 2); (Opcode.Setglobal, Emit.trap_word) ];
      slide st d 2;
      Emit.emit_lab st Opcode.Jump fin;
      Emit.label st handler;
      Emit.emit st Opcode.Global Emit.exn_word;
      cases st (Emit.push env) d cs tail (fun () ->
          Emit.emit st Opcode.Local d;
          Emit.emits st Emit.raise_code);
      Emit.label st fin
  (*e: [[Expr.expr()]] cases, try *)
  (*s: [[Expr.expr()]] cases, conditional and sequence *)
  | Tree.If (c, a, b) ->
      let other = Emit.new_label st and fin = Emit.new_label st in
      cond st env c false other;
      expr st env a tail;
      Emit.emit_lab st Opcode.Jump fin;
      Emit.label st other;
      expr st env b tail;
      Emit.label st fin
  | Tree.Seq (a, b) ->
      expr st env a false;
      Emit.emit st Opcode.Pop 1;
      expr st env b tail
  (*e: [[Expr.expr()]] cases, conditional and sequence *)
  (*s: [[Expr.expr()]] cases, tuples and records *)
  | Tree.Tuple es ->
      push_all st env es;
      Prims.alloc st env.depth (List.length es) 0
  | Tree.Record fs ->
      let size = (field_of st (fst (List.hd fs))).fsize in
      let sorted =
        List.sort
          (fun (a, _) (b, _) ->
            compare (field_of st a).findex (field_of st b).findex)
          fs
      in
      if List.length fs <> size then
        Emit.error st "a record with fields missing";
      push_all st env (List.map snd sorted);
      Prims.alloc st env.depth size 0
  (*e: [[Expr.expr()]] cases, tuples and records *)
  (*s: [[Expr.expr()]] cases, copy of a record *)
  | Tree.With (r, fs) ->
      let size = (field_of st (fst (List.hd fs))).fsize in
      let t = env.depth in
      expr st env r false;
      for i = 0 to size - 1 do
        let env = Emit.pushn env (1 + i) in
        match List.filter (fun (f, _) -> (field_of st f).findex = i) fs with
        | (_, e) :: _ -> expr st env e false
        | [] ->
            Emit.emit st Opcode.Local t;
            Emit.field st i
      done;
      Prims.alloc st (t + 1) size 0;
      Emit.emit st Opcode.Setlocal t
  (*e: [[Expr.expr()]] cases, copy of a record *)
  (*s: [[Expr.expr()]] cases, access to a field *)
  | Tree.Field (r, f) ->
      expr st env r false;
      Emit.field st (field_of st f).findex
  | Tree.Setfield (r, f, v) ->
      expr st env r false;
      expr st (Emit.push env) v false;
      Emit.setfield st (field_of st f).findex;
      Emit.emit st Opcode.Const Emit.unit_word
  (*e: [[Expr.expr()]] cases, access to a field *)
  (*s: [[Expr.expr()]] cases, loops *)
  | Tree.While (c, body) ->
      let loop = Emit.new_label st and fin = Emit.new_label st in
      Emit.label st loop;
      cond st env c false fin;
      expr st env body false;
      Emit.emit st Opcode.Pop 1;
      Emit.emit_lab st Opcode.Jump loop;
      Emit.label st fin;
      Emit.emit st Opcode.Const Emit.unit_word
  | Tree.For (x, a, b, body) ->
      let loop = Emit.new_label st and fin = Emit.new_label st in
      let d = env.depth in
      expr st env a false;
      expr st (Emit.push env) b false;
      Emit.label st loop;
      Emit.emits st [ (Opcode.Local, d); (Opcode.Local, d + 1) ];
      Emit.emit st Opcode.Gt 0;
      Emit.emit_lab st Opcode.Jumpnz fin;
      let vars = (x, Emit.Vlocal d) :: env.vars in
      expr st { env with vars; depth = d + 2 } body false;
      Emit.emits st [ (Opcode.Pop, 1); (Opcode.Local, d); (Opcode.Const, 2) ];
      Emit.emit st Opcode.Add 0;
      Emit.emit st Opcode.Setlocal d;
      Emit.emit_lab st Opcode.Jump loop;
      Emit.label st fin;
      Emit.emits st [ (Opcode.Pop, 2); (Opcode.Const, Emit.unit_word) ]
  (*e: [[Expr.expr()]] cases, loops *)
(*e: function [[Expr.expr]] *)

(*s: functions [[Expr]] push all and slide *)
(* The values of es pushed, each a word deeper. *)
and push_all (st : Emit.state) (env : Emit.env) (es : Tree.expr list) : unit =
  List.iteri (fun i e -> expr st (Emit.pushn env i) e false) es

(* The result on top, the n words under it and the slot d's word
 * dropped: the result in slot d. *)
and slide (st : Emit.state) (d : int) (n : int) : unit =
  Emit.emit st Opcode.Setlocal d;
  if n > 0 then Emit.emit st Opcode.Pop n
(*e: functions [[Expr]] push all and slide *)

(*s: function [[Expr.var]] *)
and var (st : Emit.state) (env : Emit.env) (x : string) : unit =
  match find_var x env with
  | Some v -> push_var st v
  | None -> (
      match Emit.global_value st x with
      | Emit.Gslot (l, _) -> Emit.emit_lab st Opcode.Global l
      | Emit.Gprim (_, n) -> expr st env (eta x n 1 []) false)
(*e: function [[Expr.var]] *)

(*s: function [[Expr.construct]] *)
and construct (st : Emit.state) (env : Emit.env) (c : string)
    (es : Tree.expr list) : unit =
  let ci = Emit.constr st c in
  match () with
  | _ when ci.cexn <> "" && es = [] -> Emit.emit_lab st Opcode.Const ci.cvalue
  | _ when ci.cexn <> "" ->
      Emit.emit_lab st Opcode.Const ci.cexn;
      push_all st (Emit.push env) es;
      Prims.alloc st env.depth (ci.carity + 1) 0
  | _ when ci.carity = 0 -> Emit.emit_int st Opcode.Const ci.ctag
  | _ ->
      push_all st env es;
      Prims.alloc st env.depth ci.carity ci.ctag
(*e: function [[Expr.construct]] *)

(*s: function [[Expr.apply]] *)
and apply (st : Emit.state) (env : Emit.env) (f : Tree.expr)
    (args : Tree.expr list) (tail : bool) : unit =
  let n = List.length args in
  match f with
  | Tree.Var x
    when Hashtbl.mem st.inlines x && not (List.mem x st.inlining)
         && List.length (fst (Hashtbl.find st.inlines x)) = n ->
      inline st env x args tail
  | _ -> called st env f args tail
(*e: function [[Expr.apply]] *)

(*s: function [[Expr.inline]] *)
(* opti: a small function made where it is called, as tiny-ml's inline:
 * its body under a let of its parameters, bound to the arguments the
 * last first, as a call evaluates them. Its names are its parameters
 * and globals, qualified, so the caller's locals cannot take them.
 * Web.wp "OCaml" ran 282 M instructions, 262 M with it. *)
and inline (st : Emit.state) (env : Emit.env) (x : string)
    (args : Tree.expr list) (tail : bool) : unit =
  let xs, body = Hashtbl.find st.inlines x in
  st.inlining <- x :: st.inlining;
  let pairs = List.rev (List.map2 (fun p a -> (p, a)) xs args) in
  let aliases = List.concat (List.map (alias env) pairs) in
  if List.length aliases = List.length pairs then
    expr st { env with vars = aliases @ env.vars } body tail
  else expr st env (Tree.Let (pairs, body)) tail;
  st.inlining <- List.tl st.inlining
(*e: function [[Expr.inline]] *)

(*s: function [[Expr.called]] *)
and called (st : Emit.state) (env : Emit.env) (f : Tree.expr)
    (args : Tree.expr list) (tail : bool) : unit =
  let n = List.length args in
  match full_prim st env (Tree.Apply (f, args)) with
  | Some (p, es) ->
      push_prim st env p es;
      Prims.prim st env.depth p
  | None -> (
      push_all st env (List.rev args);
      expr st (Emit.pushn env n) f false;
      match known st env f with
      | Some (code, k) when k = n && tail ->
          replace_frame st env (n + 1);
          Emit.emit_lab st Opcode.Jump code
      | Some (code, k) when k <= n ->
          Emit.emit_lab st Opcode.Call code;
          calls st (Emit.pushn env (n - k)) (n - k) tail
      | _ -> calls st env n tail)
(*e: function [[Expr.called]] *)

(*s: function [[Expr.push_prim]] *)
(* A primitive's arguments pushed, each made the word it wants. *)
and push_prim (st : Emit.state) (env : Emit.env) (p : string)
    (es : Tree.expr list) : unit =
  let env =
    if p = "pokeb" then (Emit.emit st Opcode.Const 0; Emit.push env) else env
  in
  let words, _, _ = Prims.prim_row st p in
  let later = ref [] in
  List.iteri
    (fun i e ->
      expr st (Emit.pushn env i) e false;
      let rest = List.filteri (fun j _ -> j > i) es in
      let w = List.nth words i in
      if List.for_all (simple st env) rest then Prims.untag st w
      else if w <> Prims.Value then later := (i, w) :: !later)
    es;
  (* An argument under a later one that may call is untagged in its
   * slot once all are pushed: the collector must see only values. *)
  List.iter
    (fun (i, w) ->
      Emit.emit st Opcode.Local (env.depth + i);
      Prims.untag st w;
      Emit.emit st Opcode.Setlocal (env.depth + i))
    !later
(*e: function [[Expr.push_prim]] *)

(*s: function [[Expr.simple]] *)
(* An expression that neither calls nor allocates. *)
and simple (st : Emit.state) (env : Emit.env) (e : Tree.expr) : bool =
  match e with
  | Tree.Int _ | Tree.Char _ -> true
  | Tree.Field (e, _) -> simple st env e
  | Tree.Var x -> (
      match find_var x env with
      | Some _ -> true
      | None -> (
          match Emit.global_value st x with
          | Emit.Gslot _ -> true
          | Emit.Gprim _ -> false))
  | _ -> false
(*e: function [[Expr.simple]] *)

(*s: function [[Expr.cond]] *)
(* The code that jumps to l when c is on (true or false), else goes on.
 * A comparison jumps on the machine's 0 or 1, never made a bool; so do
 * not, and an if of them, && and || (the parser's ifs of true and
 * false). Any other bool is made the word 0 or 1. *)
and cond (st : Emit.state) (env : Emit.env) (c : Tree.expr) (on : bool)
    (l : string) : unit =
  match c with
  | Tree.Constr (b, []) when b = "true" || b = "false" ->
      if (b = "true") = on then Emit.emit_lab st Opcode.Jump l
  | Tree.If (a, b, e) ->
      let other = Emit.new_label st and fin = Emit.new_label st in
      cond st env a false other;
      cond st env b on l;
      Emit.emit_lab st Opcode.Jump fin;
      Emit.label st other;
      cond st env e on l;
      Emit.label st fin
  | c -> (
      match full_prim st env c with
      | Some ("not", es) -> cond st env (List.hd es) (not on) l
      | Some (p, es) ->
          let _, ops, w = Prims.prim_row st p in
          push_prim st env p es;
          Emit.emits st ops;
          if w = Prims.Value then Prims.untag st Prims.N;
          jump_if st on l
      | None ->
          expr st env c false;
          Prims.untag st Prims.N;
          jump_if st on l)
(*e: function [[Expr.cond]] *)

(*s: function [[Expr.calls]] *)
(* n calls of the closure on top, an argument each, the last a tail call
 * if tail: the callee's code jumped to, its closure under the return
 * address (SP; LOAD 4). *)
and calls (st : Emit.state) (env : Emit.env) (n : int) (tail : bool) : unit =
  for i = 1 to n do
    if tail && i = n then begin
      replace_frame st env 2;
      Emit.emits st [ (Opcode.Sp, 0); (Opcode.Load, 4) ];
      Emit.field st 0;
      Emit.emit st Opcode.Jumpi 0
    end
    else Emit.call st
  done
(*e: function [[Expr.calls]] *)

(*s: function [[Expr.replace_frame]] *)
(* A tail call: the callee takes the caller's place. Its m words, on
 * top, go where the caller's n were, the deepest in the deepest's slot,
 * then the return address, on top; fp is the caller's caller's. *)
and replace_frame (st : Emit.state) (env : Emit.env) (m : int) : unit =
  let n = env.words in
  let deepest = -2 - n in
  match () with
  | _ when m <= n ->
      if m < n then
        Emit.emits st
          [ (Opcode.Local, Emit.ret_slot); (Opcode.Setlocal, deepest + m) ];
      for i = 1 to m do Emit.emit st Opcode.Setlocal (deepest + m - i) done;
      Emit.emit st Opcode.Leave 0;
      if m < n then Emit.emit st Opcode.Pop (n - m)
  | _ ->
      (* they go over the return address and fp, kept first above them,
       * with the new sp *)
      Emit.emits st [ (Opcode.Local, Emit.ret_slot); (Opcode.Fp, 0) ];
      if m - n > 1 then Emit.emit st Opcode.Sub (4 * (m - n - 1));
      Emit.emit st Opcode.Local Emit.fp_slot;
      for i = 0 to m do
        Emit.emits st
          [ (Opcode.Local, env.depth + i); (Opcode.Setlocal, deepest + i) ]
      done;
      Emit.emits st [ (Opcode.Setfp, 0); (Opcode.Setsp, 0) ]
(*e: function [[Expr.replace_frame]] *)

(*s: function [[Expr.bound]] *)
(* The value of e pushed, for a name: what the name is. self is the name
 * itself when e, a function, is recursive. *)
and bound (st : Emit.state) (env : Emit.env) (self : string) (e : Tree.expr)
    : Emit.var =
  let slot = Emit.Vlocal env.depth in
  match e with
  | Tree.Fun _ ->
      let xs, body = params e in
      let k = (Emit.new_label st, List.length xs) in
      let me =
        if self = "" then [] else [ (self, Emit.Vknown (k, Emit.Vself)) ] in
      let free = lambda st env me xs body (fst k) in
      make_closure st env
        (one_by_one st k "_f" [ ("_f", Emit.Vknown (k, Emit.Vself)) ])
        free;
      Emit.Vknown (k, slot)
  | _ ->
      expr st env e false;
      slot
(*e: function [[Expr.bound]] *)

(*s: function [[Expr.one_by_one]] *)
(* The code at field 0 of a known function's closure, which takes one
 * argument as any closure's: its own code, or when this takes more, fun
 * _e1 ... _en -> f _e1 ... _en, f being the name of the function
 * there. *)
and one_by_one (st : Emit.state) ((code, n) : Emit.known) (f : string)
    (me : (string * Emit.var) list) : string =
  if n = 1 then code
  else
    let l = Emit.new_label st in
    (match eta f n 1 [] with
     | Tree.Fun (x, _, b) -> ignore (lambda st (Emit.nowhere ()) me [ x ] b l)
     | _ -> ());
    l
(*e: function [[Expr.one_by_one]] *)

(*s: function [[Expr.make_closure]] *)
(* A closure pushed: its code, then the variables free in it. *)
and make_closure (st : Emit.state) (env : Emit.env) (code : string)
    (free : string list) : unit =
  Emit.emit_lab st Opcode.Const code;
  List.iteri (fun i y -> var st (Emit.pushn env (i + 1)) y) free;
  Prims.alloc st env.depth (List.length free + 1) 247
(*e: function [[Expr.make_closure]] *)

(*s: function [[Expr.lambda]] *)
(* The code of a function of the parameters xs, compiled apart, at the
 * label code; me, its own name, if any. The names it captured of those
 * around it, in their fields' order. *)
and lambda (st : Emit.state) (around : Emit.env)
    (me : (string * Emit.var) list) (xs : string list) (body : Tree.expr)
    (code : string) : string list =
  let saved = st.code in
  st.code <- [ Emit.Label code ];
  (*s: [[Expr.lambda()]] name the function *)
  st.names <- (code, st.current) :: st.names;
  (*e: [[Expr.lambda()]] name the function *)
  Emit.emit st Opcode.Enter 0;
  let vars = List.rev (List.mapi (fun i x -> (x, Emit.Varg i)) xs) @ me in
  let captured = ref [] in
  let words = List.length xs + 1 in
  let outer = around.vars @ around.outer in
  expr st { vars; outer; captured; depth = 0; words } body true;
  Emit.return st words;
  st.funs <- st.code @ st.funs;
  st.code <- saved;
  List.map fst !captured
(*e: function [[Expr.lambda]] *)

(*s: function [[Expr.cases]] *)
(* The cases of a match or a handler: the value in slot s, on top. *)
and cases (st : Emit.state) (env : Emit.env) (s : int) (cs : Tree.case list)
    (tail : bool) (failure : unit -> unit) : unit =
  let fin = Emit.new_label st in
  List.iter
    (fun (c : Tree.case) ->
      let next = Emit.new_label st in
      let a = { aslot = s; apath = [] } in
      test st c.cpat a next;
      let bs = bindings st c.cpat a in
      List.iter (fun (_, a) -> load st a) bs;
      let k = List.length bs in
      let vars = List.mapi (fun i (x, _) -> (x, Emit.Vlocal (s + 1 + i))) bs in
      let vars = List.rev vars @ env.vars in
      let cenv = { env with vars; depth = s + 1 + k } in
      (match c.cguard with
       | Some g ->
           let ok = Emit.new_label st in
           cond st cenv g true ok;
           if k > 0 then Emit.emit st Opcode.Pop k;
           Emit.emit_lab st Opcode.Jump next;
           Emit.label st ok
       | None -> ());
      expr st cenv c.cbody tail;
      slide st s k;
      Emit.emit_lab st Opcode.Jump fin;
      Emit.label st next)
    cs;
  failure ();
  Emit.label st fin
(*e: function [[Expr.cases]] *)
(*e: micro/compiler/Expr.ml *)
