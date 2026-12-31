(*s: micro/compiler/Parser.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The parser of u-ML: a file's tokens to its items, following
 * micro/docs/language.md's grammar. It is recursive descent with
 * backtracking, a PEG written by hand: the helpers at the top (accept,
 * expect, sep_by, items) are the PEG's primitives, and each rule of the
 * grammar is a function. u-ML has no operators of its own, so a
 * library of combinators would read worse than these functions
 * (notes/notes_language_choice.md). The sugar the parser removes is
 * listed in Tree. Errors raise Lexer.Error.
 *
 * dropped:
 * Of tiny-ml's language (TinyML's Parser): interfaces, an .mli beside
 * the .ml (a name ending in _ is its module's own instead, language.md);
 * open and module aliases; function, as and downto; array literals.
 *)
(*s: type [[Parser.role]] *)
(* What a name is, for the editor (Ide): a definition of the module, a
 * parameter, a local, a field, a type, or a global, bound in no scope
 * around it. *)
type role = Defined | Param | Local | Field | Type | Global
(*e: type [[Parser.role]] *)

(*s: type [[Parser.state]] *)
type state = {
  toks : Lexer.t array;
  mutable p : int;
  pfile : string;
  (*s: [[Parser.state]] fields for the editor *)
  (* what the editor wants (notes()), when noting: each name read, its
   * role, and the token where it is bound, -1 for a global; the names
   * bound around the one read, the role that a pattern's names take *)
  noting : bool;
  mutable notes : (int * role * int) list;
  mutable scope : (string * role * int) list;
  mutable binder : role;
  (*e: [[Parser.state]] fields for the editor *)
}
(*e: type [[Parser.state]] *)

(*****************************************************************************)
(* The helpers: the PEG's few primitives *)
(*****************************************************************************)

(*s: functions [[Parser]] current token *)
let peek (st : state) : Lexer.token = st.toks.(st.p).tok
let peek2 (st : state) : Lexer.token =
  if st.p + 1 < Array.length st.toks then st.toks.(st.p + 1).tok else Lexer.Eof
let line (st : state) : int = st.toks.(st.p).tline
let advance (st : state) : unit = st.p <- st.p + 1
(*e: functions [[Parser]] current token *)

(*s: function [[Parser.error]] *)
let error (st : state) (msg : string) : 'a =
  raise (Lexer.Error (st.pfile, line st, msg ^ ", at " ^ Lexer.show (peek st)))
(*e: function [[Parser.error]] *)

(*s: functions [[Parser]] accept and expect *)
let is (st : state) (k : string) : bool = peek st = Lexer.Kw k

let accept (st : state) (k : string) : bool = is st k && (advance st; true)

let expect (st : state) (k : string) : unit =
  if not (accept st k) then error st (k ^ " expected")
(*e: functions [[Parser]] accept and expect *)

(*s: function [[Parser.take]] *)
(* [take st f what]: the value f finds in the token, which is passed;
 * else what expected. *)
let take (st : state) (f : Lexer.token -> 'a option) (what : string) : 'a =
  match f (peek st) with
  | Some x -> advance st; x
  | None -> error st (what ^ " expected")
(*e: function [[Parser.take]] *)

(*s: functions [[Parser]] values of the tokens *)
(* The tokens' values, for take. *)
let lid_of (t : Lexer.token) : string option =
  match t with Lexer.Lid s -> Some s | _ -> None
let kw_of (t : Lexer.token) : string option =
  match t with Lexer.Kw k -> Some k | _ -> None
let tvar_of (t : Lexer.token) : string option =
  match t with Lexer.Tvar v -> Some v | _ -> None
let int_of (t : Lexer.token) : int option =
  match t with Lexer.Int n -> Some n | _ -> None
let string_of (t : Lexer.token) : string option =
  match t with Lexer.String s -> Some s | _ -> None
(*e: functions [[Parser]] values of the tokens *)

(*s: functions [[Parser]] names *)
let lid (st : state) : string = take st lid_of "a name"

(* The name of a definition: not another module's, M.x. *)
let own_lid (st : state) : string =
  match peek st with
  | Lexer.Lid s when String.contains s '.' -> error st "a plain name expected"
  | _ -> lid st
(*e: functions [[Parser]] names *)

(*s: functions [[Parser]] notes for the editor *)
(* [note st r at]: the name just read noted, its role r, bound at the
 * token at; a definition is bound to itself. *)
let note (st : state) (r : role) (at : int) : unit =
  if st.noting then st.notes <- (st.p - 1, r, at) :: st.notes

(* [bind_at st x r i]: the name x of the token i bound, as an r. *)
let bind_at (st : state) (x : string) (r : role) (i : int) : unit =
  if st.noting then begin
    st.notes <- (i, r, i) :: st.notes;
    st.scope <- (x, r, i) :: st.scope
  end

(* [bind st x r]: the name x just read bound. *)
let bind (st : state) (x : string) (r : role) : unit =
  bind_at st x r (st.p - 1)

let rec bound (x : string) (l : (string * role * int) list) : role * int =
  match l with
  | [] -> (Global, -1)
  | (y, r, at) :: rest -> if y = x then (r, at) else bound x rest

(* [use st x]: the name x just read, in an expression. *)
let use (st : state) (x : string) : unit =
  if st.noting then
    let r, at = bound x st.scope in
    note st r at

(* [scoped st f]: f's value, the names that f bound forgotten after. *)
let scoped (st : state) (f : unit -> 'a) : 'a =
  let s = st.scope in
  let x = f () in
  st.scope <- s;
  x
(*e: functions [[Parser]] notes for the editor *)

(*s: function [[Parser.starts]] *)
(* Whether an argument of a constructor or of a function may start here:
 * a literal, a name, or one of the keywords kws. *)
let starts (st : state) (kws : string list) : bool =
  match peek st with
  | Lexer.Int _ | Lexer.Char _ | Lexer.String _ | Lexer.Lid _ | Lexer.Uid _ ->
      true
  | Lexer.Kw k -> List.mem k kws
  | _ -> false
(*e: function [[Parser.starts]] *)

(*s: functions [[Parser]] repetitions *)
(* [sep_by st sep p]: p { sep p }, one or more, as a list. *)
let rec sep_by (st : state) (sep : string) (p : state -> 'a) : 'a list =
  let x = p st in
  if accept st sep then x :: sep_by st sep p else [ x ]

(* [items st sep close p]: { p sep } close, after the list's opening,
 * its last sep optional. *)
let rec items (st : state) (sep : string) (close : string) (p : state -> 'a)
    : 'a list =
  if accept st close then []
  else
    let x = p st in
    if accept st sep then x :: items st sep close p
    else (expect st close; [ x ])
(*e: functions [[Parser]] repetitions *)

(*****************************************************************************)
(* Types *)
(*****************************************************************************)

(*s: functions [[Parser]] types *)
let rec ty (st : state) : Tree.ty =
  let t = ttuple st in
  if accept st "->" then Tree.Tyarrow (t, ty st) else t

and ttuple (st : state) : Tree.ty =
  match sep_by st "*" tapp with [ t ] -> t | ts -> Tree.Tytuple ts
(*e: functions [[Parser]] types *)

(*s: function [[Parser.tapp]] *)
and tapp (st : state) : Tree.ty =
  let t =
    match peek st with
    | Lexer.Kw "(" -> (
        advance st;
        let ts = sep_by st "," ty in
        expect st ")";
        match ts with [ t ] -> t | _ -> Tree.Tycon (tname st, ts))
    | Lexer.Tvar v ->
        advance st;
        Tree.Tyvar v
    | _ -> Tree.Tycon (tname st, [])
  in
  tsuffix st t
(*e: function [[Parser.tapp]] *)

(*s: functions [[Parser]] type suffix and name *)
and tsuffix (st : state) (t : Tree.ty) : Tree.ty =
  match peek st with
  | Lexer.Lid _ -> tsuffix st (Tree.Tycon (tname st, [ t ]))
  | _ -> t

and tname (st : state) : string =
  let t = take st lid_of "a type" in
  note st Type (-1);
  t
(*e: functions [[Parser]] type suffix and name *)

(*****************************************************************************)
(* Patterns *)
(*****************************************************************************)

(*s: function [[Parser.args_of]] *)
let args_of (p : Tree.pat) : Tree.pat list =
  match p with Tree.Ptuple ps -> ps | _ -> [ p ]
(*e: function [[Parser.args_of]] *)

(*s: functions [[Parser]] pattern levels *)
let rec pattern (st : state) : Tree.pat =
  let p = ptuple st in
  if accept st "|" then Tree.Por (p, pattern st) else p

and ptuple (st : state) : Tree.pat =
  match sep_by st "," plist with [ p ] -> p | ps -> Tree.Ptuple ps

and plist (st : state) : Tree.pat =
  let p = papp st in
  if accept st "::" then Tree.Pconstr ("::", [ p; plist st ]) else p
(*e: functions [[Parser]] pattern levels *)

(*s: function [[Parser.papp]] *)
and papp (st : state) : Tree.pat =
  match peek st with
  | Lexer.Uid c ->
      advance st;
      if starts st [ "_"; "("; "["; "true"; "false"; "-" ] then
        Tree.Pconstr (c, args_of (patom st))
      else Tree.Pconstr (c, [])
  | _ -> patom st
(*e: function [[Parser.papp]] *)

(*s: function [[Parser.patom]] *)
and patom (st : state) : Tree.pat =
  let t = peek st in
  advance st;
  match t with
  | Lexer.Kw "_" -> Tree.Pany
  | Lexer.Lid x when not (String.contains x '.') ->
      bind st x st.binder;
      Tree.Pvar x
  | Lexer.Int n -> Tree.Pint n
  | Lexer.Char c -> Tree.Pchar c
  | Lexer.String s -> Tree.Pstring s
  | Lexer.Kw "-" -> Tree.Pint (- (take st int_of "a number"))
  | Lexer.Kw "true" -> Tree.Pconstr ("true", [])
  | Lexer.Kw "false" -> Tree.Pconstr ("false", [])
  | Lexer.Uid c -> Tree.Pconstr (c, [])
  | Lexer.Kw "(" ->
      if accept st ")" then Tree.Pconstr ("()", [])
      else
        let p = pattern st in
        let p = if accept st ":" then Tree.Ptyped (p, ty st) else p in
        expect st ")";
        p
  | Lexer.Kw "[" ->
      List.fold_right
        (fun p l -> Tree.Pconstr ("::", [ p; l ]))
        (items st ";" "]" pattern) (Tree.Pconstr ("[]", []))
  | _ ->
      st.p <- st.p - 1;
      error st "a pattern expected"
(*e: function [[Parser.patom]] *)

(*****************************************************************************)
(* Expressions *)
(*****************************************************************************)

(*s: functions [[Parser]] fresh names *)
let fresh_ : int ref = ref 0

let fresh_name () : string =
  incr fresh_;
  "_p" ^ string_of_int !fresh_

let unit_expr : Tree.expr = Tree.Constr ("()", [])
(*e: functions [[Parser]] fresh names *)

(*s: function [[Parser.lambda]] *)
(* [lambda params body ln]: fun p1 ... pn -> body, each parameter that
 * is not a name matched. *)
let rec lambda (params : (Tree.pat * Tree.ty option) list) (body : Tree.expr)
    (ln : int) : Tree.expr =
  match params with
  | [] -> body
  | (Tree.Pvar x, t) :: rest -> Tree.Fun (x, t, lambda rest body ln)
  | (Tree.Pany, t) :: rest -> Tree.Fun ("_", t, lambda rest body ln)
  | (p, t) :: rest ->
      let x = fresh_name () in
      let body = lambda rest body ln in
      let case : Tree.case = { cpat = p; cguard = None; cbody = body } in
      Tree.Fun (x, t, Tree.Match (Tree.Var x, [ case ], ln))
(*e: function [[Parser.lambda]] *)

(*s: constant [[Parser.levels]] *)
(* The binary operators by level, the loosest first, each level's
 * associativity: right (true) or left. *)
let levels : (string list * bool) list =
  [ ([ "||" ], true); ([ "&&" ], true);
    ([ "="; "<>"; "<"; ">"; "<="; ">="; "=="; "!="; "|>" ], false);
    ([ "@"; "^" ], true); ([ "::" ], true); ([ "+"; "-" ], false);
    ([ "*"; "/"; "mod"; "land"; "lor"; "lxor" ], false);
    ([ "lsl"; "lsr"; "asr" ], true) ]
(*e: constant [[Parser.levels]] *)

(*s: function [[Parser.binary]] *)
let binary (op : string) (a : Tree.expr) (b : Tree.expr) : Tree.expr =
  match op with
  | "&&" -> Tree.If (a, b, Tree.Constr ("false", []))
  | "||" -> Tree.If (a, Tree.Constr ("true", []), b)
  | "::" -> Tree.Constr ("::", [ a; b ])
  | "|>" -> (
      (* x |> g a is the call g a x, not a closure g a applied to x *)
      match b with
      | Tree.Apply (g, args) -> Tree.Apply (g, args @ [ a ])
      | _ -> Tree.Apply (b, [ a ]))
  | _ -> Tree.Apply (Tree.Var op, [ a; b ])
(*e: function [[Parser.binary]] *)

(*s: functions [[Parser]] name of a value *)
let is_operator (k : string) : bool =
  k = ":=" || k = "!" || List.exists (fun (ops, _) -> List.mem k ops) levels

(* The name defined, x or ( + ). *)
let value_name (st : state) : string =
  if accept st "(" then
    let op = take st kw_of "an operator" in
    expect st ")";
    op
  else own_lid st
(*e: functions [[Parser]] name of a value *)

(*s: function [[Parser.expr]] *)
let rec expr (st : state) : Tree.expr =
  let e = exprnoseq st in
  if accept st ";" && starts_expr st then Tree.Seq (e, expr st) else e
(*e: function [[Parser.expr]] *)

(*s: function [[Parser.starts_expr]] *)
and starts_expr (st : state) : bool =
  match peek st with
  | Lexer.Eof -> false
  | Lexer.Kw k ->
      not (List.mem k [ ")"; "]"; "}"; "end"; "done"; "in"; "|"; "then";
                        "else"; "with"; ";"; "and"; "do"; "to"; "downto" ])
  | _ -> true
(*e: function [[Parser.starts_expr]] *)

(*s: function [[Parser.exprnoseq]] *)
and exprnoseq (st : state) : Tree.expr =
  let ln = line st in
  match peek st with
  | Lexer.Kw "let" ->
      advance st;
      let_in st ln
  | Lexer.Kw "fun" ->
      advance st;
      scoped st (fun () ->
          let params = fun_params st in
          expect st "->";
          lambda params (expr st) ln)
  | Lexer.Kw "match" ->
      advance st;
      let e = expr st in
      expect st "with";
      Tree.Match (e, cases st, ln)
  | Lexer.Kw "try" ->
      advance st;
      let e = expr st in
      expect st "with";
      Tree.Try (e, cases st, ln)
  | Lexer.Kw "if" ->
      advance st;
      let c = expr st in
      expect st "then";
      let a = exprnoseq st in
      let b = if accept st "else" then exprnoseq st else unit_expr in
      Tree.If (c, a, b)
  | _ -> assign st
(*e: function [[Parser.exprnoseq]] *)

(*s: function [[Parser.assign]] *)
and assign (st : state) : Tree.expr =
  let e = tuple st in
  match () with
  | _ when accept st ":=" -> Tree.Apply (Tree.Var ":=", [ e; exprnoseq st ])
  | _ when accept st "<-" -> (
      let v = exprnoseq st in
      match e with
      | Tree.Field (r, f) -> Tree.Setfield (r, f, v)
      | Tree.Apply (Tree.Var "Array.get", [ a; i ]) ->
          Tree.Apply (Tree.Var "Array.set", [ a; i; v ])
      | _ -> error st "<- of what is not a field nor an array's element")
  | _ -> e
(*e: function [[Parser.assign]] *)

(*s: function [[Parser.tuple]] *)
and tuple (st : state) : Tree.expr =
  match sep_by st "," (fun st -> binop st levels) with
  | [ e ] -> e
  | es -> Tree.Tuple es
(*e: function [[Parser.tuple]] *)

(*s: function [[Parser.binop]] *)
and binop (st : state) (lv : (string list * bool) list) : Tree.expr =
  match lv with
  | [] -> unary st
  | (ops, right) :: tighter ->
      (* opti: more, args and dotted's more are closures, not functions
       * of st and the rest: each turn passes one argument where a
       * function's took five. The parser's hottest loops (every
       * expression goes through binop's 8 levels); as functions, the
       * boot ran 0.5% more instructions. *)
      let rec more (a : Tree.expr) : Tree.expr =
        match peek st with
        | Lexer.Kw k when List.mem k ops ->
            advance st;
            if right then binary k a (binop st lv)
            else more (binary k a (binop st tighter))
        | _ -> a
      in
      more (binop st tighter)
(*e: function [[Parser.binop]] *)

(*s: function [[Parser.unary]] *)
and unary (st : state) : Tree.expr =
  if accept st "-" then
    match unary st with
    | Tree.Int n -> Tree.Int (-n)
    | e -> Tree.Apply (Tree.Var "~-", [ e ])
  else app st
(*e: function [[Parser.unary]] *)

(*s: function [[Parser.app]] *)
and app (st : state) : Tree.expr =
  match peek st with
  | Lexer.Uid c ->
      advance st;
      if starts_atom st then
        match prefix st with
        | Tree.Tuple es -> Tree.Constr (c, es)
        | e -> Tree.Constr (c, [ e ])
      else Tree.Constr (c, [])
  | _ ->
      let f = prefix st in
      let rec args () : Tree.expr list =
        if starts_atom st then
          let a = prefix st in
          a :: args ()
        else []
      in
      match args () with [] -> f | xs -> Tree.Apply (f, xs)
(*e: function [[Parser.app]] *)

(*s: function [[Parser.starts_atom]] *)
and starts_atom (st : state) : bool =
  starts st [ "("; "["; "{"; "true"; "false"; "begin"; "!"; "while"; "for" ]
(*e: function [[Parser.starts_atom]] *)

(*s: functions [[Parser]] prefix and dotted *)
and prefix (st : state) : Tree.expr =
  if accept st "!" then Tree.Apply (Tree.Var "!", [ prefix st ]) else dotted st

(* An atom, then its .x, .(i) and .[i]. *)
and dotted (st : state) : Tree.expr =
  let rec more (e : Tree.expr) : Tree.expr =
    match () with
    | _ when not (accept st ".") -> e
    | _ when accept st "(" ->
        let i = block st ")" in
        more (Tree.Apply (Tree.Var "Array.get", [ e; i ]))
    | _ when accept st "[" ->
        let i = block st "]" in
        more (Tree.Apply (Tree.Var "String.get", [ e; i ]))
    | _ -> more (Tree.Field (e, field_name st))
  in
  more (atom st)
(*e: functions [[Parser]] prefix and dotted *)

(*s: function [[Parser.block]] *)
(* [block st close]: e close, () when e is empty. *)
and block (st : state) (close : string) : Tree.expr =
  let e = if is st close then unit_expr else expr st in
  expect st close;
  e
(*e: function [[Parser.block]] *)

(*s: function [[Parser.atom]] *)
and atom (st : state) : Tree.expr =
  let t = peek st in
  advance st;
  match t with
  | Lexer.Int n -> Tree.Int n
  | Lexer.Char c -> Tree.Char c
  | Lexer.String s -> Tree.String s
  | Lexer.Lid x ->
      use st x;
      Tree.Var x
  | Lexer.Kw "true" -> Tree.Constr ("true", [])
  | Lexer.Kw "false" -> Tree.Constr ("false", [])
  | Lexer.Uid c -> Tree.Constr (c, [])
  | Lexer.Kw "(" -> (
      if accept st ")" then unit_expr
      else
        match (peek st, peek2 st) with
        | Lexer.Kw op, Lexer.Kw ")" when is_operator op ->
            advance st;
            advance st;
            Tree.Var op
        | _ ->
            let e = expr st in
            let e = if accept st ":" then Tree.Annot (e, ty st) else e in
            expect st ")";
            e)
  | Lexer.Kw "begin" -> block st "end"
  | Lexer.Kw "[" ->
      List.fold_right
        (fun e l -> Tree.Constr ("::", [ e; l ]))
        (items st ";" "]" exprnoseq) (Tree.Constr ("[]", []))
  | Lexer.Kw "{" -> record st
  | Lexer.Kw "while" ->
      let c = expr st in
      expect st "do";
      Tree.While (c, block st "done")
  | Lexer.Kw "for" ->
      let i = own_lid st in
      let at = st.p - 1 in
      expect st "=";
      let a = expr st in
      expect st "to";
      let b = expr st in
      expect st "do";
      scoped st (fun () ->
          bind_at st i Local at;
          Tree.For (i, a, b, block st "done"))
  | _ ->
      st.p <- st.p - 1;
      error st "an expression expected"
(*e: function [[Parser.atom]] *)

(*s: functions [[Parser]] records *)
and record (st : state) : Tree.expr =
  if peek2 st = Lexer.Kw "with" then
    let r = atom st in
    expect st "with";
    Tree.With (r, items st ";" "}" field)
  else Tree.Record (items st ";" "}" field)

(* x = e, or x alone for x = x. *)
and field (st : state) : string * Tree.expr =
  let f = field_name st in
  if accept st "=" then (f, exprnoseq st) else (f, Tree.Var f)

and field_name (st : state) : string =
  let f = lid st in
  note st Field (-1);
  f
(*e: functions [[Parser]] records *)

(*s: functions [[Parser]] cases *)
and cases (st : state) : Tree.case list =
  ignore (accept st "|");
  sep_by st "|" case

and case (st : state) : Tree.case =
  scoped st (fun () ->
      st.binder <- Local;
      let p = pattern st in
      let g = if accept st "when" then Some (expr st) else None in
      expect st "->";
      ({ cpat = p; cguard = g; cbody = expr st } : Tree.case))
(*e: functions [[Parser]] cases *)

(*s: function [[Parser.fun_params]] *)
and fun_params (st : state) : (Tree.pat * Tree.ty option) list =
  if is st "->" || is st "=" || is st ":" then []
  else
    let () = st.binder <- Param in
    let p =
      match patom st with
      | Tree.Ptyped (p, t) -> (p, Some t)
      | Tree.Pconstr ("()", []) ->
          (Tree.Pconstr ("()", []), Some (Tree.Tycon ("unit", [])))
      | p -> (p, None)
    in
    p :: fun_params st
(*e: function [[Parser.fun_params]] *)

(*s: function [[Parser.let_in]] *)
(* [let_in st ln]: let b and ... in e, let rec f = ... in e or let p = e
 * in e, after the let. *)
and let_in (st : state) (ln : int) : Tree.expr =
  scoped st (fun () -> let_body st ln)

and let_body (st : state) (ln : int) : Tree.expr =
  match () with
  | _ when accept st "rec" ->
      let f, e = binding Local st in
      expect st "in";
      Tree.Letrec (f, e, expr st)
  | _ when binds_name st ->
      let bs = sep_by st "and" (binding Local) in
      expect st "in";
      Tree.Let (bs, expr st)
  | _ ->
      st.binder <- Local;
      let p = pattern st in
      expect st "=";
      let e = expr st in
      expect st "in";
      let case : Tree.case = { cpat = p; cguard = None; cbody = expr st } in
      Tree.Match (e, [ case ], ln)
(*e: function [[Parser.let_in]] *)

(*s: function [[Parser.binds_name]] *)
(* Whether a binding defines a name (x = e, f a b = e, x : t = e), and
 * not a pattern (x, y = e). *)
and binds_name (st : state) : bool =
  match (peek st, peek2 st) with
  | Lexer.Lid _, (Lexer.Lid _ | Lexer.Kw ("(" | "_" | "=" | ":")) -> true
  | Lexer.Kw "(", Lexer.Kw k -> is_operator k
  | _ -> false
(*e: function [[Parser.binds_name]] *)

(*s: function [[Parser.binding]] *)
(* [binding r st]: a name, as an r, its parameters and its value. *)
and binding (r : role) (st : state) : string * Tree.expr =
  let ln = line st in
  let name = value_name st in
  (match st.toks.(st.p - 1).tok with
   | Lexer.Lid _ -> bind st name r
   | _ -> ());
  scoped st (fun () ->
      let params = fun_params st in
      let result = if accept st ":" then Some (ty st) else None in
      expect st "=";
      let body = expr st in
      let body =
        match result with Some t -> Tree.Annot (body, t) | None -> body in
      (name, lambda params body ln))
(*e: function [[Parser.binding]] *)

(*****************************************************************************)
(* Toplevel *)
(*****************************************************************************)

(*s: functions [[Parser]] parts of a type definition *)
let constructor (st : state) : string * Tree.ty list =
  match peek st with
  | Lexer.Uid c ->
      advance st;
      if accept st "of" then (c, sep_by st "*" tapp) else (c, [])
  | _ -> error st "a constructor expected"

let tvar (st : state) : string =
  take st tvar_of "a type variable"

(* [field_decl st]: a record type's field, mutable or not. *)
let field_decl (st : state) : string * bool * Tree.ty =
  let m = accept st "mutable" in
  let f = own_lid st in
  note st Field (st.p - 1);
  expect st ":";
  (f, m, ty st)
(*e: functions [[Parser]] parts of a type definition *)

(*s: function [[Parser.tydef]] *)
let tydef (st : state) : Tree.tydef =
  let params =
    match peek st with
    | Lexer.Tvar _ -> [ tvar st ]
    | Lexer.Kw "(" ->
        advance st;
        items st "," ")" tvar
    | _ -> []
  in
  let name = own_lid st in
  note st Type (st.p - 1);
  expect st "=";
  let kind =
    match peek st with
    | _ when accept st "{" -> Tree.Recordty (items st ";" "}" field_decl)
    | Lexer.Kw "|" | Lexer.Uid _ ->
        ignore (accept st "|");
        Tree.Variant (sep_by st "|" constructor)
    | _ -> Tree.Alias (ty st)
  in
  ({ tname = name; tparams = params; tkind = kind } : Tree.tydef)
(*e: function [[Parser.tydef]] *)

(*s: function [[Parser.item]] *)
let item (st : state) : Tree.item =
  let ln = line st in
  let t = peek st in
  advance st;
  st.scope <- [];
  match t with
  | Lexer.Kw "let" ->
      let recursive = accept st "rec" in
      if binds_name st then
        Tree.Ilet (recursive, sep_by st "and" (binding Defined), ln)
      else (
        (match pattern st with
         | Tree.Pany | Tree.Pconstr ("()", []) -> ()
         | _ -> error st "a toplevel pattern other than () or _");
        expect st "=";
        Tree.Ilet (false, [ ("_", expr st) ], ln))
  | Lexer.Kw "type" -> Tree.Itype (sep_by st "and" tydef)
  | Lexer.Kw "exception" ->
      let c, args = constructor st in
      Tree.Iexn (c, args)
  | Lexer.Kw "external" ->
      let x = value_name st in
      expect st ":";
      let t = ty st in
      expect st "=";
      Tree.Iext (x, t, take st string_of "a primitive's name")
  | _ ->
      st.p <- st.p - 1;
      error st "a definition expected"
(*e: function [[Parser.item]] *)

(*s: functions [[Parser]] entry point *)
let rec all (st : state) : Tree.item list =
  if peek st = Lexer.Eof then []
  else
    let i = item st in
    i :: all st

let create (file : string) (text : string) (noting : bool) : state =
  { toks = Lexer.tokens file text; p = 0; pfile = file;
    noting; notes = []; scope = []; binder = Local }

let parse (file : string) (text : string) : Tree.item list =
  all (create file text false)
(*e: functions [[Parser]] entry point *)

(*s: function [[Parser.notes]] *)
(* [notes file text]: the state, whose notes are text's names for the
 * editor (Ide), the items, and the first error, "" if none. An item
 * that does not parse is skipped, up to the next one: a keyword that
 * starts a line, as each item of u-IX does. *)
let notes (file : string) (text : string)
    : state * Tree.item list * string =
  let st = create file text true in
  let starts_item () : bool =
    match peek st with
    | Lexer.Eof -> true
    | Lexer.Kw k when List.mem k [ "let"; "type"; "exception"; "external" ] ->
        let at = st.toks.(st.p).tend - String.length k in
        at = 0 || text.[at - 1] = '\n'
    | _ -> false
  in
  let items = ref [] and error = ref "" in
  while peek st <> Lexer.Eof do
    try items := item st :: !items
    with Lexer.Error (_, n, msg) ->
      if !error = "" then error := string_of_int n ^ ": " ^ msg;
      (* (an item cut by the text's end fails at Eof, never passed) *)
      if peek st <> Lexer.Eof then advance st;
      while not (starts_item ()) do advance st done
  done;
  (st, List.rev !items, !error)
(*e: function [[Parser.notes]] *)
(*e: micro/compiler/Parser.ml *)
