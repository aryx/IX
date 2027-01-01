(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Compile.mli *)
(* Common's |||: an option's value, or a default *)
let ( ||| ) = Common.( ||| )

(*****************************************************************************)
(* From the tree to the stack machine *)
(*****************************************************************************)

(* where a name's value is: a slot of the frame, a field of the
 * closure, a global of a unit (its table, its index), a static block *)
type loc = Slot of Machine.slot | Env of int | Glob of Machine.sym * int
  | Static of Machine.sym
  | Erased  (* a parameter erased (Opti's erase): (), a capability's *)
(* a function whose code is known: that code, its arity, and which of
 * its parameters are erased ([] none: Opti's erase); the code takes the
 * others, a direct call passes them alone, its closure's code takes
 * them all (closure_entry) *)
type known = Machine.sym * int * bool list
(* a name's value, or a primitive (its name, its arity, its parameters
 * erased) *)
type binding = Loc of loc * known option | Ext of string * int * bool list

(* the values' table, as the types' (tglobals) *)
let globals : (string, binding) Hashtbl.t = Hashtbl.create 1024

type fn =
  { mutable code : Machine.ir list; mutable nslots : int; mutable next : int;
    mutable ntries : int }

(* The function being compiled: its code (emit's), its slots and its
 * handlers so far. One at a time, from start_fun to finish_fun: a
 * closure's own function is queued (dequeue), compiled after, so cur
 * is module state rather than a parameter of every function below *)
let cur = ref { code = []; nslots = 1; next = 1; ntries = 0 }
let emit i = (!cur).code <- i :: (!cur).code
(* the next slot free, the frame as many as were ever taken at once: a
 * match's clauses take theirs from the same place (match_cases), as
 * only one of them runs *)
let slot () : Machine.slot =
  let s = (!cur).next in
  (!cur).next <- s + 1;
  (!cur).nslots <- max (!cur).nslots (s + 1);
  s

(* a function's code begun, its frame of that many slots and handlers
 * so far; then made, its label and parameters' count *)
let start_fun nslots ntries =
  cur := { code = []; nslots = nslots; next = nslots; ntries = ntries }
let finish_fun (lab : Machine.sym) nparams =
  Machine.add_text
    (Machine.machine Opti.instruction lab nparams (!cur).nslots
       (Opti.branches (List.rev (!cur).code)))
(* the functions to compile, in their order: a queue as two lists, the
 * next ones and the ones added since, last first (TinyLibCore has no
 * Queue) *)
let queue : (unit -> unit) list ref = ref []
and queued : (unit -> unit) list ref = ref []
let enqueue f = queued := f :: !queued
let rec dequeue () =
  match !queue, !queued with
  | f :: rest, _ -> queue := rest; Some f
  | [], [] -> None
  | [], l -> queue := List.rev l; queued := []; dequeue ()
let nfuns = ref 0

let fun_label x =
  incr nfuns;
  (!Tree.unit_name ^ ".f" ^ string_of_int !nfuns ^ "_"
   ^ (String.map (fun c ->
          if (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
             || (c >= '0' && c <= '9') || c = '_'
          then c
          else '_')
        x))

let lookup env x =
  match Types.find_name env globals x with
  | Some b -> b
  | None -> Lexer.error ("unbound " ^ x)

let rec pat_vars = function
  | Tree.PAny | Tree.PConst _ -> []
  | Tree.PVar x -> [ x ]
  | Tree.PCon (_, ps) -> List.concat_map pat_vars ps
  | Tree.PTuple ps -> List.concat_map pat_vars ps
  | Tree.PRecord (fs, _, _) -> List.concat_map (fun (_, p) -> pat_vars p) fs
  | Tree.PExt _ -> []
  | Tree.PAlias (p, x) -> x :: pat_vars p
  | Tree.PAnnot (p, _) -> pat_vars p
  | Tree.POr (p, _) -> pat_vars p

(* the names free in e, each once, in their order *)
(* (Match and Try written apart: tiny-ml, which compiles this file too,
 * has no or-patterns with names) *)
let rec free bound e acc =
  let fr = free bound in
  let cases e cs =
    List.fold_left (fun acc (p, g, b) ->
      let bound = pat_vars p @ bound in
      free bound b (match g with Some g -> free bound g acc | None -> acc))
      (fr e acc) cs in
  match e with
  | Tree.Const _ -> acc
  | Tree.Var (x, _) ->
      if List.mem x bound || List.mem x acc then acc else acc @ [ x ]
  | Tree.Con (_, l) -> List.fold_left (fun acc e -> fr e acc) acc l
  | Tree.Tuple l -> List.fold_left (fun acc e -> fr e acc) acc l
  | Tree.App (f, l) -> List.fold_left (fun acc e -> fr e acc) acc (f :: l)
  | Tree.Fun (xs, b) -> free (xs @ bound) b acc
  | Tree.Let (r, bs, b) ->
      let vs = List.concat_map (fun (p, _) -> pat_vars p) bs in
      let acc =
        List.fold_left
          (fun acc (_, e) ->
             free (if r = Tree.Recursive then vs @ bound else bound) e acc)
          acc bs
      in
      free (vs @ bound) b acc
  | Tree.Match (e, cs) -> cases e cs
  | Tree.Try (e, cs) -> cases e cs
  | Tree.If (a, b, c) -> fr c (fr b (fr a acc))
  | Tree.Seq (a, b) -> fr b (fr a acc)
  | Tree.While (a, b) -> fr b (fr a acc)
  | Tree.For (x, a, b, _, body) -> free (x :: bound) body (fr b (fr a acc))
  | Tree.Record (fs, _) -> List.fold_left (fun acc (_, e) -> fr e acc) acc fs
  | Tree.With (e, fs, _, _) ->
      List.fold_left (fun acc (_, e) -> fr e acc) (fr e acc) fs
  | Tree.Dot (e, _, _) -> fr e acc
  | Tree.SetDot (e, _, _, v) -> fr v (fr e acc)
  | Tree.Annot (e, _) -> fr e acc

(* the free names a closure must hold: those of the enclosing function,
 * among the names free in it *)
let captured env names =
  List.filter (fun x ->
      match List.assoc_opt x env with
      | Some (Loc ((Slot _ | Env _), _)) -> true
      | _ -> false)
    names

(* a function's names: its closure's fields, then the others it names,
 * found now (the toplevel's table changes before its code is made) *)
let body_env env names fvs =
  List.mapi (fun j x ->
      x, match lookup env x with Loc (_, k) -> Loc (Env j, k) | b -> b)
    fvs
  @ List.filter_map
      (fun x -> if List.mem x fvs then None else Some (x, lookup env x))
      names

let rec refutable = function
  | Tree.PAny | Tree.PVar _ -> false
  | Tree.PAlias (p, _) -> refutable p
  | Tree.PAnnot (p, _) -> refutable p
  | Tree.PTuple ps -> List.exists refutable ps
  | Tree.PRecord (fs, _, _) -> List.exists (fun (_, p) -> refutable p) fs
  | Tree.PExt _ -> true
  | Tree.PCon (c, ps) ->
      let ci = Tree.find_con c in
      ci.nconst + ci.nblock > 1
      || (match ci.kind with Tree.KExn _ -> true | _ -> false)
      || List.exists refutable ps
  | Tree.PConst _ | Tree.POr _ -> true

(* the tests of p against the value in slot s, each jumping to fail;
 * its names bound to slots *)
let rec test acc s p fail =
  let check l = emit (Machine.Get s); List.iter emit l;
  emit (Machine.Jz fail) in
  let fields base ps acc =
    fst (List.fold_left (fun (acc, k) p ->
      (match p with
       | Tree.PAny -> acc
       | p ->
           let s' = slot () in
           emit (Machine.Get s); emit (Machine.Field k); emit (Machine.Set s');
           test acc s' p fail), k + 1)
      (acc, base) ps)
  in
  match p with
  | Tree.PAny -> acc
  | Tree.PVar x -> (x, Loc (Slot s, None)) :: acc
  | Tree.PAlias (p, x) -> test ((x, Loc (Slot s, None)) :: acc) s p fail
  | Tree.PAnnot (p, _) -> test acc s p fail
  | Tree.PExt _ -> invalid_arg "an extension, which Types refuses"
  | Tree.PConst (Tree.CInt n) ->
    check [ Machine.Imm (Machine.tagged n);
      Machine.Op (Machine.Cmp Machine.Eq) ]; acc
  | Tree.PConst (Tree.CChar n) ->
    check [ Machine.Imm (Machine.tagged n);
      Machine.Op (Machine.Cmp Machine.Eq) ]; acc
  | Tree.PConst (Tree.CStr str) ->
      check [ Machine.Addr (Machine.static_string str);
        Machine.CallC ("ml_equal", 2) ]; acc
  | Tree.PTuple ps -> fields 0 ps acc
  (* a record is a tuple: the fields not named are _ *)
  | Tree.PRecord (fs, idxs, n) ->
      let at = List.combine !idxs (List.map snd fs) in
      fields 0 (List.init !n (fun k -> List.assoc_opt k at ||| Tree.PAny)) acc
  | Tree.PCon (c, ps) ->
      let ci = Tree.find_con c in
      (match ci.kind with
       | Tree.KConst n ->
           if ci.nconst + ci.nblock > 1 then
             check [ Machine.Imm (Machine.tagged n);
               Machine.Op (Machine.Cmp Machine.Eq) ]
       | Tree.KBlock t ->
           if ci.nconst > 0 then
             (emit (Machine.Get s); emit (Machine.Op Machine.IsInt);
               emit (Machine.Jnz fail));
           if ci.nblock > 1 then
             check [ Machine.Op Machine.Tag; Machine.Imm (Machine.tagged t);
               Machine.Op (Machine.Cmp Machine.Eq) ]
       | Tree.KExn u ->
         check [ Machine.Field 0; Machine.Addr (Machine.exn_id u c);
           Machine.Op (Machine.Cmp Machine.Eq) ]);
      fields (match ci.kind with Tree.KExn _ -> 1 | _ -> 0) ps acc
  | Tree.POr (a, b) ->
      let other = Machine.label () and ok = Machine.label () in
      ignore (test acc s a other);
      emit (Machine.Jmp ok);
      emit (Machine.Label other);
      ignore (test acc s b fail);
      emit (Machine.Label ok);
      acc

(* A clause's head: the constructor it may match, of the type of ci, by
 * their number in a switch (Machine's Switch), or every value, or none
 * that a switch tells apart (a constant, an exception's). *)
type head = All | Cons of Tree.cinfo * int list | Other

let rec head p =
  match p with
  | Tree.PAny -> All
  | Tree.PVar _ -> All
  | Tree.PAlias (p, _) -> head p
  | Tree.PAnnot (p, _) -> head p
  | Tree.PCon (c, _) ->
      let ci = Tree.find_con c in
      (match ci.kind with
       | Tree.KConst n -> Cons (ci, [ n ])
       | Tree.KBlock t -> Cons (ci, [ ci.nconst + t ])
       | Tree.KExn _ -> Other)
  | Tree.POr (a, b) ->
      (match (head a, head b) with
       | Cons (ci, x), Cons (_, y) -> Cons (ci, x @ y)
       | Other, _ -> Other
       | _, Other -> Other
       | _ -> All)
  | _ -> Other

(* [switch s cases starts nomatch]: when the clauses' heads are the
 * constructors of a type of 4 or more (as mini-ml's Switch), a jump on
 * the value in slot s to the first clause that may match it, starts.(k)
 * clause k's label, or to nomatch, after the last clause. The clause
 * still tests its pattern, and its guard, and goes on to the next one
 * if they fail, as without a switch: the switch only skips the clauses
 * whose head cannot match. *)
let switch s cases (starts : Machine.label array) nomatch =
  let heads = List.map (fun (p, _, _) -> head p) cases in
  let ci =
    List.fold_left
      (fun acc h -> match h with Cons (ci, _) -> Some ci | _ -> acc)
      None heads
  in
  match ci with
  | Some (ci : Tree.cinfo)
    when Opti.on "switch" && ci.nconst + ci.nblock >= 4
         && not (List.exists (fun h -> match h with Other -> true | _ -> false) heads) ->
      let rec first k i hs =
        match hs with
        | [] -> nomatch
        | All :: _ -> starts.(i)
        | Cons (_, ks) :: _ when List.mem k ks -> starts.(i)
        | _ :: hs -> first k (i + 1) hs
      in
      emit (Machine.Get s);
      emit
        (Machine.Switch
           (ci.nconst, List.init (ci.nconst + ci.nblock) (fun k -> first k 0 heads)));
      true
  | _ -> false

(* whether e ends in a tuple of n, on each of its branches: a let of a
 * tuple's pattern then binds its parts, no block made (Opti's tuple;
 * micro-machine's step, its instruction's word, operand and next pc) *)
let rec tuple_tails n (e : Tree.expr) : bool =
  match e with
  | Tree.Tuple es -> List.length es = n
  | Tree.If (_, a, b) -> tuple_tails n a && tuple_tails n b
  | Tree.Seq (_, b) -> tuple_tails n b
  | Tree.Let (_, _, b) -> tuple_tails n b
  | _ -> false

(* x lsl k, lsr k or asr k, k a constant from 1 to 30: one instruction
 * (Opti's shift) *)
let shift_by p (args : Tree.expr list) : Machine.op option =
  match List.assoc_opt p
          [ "%lsl", Machine.Lsl; "%lsr", Machine.Lsr; "%asr", Machine.Asr ],
        args with
  | Some o, [ _; Tree.Const (Tree.CInt k) ]
    when Opti.on "shift" && k >= 1 && k <= 30 -> Some (Machine.Shift (o, k))
  | _ -> None

let match_failure () = emit (Machine.Addr (Machine.exn_const "Stdlib" "Match_failure"));
emit Machine.Raise

(* a primitive: an instruction, or a call of the runtime; a comparison
 * of integers inlined, the others the runtime's compare *)
let prim p n ty =
  let int_arg =
    match Types.repr ty with
    | Tree.TCon ("->", [ a; _ ]) ->
        (match Types.repr a with
         | Tree.TCon (("int" | "char" | "bool" | "unit"), []) -> true
         | _ -> false)
    | _ -> false
  in
  let rel r =
    if int_arg then emit (Machine.Op (Machine.Cmp r))
    else
      match r with
      | Machine.Eq -> emit (Machine.CallC ("ml_equal", 2))
      | Machine.Ne -> emit (Machine.CallC ("ml_equal", 2));
      emit (Machine.Op Machine.Not)
      | r ->
          (* compare's result r 0 is 0 r' compare's result *)
          emit (Machine.CallC ("ml_compare", 2));
          emit (Machine.Imm (Machine.tagged 0));
          emit (Machine.Op (Machine.Cmp (match r with
            | Machine.Lt -> Machine.Gt | Machine.Gt -> Machine.Lt
              | Machine.Le -> Machine.Ge | Machine.Ge -> Machine.Le | r -> r)))
  in
  let ops =
    [ "%add", Machine.Add; "%sub", Machine.Sub; "%mul", Machine.Mul; "%div",
      Machine.Div; "%mod", Machine.Mod;
              "%and", Machine.And; "%or", Machine.Or; "%xor", Machine.Xor;
              "%lsl", Machine.Lsl; "%lsr", Machine.Lsr;
              "%asr", Machine.Asr; "%neg", Machine.Neg; "%lnot", Machine.Lnot;
              "%not", Machine.Not ] in
  let rels =
    [ "%eq", Machine.Eq; "%neq", Machine.Ne; "%lt", Machine.Lt; "%le",
      Machine.Le; "%gt", Machine.Gt; "%ge", Machine.Ge ] in
  match p with
  | _ when List.mem_assoc p ops -> emit (Machine.Op (List.assoc p ops))
  | _ when List.mem_assoc p rels -> rel (List.assoc p rels)
  | "%physeq" -> emit (Machine.Op (Machine.Cmp Machine.Eq))
  | "%physneq" -> emit (Machine.Op (Machine.Cmp Machine.Ne))
  | "%ref" -> emit (Machine.Alloc (0, 1))
  | "%field0" -> emit (Machine.Field 0)
  | "%field1" -> emit (Machine.Field 1)
  | "%setfield0" -> emit (Machine.SetField 0);
  emit (Machine.Imm (Machine.tagged 0))
  | "%raise" -> emit Machine.Raise
  | "%identity" -> ()
  | "%ignore" -> emit Machine.Drop; emit (Machine.Imm (Machine.tagged 0))
  | _ when p.[0] = '%' -> Lexer.error ("unknown primitive " ^ p)
  | _ -> emit (Machine.CallC (p, n))

(* a closure: static, its symbol, when it captures nothing, else
 * built on the stack; each with its code's label and arity *)
type closure =
  | Closure_static of Machine.sym * known
  | Closure_pushed of known

(* x names an erased parameter *)
let erased_name env x =
  match Types.find_name env globals x with
  | Some (Loc (Erased, _)) -> true
  | _ -> false

(* How many of the stack's registers e takes, about (Sethi and Ullman's
 * count): a list computed right to left, as a block's fields and a
 * call's arguments, takes for each the values below it and its own.
 * A call spills what is below it, so its result is one. fields_block
 * reads it, so that a record of fields that are records or calls is
 * not built in registers it has not (old: by its number of fields
 * alone; the browser's screen, 11 fields, among them a record of 5, was
 * "an expression too deep"). *)
let rec need (e : Tree.expr) : int =
  match e with
  | Tree.Const _ | Tree.Var _ | Tree.Fun _ -> 1
  | Tree.Con (_, es) -> max 1 (pushed es)
  | Tree.Tuple es -> max 1 (pushed es)
  | Tree.Record (fs, order) ->
      if List.length !order <> List.length fs then pushed (List.map snd fs)
      else
        pushed (List.map snd
          (List.sort (fun (a, _) (b, _) -> compare a b)
             (List.combine !order (List.map snd fs))))
  | Tree.App (f, args) ->
      let p = pushed args in
      max p (List.length args + need f)
  | Tree.With (e, fs, _, n) ->
      let most = List.fold_left (fun k (_, v) -> max k (need v)) 1 fs in
      let k = need e in
      max k (!n - 1 + most)
  | Tree.Dot (e, _, _) -> need e
  | Tree.SetDot (e, _, _, v) -> let k = need v in max k (1 + need e)
  | Tree.Annot (e, _) -> need e
  | Tree.If (c, a, b) -> most [ c; a; b ]
  | Tree.Seq (a, b) -> most [ a; b ]
  | Tree.While (a, b) -> most [ a; b ]
  | Tree.For (_, a, b, _, body) ->
      let k = need a in
      let k = max k (1 + need b) in
      max k (2 + need body)
  | Tree.Let (_, binds, body) ->
      List.fold_left (fun k (_, v) -> max k (need v)) (need body) binds
  | Tree.Match (e, cases) -> cases_need (need e) cases
  | Tree.Try (e, cases) -> cases_need (need e) cases
(* (the needs one after the other: need reads the typer's refs) *)
and most (es : Tree.expr list) : int =
  List.fold_left (fun k e -> max k (need e)) 0 es
and cases_need (k : int) (cases : Tree.case list) : int =
  List.fold_left (fun k (_, guard, body) ->
    let g = match guard with Some g -> need g | None -> 0 in
    max k (max g (need body))) k cases
(* a list computed right to left: the last first, with nothing below it *)
and pushed (es : Tree.expr list) : int =
  let (_, most) =
    List.fold_left (fun (below, most) e -> below + 1, max most (below + need e))
      (0, 0) (List.rev es) in
  most

(* the functions that may be made where they are called, by their
 * label: their parameters, their body, the names it sees where it is defined,
 * and its size once made (made_size) *)
let inlines :
    (Machine.sym, string list * Tree.expr * (string * binding) list * int)
    Hashtbl.t =
  Hashtbl.create 64

(* Opti's inline: a function made where it is called. Its nodes, to keep
 * only small ones; a function or a handler in it counts as too many.
 * called f is what a call of f adds. *)
let rec size (called : string -> int) (e : Tree.expr) : int =
  let size = size called in
  let sum l = List.fold_left (fun n e -> n + size e) 1 l in
  let cases cs =
    List.fold_left (fun n (_, g, b) ->
      n + size b + (match g with Some g -> size g | None -> 0)) 0 cs in
  match e with
  | Tree.Const _ -> 1
  | Tree.Var _ -> 1
  | Tree.Con (_, l) -> sum l
  | Tree.Tuple l -> sum l
  | Tree.App (Tree.Var (f, _), l) -> called f + sum l + 1
  | Tree.App (f, l) -> sum (f :: l)
  | Tree.Let (_, bs, b) -> sum (b :: List.map snd bs)
  | Tree.Match (e, cs) -> 1 + size e + cases cs
  | Tree.If (a, b, c) -> sum [ a; b; c ]
  | Tree.Seq (a, b) -> sum [ a; b ]
  | Tree.While (a, b) -> sum [ a; b ]
  | Tree.For (_, a, b, _, c) -> sum [ a; b; c ]
  | Tree.Record (fs, _) -> sum (List.map snd fs)
  | Tree.With (e, fs, _, _) -> sum (e :: List.map snd fs)
  | Tree.Dot (e, _, _) -> sum [ e ]
  | Tree.SetDot (e, _, _, v) -> sum [ e; v ]
  | Tree.Annot (e, _) -> size e
  | Tree.Fun _ -> 1000
  | Tree.Try _ -> 1000

(* its nodes with those of the functions that will be made in it *)
let made_size (env : (string * binding) list) (e : Tree.expr) : int =
  size (fun f ->
      match List.assoc_opt f env with
      | Some (Loc (_, Some (lab, _, _))) -> (
          match Hashtbl.find_opt inlines lab with
          | Some (_, _, _, n) -> n
          | None -> 0)
      | _ -> 0) e

(* the most nodes: micro-machine's get and set have 31 to 35 *)
let inline_size = 35
(* and the most with those made in it: small functions that call small ones
 * multiply (the parser's expect has accept, which has peek and advance).
 * opti: tiny-ml built by t-IX, 16% less on the critical path, as there is
 * less code to compile and link (Parser.o is half as big); u-IX on t-IX
 * runs up to 0.8% more instructions.
 * old: no limit *)
let inline_made_size = 40

(* e ends by raising: an error's path, rarely run, which made where it
 * is called would only make the callers bigger (micro-machine's fail,
 * in each of its words' bounds checks, doubled its code) *)
let rec raises (e : Tree.expr) : bool =
  match e with
  | Tree.App (Tree.Var (x, _), _) ->
      List.mem x [ "raise"; "failwith"; "invalid_arg" ]
  | Tree.Seq (_, b) -> raises b
  | Tree.Let (_, _, b) -> raises b
  | Tree.Annot (e, _) -> raises e
  | _ -> false

(* the ones being made, so that none is made in itself *)
let inlining : Machine.sym list ref = ref []

(* e's value pushed *)
let rec value env e =
  match e with
  | Tree.Const (Tree.CInt n) -> emit (Machine.Imm (Machine.tagged n))
  | Tree.Const (Tree.CChar n) -> emit (Machine.Imm (Machine.tagged n))
  | Tree.Const (Tree.CStr s) -> emit (Machine.Addr (Machine.static_string s))
  | Tree.Var (x, _) -> var env x
  | Tree.Con (c, args) -> (
      match (Tree.find_con c).kind with
      | Tree.KConst n -> emit (Machine.Imm (Machine.tagged n))
      | Tree.KBlock t ->
          List.iter (value env) (List.rev args);
          emit (Machine.Alloc (t, List.length args))
      | Tree.KExn u when args = [] -> emit (Machine.Addr (Machine.exn_const u c))
      | Tree.KExn u ->
          List.iter (value env) (List.rev args);
          emit (Machine.Addr (Machine.exn_id u c));
          emit (Machine.Alloc (0, 1 + List.length args)))
  | Tree.Tuple es ->
      fields_block (pushed es) (List.map (fun e () -> value env e) es)
  (* a record is a tuple of its fields in their declaration's order,
   * evaluated as ocamlopt does, right to left *)
  | Tree.Record (fs, order) ->
      value env
        (Tree.Tuple
           (List.map snd
              (List.sort (fun (a, _) (b, _) -> compare a b)
                 (List.combine !order (List.map snd fs)))))
  (* the record copied first, kept in a slot (unless it is a variable,
   * read again for each field); then the fields, the new ones and the
   * copied ones, right to left as in a record *)
  | Tree.With (e, fs, idxs, n) ->
      let base = match e with
        | Tree.Var _ -> (fun () -> value env e)
        | _ ->
            value env e;
            let s = slot () in
            emit (Machine.Set s);
            (fun () -> emit (Machine.Get s)) in
      let given = List.combine !idxs (List.map snd fs) in
      fields_block (need (Tree.With (e, fs, idxs, n)))
        (List.init !n (fun k () ->
           match List.assoc_opt k given with
           | Some v -> value env v
           | None -> base (); emit (Machine.Field k)))
  | Tree.Dot (e, _, i) -> value env e; emit (Machine.Field !i)
  | Tree.SetDot (e, _, i, v) ->
      value env v; value env e; emit (Machine.SetField !i);
      emit (Machine.Imm (Machine.tagged 0))
  | Tree.Annot (e, _) -> value env e
  | Tree.App (f, args) -> ignore (app env f args false)
  | Tree.Fun (xs, b) ->
      (match closure env "fun" xs b with
       | Closure_static (sym, _) -> emit (Machine.Addr sym)
       | Closure_pushed _ -> ())
  | Tree.Let _ | Tree.Match _ | Tree.If _ | Tree.Seq _ -> control env e false
  | Tree.Try (b, cases) ->
      let k = (!cur).ntries in
      (!cur).ntries <- k + 1;
      let handler = Machine.label () and out = Machine.label () in
      emit (Machine.TryEnter (k, handler));
      value env b;
      emit (Machine.TryExit k);
      emit (Machine.Jmp out);
      emit (Machine.Label handler);
      emit (Machine.Catch k);
      let s = slot () in
      emit (Machine.Set s);
      (* no clause matches: raised again *)
      match_cases env s cases false
        (fun () -> emit (Machine.Get s); emit Machine.Raise);
      emit (Machine.Label out)
  | Tree.While (c, b) ->
      let top = Machine.label () and out = Machine.label () in
      emit (Machine.Label top); jump_when env c false out; value env b;
      emit Machine.Drop;
      emit (Machine.Jmp top); emit (Machine.Label out);
      emit (Machine.Imm (Machine.tagged 0))
  | Tree.For (x, a, b, up, body) ->
      value env a;
      let i = slot () in
      emit (Machine.Set i);
      value env b;
      let lim = slot () in
      emit (Machine.Set lim);
      let top = Machine.label () and out = Machine.label () in
      emit (Machine.Label top);
      emit (Machine.Get lim); emit (Machine.Get i);
      emit (Machine.Op (Machine.Cmp (if up then Machine.Gt else Machine.Lt)));
      emit (Machine.Jnz out);
      value ((x, Loc (Slot i, None)) :: env) body;
      emit Machine.Drop;
      emit (Machine.Imm (Machine.tagged 1)); emit (Machine.Get i);
      emit (Machine.Op (if up then Machine.Add else Machine.Sub));
      emit (Machine.Set i);
      emit (Machine.Jmp top);
      emit (Machine.Label out);
      emit (Machine.Imm (Machine.tagged 0))

(* e as a function's last: its value returned, or a call made a jump *)
(* A block of the fields given in their order, computed right to left
 * (ocamlopt's order): each on the stack of registers, then allocated
 * and filled. When they take more than the 11 registers (their [need]):
 * the block allocated first, blank, kept in a slot, each field stored
 * in it as it is computed (a process of tiny-kernel's, 12 fields; old:
 * past 11 fields alone) *)
and fields_block (needs : int) fields =
  let n = List.length fields in
  if n <= 11 && needs <= 11 then
    (List.iter (fun f -> f ()) (List.rev fields); emit (Machine.Alloc (0, n)))
  else begin
    emit (Machine.Blank (0, n));
    let s = slot () in
    emit (Machine.Set s);
    List.iteri (fun k f ->
      let k = n - 1 - k in
      f (); emit (Machine.Get s); emit (Machine.SetField k)) (List.rev fields);
    emit (Machine.Get s)
  end

and tail env e =
  match e with
  | Tree.App (f, args) -> if not (app env f args true) then emit Machine.Ret
  | Tree.Let _ | Tree.Match _ | Tree.If _ | Tree.Seq _ -> control env e true
  | _ -> value env e; emit Machine.Ret

(* [jump_when env c b l]: a jump to l when c is b, else on after it;
 * x && y and x || y, which Parser makes Ifs, as jumps on x then on y,
 * their bool never made (Opti's branch; without it, c's value then a
 * jump on it) *)
and jump_when env c b l =
  match c with
  | Tree.If (x, y, Tree.Con ("false", [])) when Opti.on "branch" ->
      if b then (
        let no = Machine.label () in
        jump_when env x false no; jump_when env y true l;
        emit (Machine.Label no))
      else (jump_when env x false l; jump_when env y false l)
  | Tree.If (x, Tree.Con ("true", []), y) when Opti.on "branch" ->
      if b then (jump_when env x true l; jump_when env y true l)
      else (
        let yes = Machine.label () in
        jump_when env x true yes; jump_when env y false l;
        emit (Machine.Label yes))
  | _ -> value env c; emit (if b then Machine.Jnz l else Machine.Jz l)

and control env e tl =
  let k env e = if tl then tail env e else value env e in
  match e with
  | Tree.Seq (a, b) -> value env a; emit Machine.Drop; k env b
  | Tree.If (c, a, b) ->
      let other = Machine.label () in
      jump_when env c false other;
      k env a;
      if tl then (emit (Machine.Label other); k env b)
      else (
        let out = Machine.label () in
        emit (Machine.Jmp out); emit (Machine.Label other); k env b;
        emit (Machine.Label out))
  | Tree.Let (r, bs, body) -> k (bind env r bs) body
  | Tree.Match (e, cases) ->
      value env e;
      let s = slot () in
      emit (Machine.Set s);
      match_cases env s cases tl match_failure
  | _ -> invalid_arg "control"

(* the clauses in order, each tests then its body; after an irrefutable
 * one, nothing. A switch first, maybe, to a clause's start: after the
 * test of its constructor, which the switch did, when the pattern is
 * one; the clause before, when it fails, goes to the test. *)
(* a tuple's parts each in its slot, from e's tuples (tuple_tails),
 * right to left as a tuple is made *)
and into env ss e =
  match e with
  | Tree.Tuple es ->
      List.iter2 (fun s e -> value env e; emit (Machine.Set s))
        (List.rev ss) (List.rev es)
  | Tree.If (c, a, b) ->
      let other = Machine.label () in
      let out = Machine.label () in
      jump_when env c false other;
      into env ss a;
      emit (Machine.Jmp out); emit (Machine.Label other);
      into env ss b;
      emit (Machine.Label out)
  | Tree.Seq (a, b) -> value env a; emit Machine.Drop; into env ss b
  | Tree.Let (r, bs, b) -> into (bind env r bs) ss b
  | _ -> invalid_arg "into"

and match_cases env s cases tl on_fail =
  let out = Machine.label () in
  let starts = Array.init (List.length cases) (fun _ -> Machine.label ())
  and nomatch = Machine.label () in
  let switched = switch s cases starts nomatch in
  let rec go i = function
    | [] -> if switched then emit (Machine.Label nomatch); on_fail ()
    | (p, g, body) :: rest ->
        (* (the clause's slots, its pattern's and its body's, free again
         * after it: a stale value left in one was a value, which the
         * collector scans as the frame's other slots) *)
        let mark = (!cur).next in
        let fail = Machine.label () in
        let env =
          match p with
          | Tree.PCon (c, ps) when switched ->
              ignore (test env s (Tree.PCon (c, List.map (fun _ -> Tree.PAny) ps)) fail);
              emit (Machine.Label starts.(i));
              test env s (Tree.PTuple ps) fail
          | _ ->
              if switched then emit (Machine.Label starts.(i));
              test env s p fail
        in
        Option.iter (fun g -> jump_when env g false fail) g;
        if tl then tail env body else (value env body; emit (Machine.Jmp out));
        (!cur).next <- mark;
        if refutable p || g <> None then (emit (Machine.Label fail); go (i + 1) rest)
  in
  go 0 cases;
  if not tl then emit (Machine.Label out)

and var env x =
  match lookup env x with
  | Loc (Slot s, _) -> emit (Machine.Get s)
  | Loc (Env j, _) -> emit (Machine.Get 0); emit (Machine.Field (2 + j))
  | Loc (Glob (t, g), _) -> emit (Machine.GetG (t, g))
  | Loc (Static sym, _) -> emit (Machine.Addr sym)
  | Loc (Erased, _) -> emit (Machine.Imm (Machine.tagged 0))
  | Ext (_, n, _) ->
      (* a primitive as a value: the function that applies it *)
      let xs = List.init n (fun i -> Printf.sprintf "%%e%d" i) in
      value env
        (Tree.Fun (xs, Tree.App (Tree.var x, List.map Tree.var xs)))

(* f args: a primitive, a known function's code called with its
 * arguments (Opti's known), or the closure applied to one at a time;
 * whether it ended in a tail call *)
and app env f args tl =
  let m = List.length args in
  (* the n = m - k arguments left, given to the closure on top (Opti's
   * apply: all at once, the code of a closure of arity n called with
   * them, nothing allocated; else one at a time, a partial closure
   * made for each but the last) *)
  let rest k =
    let n = m - k in
    if n >= 2 && Opti.on "apply" then emit (Machine.Call (Machine.Apply, n, tl))
    else
      for i = 1 to n do emit (Machine.Call (Machine.Indirect 0, 1, tl && i = n))
        done;
    tl && n > 0
  in
  (* the k first arguments but the erased ones (a name or a constant
   * left out, another computed for its effects and dropped), then the
   * others *)
  let args_in k erased =
    let first = List.filteri (fun i _ -> i < k) args
    and later = List.filteri (fun i _ -> i >= k) args in
    List.iter (value env) (List.rev later);
    List.iter (fun (i, a) ->
        if erased <> [] && List.nth erased i then
          (match a with
           | Tree.Var _ | Tree.Const _ | Tree.Con (_, []) -> ()
           | _ -> value env a; emit Machine.Drop)
        else value env a)
      (List.rev (List.mapi (fun i a -> i, a) first))
  in
  match f with
  | Tree.Var (x, ty) -> (
      match lookup env x with
      | Ext (p, 2, _) when m = 2 && shift_by p args <> None ->
          value env (List.hd args);
          emit (Machine.Op (Option.get (shift_by p args)));
          rest 2
      | Ext (p, n, er) when m >= n ->
          args_in n er; prim p (Types.passed n er) !ty; rest n
      | Loc (_, Some (lab, n, er))
        when m = n && Hashtbl.mem inlines lab && not (List.mem lab !inlining) ->
          inline env lab er args tl
      | Loc (_, Some (lab, n, er)) when Opti.on "known" && m >= n ->
          args_in n er;
          var env x;
          emit (Machine.Call (Machine.Direct lab, Types.passed n er,
                              tl && m = n));
          if m = n then tl else rest n
      | _ -> args_in m []; value env f; rest 0)
  | _ -> args_in m []; value env f; rest 0

(* Opti's inline: f's body where f is called, its names as where f is
 * defined. The arguments are evaluated as a call's, the last first,
 * into slots of the caller, free again after the body, as a clause's.
 * The values below held, as a call spills them, so that the body never
 * needs more registers than a call. In a tail position, the body's own
 * tail calls are tail calls.
 * opti: a parameter whose argument is a name of the caller is that
 * name, nothing stored, as a name never changes while the body runs:
 * u-IX's fact on t-IX 5% fewer instructions. A primitive's name too,
 * so that the body's calls of it are the primitive, inline, not a
 * closure called one argument at a time, which allocates
 * (micro-machine's arith m ( + ), at each addition).
 * old: every argument evaluated into a slot *)
and inline env lab er args tl =
  let xs, b, benv, _ = Hashtbl.find inlines lab in
  let named (a : Tree.expr) =
    match a with Tree.Var (y, _) -> Some (lookup env y) | _ -> None in
  let ps = List.mapi (fun i (x, a) ->
      x, a, (if er <> [] && List.nth er i then Some (Loc (Erased, None))
             else named a))
      (List.combine xs args) in
  let mark = (!cur).next in
  (* an erased parameter's argument left out or dropped, as a call's *)
  List.iter (fun (_, a, known) ->
      match known, a with
      | None, _ -> value env a
      | Some (Loc (Erased, _)), Tree.Var _ -> ()
      | Some (Loc (Erased, _)), Tree.Const _ -> ()
      | Some (Loc (Erased, _)), Tree.Con (_, []) -> ()
      | Some (Loc (Erased, _)), _ -> value env a; emit Machine.Drop
      | Some _, _ -> ())
    (List.rev ps);
  let params =
    List.fold_left (fun acc (x, _, known) ->
        match known with
        | Some l -> (x, l) :: acc
        | None ->
            let s = slot () in
            emit (Machine.Set s);
            (x, Loc (Slot s, None)) :: acc)
      [] ps
  in
  inlining := lab :: !inlining;
  if tl then tail (params @ benv) b
  else begin
    emit Machine.Hold;
    value (params @ benv) b;
    emit Machine.Unhold
  end;
  inlining := List.tl !inlining;
  (!cur).next <- mark;
  tl

(* let: the values in env, then their names *)
and bind env (r : Tree.rec_flag) bs =
  if r = Tree.Recursive then bind_rec env bs
  else
    List.concat_map (fun (p, e) ->
      match p, e with
      | Tree.PVar x, Tree.Fun (xs, b) -> (
          match closure env x xs b with
          | Closure_static (sym, k) -> [ x, Loc (Static sym, Some k) ]
          | Closure_pushed k ->
              let s = slot () in
              emit (Machine.Set s);
              [ x, Loc (Slot s, Some k) ])
      (* (an erased parameter's pattern, (caps : < ... >), the let
       * Parser makes of it: a name for (), no slot) *)
      | Tree.PAnnot (Tree.PVar x, _), Tree.Var (y, _) when erased_name env y ->
          [ x, Loc (Erased, None) ]
      | Tree.PAnnot (Tree.PAny, _), Tree.Var (y, _) when erased_name env y -> []
      (* (an annotated parameter, (m : t), the let Parser makes of it
       * and its %p: the parameter's own slot, no copy in another one,
       * which Machine.get on t-IX paid at each word) *)
      | Tree.PAnnot (Tree.PVar x, _), Tree.Var (y, _)
        when String.length y > 2 && String.sub y 0 2 = "%p" ->
          [ x, lookup env y ]
      | Tree.PAny, _ -> value env e; emit Machine.Drop; []
      | Tree.PTuple ps, _
        when Opti.on "tuple" && not (refutable p)
             && tuple_tails (List.length ps) e ->
          (* (the slots taken in order, not by a map, whose order is
           * the compiler's that compiled tiny-ml) *)
          let ss = List.fold_left (fun ss _ -> ss @ [ slot () ]) [] ps in
          into env ss e;
          let bs = ref [] in
          List.iter2 (fun s p -> bs := test !bs s p 0) ss ps;
          !bs
      | _ ->
          value env e; let s = slot () in emit (Machine.Set s); irrefutably s p)
            bs
    @ env

and irrefutably s p =
  if not (refutable p) then test [] s p 0
  else begin
    let fail = Machine.label () and ok = Machine.label () in
    let bs = test [] s p fail in
    emit (Machine.Jmp ok); emit (Machine.Label fail); match_failure ();
    emit (Machine.Label ok);
    bs
  end

(* a function: its code compiled later; its closure static without
 * free variables (Opti's static), else allocated *)
and closure env name xs b =
  let lab = fun_label name and n = List.length xs in
  let er = Opti.erased_of xs in
  let names = free [] (Tree.Fun (xs, b)) [] in
  let fvs = captured env names in
  let benv = body_env env names fvs in
  if Opti.on "inline" && fvs = [] && size (fun _ -> 0) b <= inline_size
     && not (raises b)
  then begin
    let n = made_size benv b in
    if n <= inline_made_size then Hashtbl.replace inlines lab (xs, b, benv, n)
  end;
  enqueue (fun () -> compile_fun lab xs er benv b);
  let entry = closure_entry lab n er in
  if fvs = [] && Opti.on "static" then
    Closure_static (Machine.static_closure entry n, (lab, n, er))
  else begin
    alloc_closure env entry n fvs;
    Closure_pushed (lab, n, er)
  end

(* the code a closure of the function lab runs: lab, or, with
 * parameters erased, Opti.erasing_entry()'s, lab_w *)
and closure_entry lab n er =
  if er = [] then lab
  else begin
    let w = lab ^ "_w" in
    enqueue (fun () ->
        start_fun (1 + n) 0;
        List.iter emit (Opti.erasing_entry lab n er);
        finish_fun w n);
    w
  end

(* (more than eight names: the block made blank, then each field set
 * through a slot of the frame, so that the names are not all in
 * registers at once) *)
and alloc_closure env lab n fvs =
  if List.length fvs <= 8 then begin
    List.iter (var env) (List.rev fvs);
    emit (Machine.Addr lab);
    emit (Machine.Addr (Machine.entry n lab));
    emit (Machine.Alloc (Machine.closure_tag, 2 + List.length fvs))
  end
  else begin
    let s = slot () in
    let field k push = push (); emit (Machine.Get s);
    emit (Machine.SetField k) in
    emit (Machine.Blank (Machine.closure_tag, 2 + List.length fvs));
    emit (Machine.Set s);
    field 0 (fun () -> emit (Machine.Addr (Machine.entry n lab)));
    field 1 (fun () -> emit (Machine.Addr lab));
    List.iteri (fun j y -> field (2 + j) (fun () -> var env y)) fvs;
    emit (Machine.Get s)
  end

(* let rec: static if the functions need nothing but each other (Opti's
 * static); else their closures allocated, then those that name a later
 * one patched *)
and bind_rec env bs =
  let fs =
    List.map
      (function
        | Tree.PVar x, Tree.Fun (xs, b) -> x, xs, b
        | _ -> Lexer.error "let rec: only functions")
      bs
  in
  let labs = List.map (fun (x, xs, _) ->
      let lab = fun_label x and n = List.length xs
      and er = Opti.erased_of xs in
      (lab, n, er), closure_entry lab n er) fs in
  let statics =
    List.map2
      (fun (x, _, _) (k, entry) ->
        x, Loc (Static (Machine.closure_sym entry), Some k))
      fs labs
    @ env
  in
  let namess = List.map (fun (_, xs, b) -> free [] (Tree.Fun (xs, b)) []) fs in
  if Opti.on "static"
     && List.for_all (fun names -> captured statics names = []) namess
  then begin
    List.iter2 (fun ((_, xs, b), names) ((lab, n, er), entry) ->
      ignore (Machine.static_closure entry n);
      let benv = body_env statics names [] in
      enqueue (fun () -> compile_fun lab xs er benv b))
      (List.combine fs namess) labs;
    statics
  end
  else begin
    let slots = List.map (fun _ -> slot ()) fs in
    let env =
      List.map2 (fun (x, _, _) ((k, _), s) -> x, Loc (Slot s, Some k))
        fs (List.combine labs slots)
      @ env
    in
    let names = List.map (fun (x, _, _) -> x) fs in
    let fvss = List.map (captured env) namess in
    List.iteri (fun i ((_, xs, b), fvs) ->
      let (lab, n, er), entry = List.nth labs i in
      let benv = body_env env (List.nth namess i) fvs in
      enqueue (fun () -> compile_fun lab xs er benv b);
      alloc_closure env entry n fvs;
      emit (Machine.Set (List.nth slots i))) (List.combine fs fvss);
    fvss |> List.iteri (fun i fvs ->
      fvs |> List.iteri (fun j y ->
        let rec index k = function
          | [] -> None
          | z :: l -> if z = y then Some k else index (k + 1) l in
        match index 0 names with
        | Some m when m >= i ->
            emit (Machine.Get (List.nth slots m));
            emit (Machine.Get (List.nth slots i));
            emit (Machine.SetField (2 + j))
        | _ -> ()));
    env
  end

(* a function's code: its parameters but the erased ones in its slots,
 * the erased ones () *)
and compile_fun lab xs er benv b =
  inlining := [ lab ];
  let kept = List.filteri (fun i _ -> er = [] || not (List.nth er i)) xs in
  let gone = List.filteri (fun i _ -> er <> [] && List.nth er i) xs in
  start_fun (1 + List.length kept) 0;
  let env =
    List.rev (List.mapi (fun i x -> x, Loc (Slot (i + 1), None)) kept)
    @ List.map (fun x -> x, Loc (Erased, None)) gone @ benv in
  tail env b;
  finish_fun lab (List.length kept)

(* ml_curry<n>_<k>: a closure of arity n given its k+1-th argument; a
 * block [the next one; the closure; the k arguments...], or the call *)
let curry_fun n k =
  start_fun 2 0;
  emit (Machine.Get 1);
  for i = k downto 1 do emit (Machine.Get 0); emit (Machine.Field (1 + i)) done;
  emit (Machine.Get 0);
  if k > 0 then emit (Machine.Field 1);
  if k < n - 1 then (
    emit (Machine.Addr (Machine.curry n (k + 1)));
    emit (Machine.Alloc (Machine.closure_tag, k + 3));
    emit Machine.Ret)
  else emit (Machine.Call (Machine.Indirect 1, n, true));
  finish_fun (Machine.curry n k) 1
