(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Parser.mli
 *)
type state = { toks : Lexer.t array; mutable p : int; pfile : string }

(*****************************************************************************)
(* The helpers: the PEG's few primitives *)
(*****************************************************************************)

let peek (st : state) : Lexer.token = st.toks.(st.p).tok
let peek2 (st : state) : Lexer.token =
  if st.p + 1 < Array.length st.toks then st.toks.(st.p + 1).tok else Lexer.Eof
let line (st : state) : int = st.toks.(st.p).tline
let advance (st : state) : unit = st.p <- st.p + 1

let error (st : state) (msg : string) : 'a =
  raise (Lexer.Error (st.pfile, line st, msg ^ ", at " ^ Lexer.show (peek st)))

let is (st : state) (k : string) : bool = peek st = Lexer.Kw k

let accept (st : state) (k : string) : bool =
  if is st k then begin
    advance st;
    true
  end
  else false

let expect (st : state) (k : string) : unit =
  if not (accept st k) then error st (k ^ " expected")

let lid (st : state) : string =
  match peek st with
  | Lexer.Lid s ->
      advance st;
      s
  | _ -> error st "a name expected"

(* p { sep p }: one or more, as a list *)
let rec sep_by (st : state) (sep : string) (p : state -> 'a) : 'a list =
  let x = p st in
  if accept st sep then x :: sep_by st sep p else [ x ]

(* [ open ] { p sep } close: a list closed, its last sep optional *)
let rec items (st : state) (sep : string) (close : string) (p : state -> 'a)
    : 'a list =
  if accept st close then []
  else begin
    let x = p st in
    if not (accept st sep) then begin
      expect st close;
      [ x ]
    end
    else x :: items st sep close p
  end

(*****************************************************************************)
(* Types *)
(*****************************************************************************)

let rec ty (st : state) : Tree.ty =
  let t = ttuple st in
  if accept st "->" then Tree.Tyarrow (t, ty st) else t

and ttuple (st : state) : Tree.ty =
  match sep_by st "*" tapp with [ t ] -> t | ts -> Tree.Tytuple ts

and tapp (st : state) : Tree.ty =
  let t =
    if is st "(" then begin
      advance st;
      let ts = sep_by st "," ty in
      expect st ")";
      match ts with [ t ] -> t | _ -> Tree.Tycon (tname st, ts)
    end
    else
      match peek st with
      | Lexer.Tvar v ->
          advance st;
          Tree.Tyvar v
      | _ -> Tree.Tycon (tname st, [])
  in
  tsuffix st t

and tsuffix (st : state) (t : Tree.ty) : Tree.ty =
  match peek st with
  | Lexer.Lid _ | Lexer.Uid _ -> tsuffix st (Tree.Tycon (tname st, [ t ]))
  | _ -> t

and tname (st : state) : string =
  match peek st with
  | Lexer.Lid s ->
      advance st;
      s
  | Lexer.Uid m ->
      advance st;
      expect st ".";
      m ^ "." ^ lid st
  | _ -> error st "a type expected"

(*****************************************************************************)
(* Patterns *)
(*****************************************************************************)

(* A constructor's path: C or M.C, after its first Uid. *)
let constr_path (st : state) (m : string) : string =
  match peek2 st with
  | Lexer.Uid c when is st "." ->
      advance st;
      advance st;
      m ^ "." ^ c
  | _ -> m

let args_of (p : Tree.pat) : Tree.pat list =
  match p with Tree.Ptuple ps -> ps | _ -> [ p ]

let rec pattern (st : state) : Tree.pat =
  let p = ptuple st in
  if accept st "|" then Tree.Por (p, pattern st) else p

and ptuple (st : state) : Tree.pat =
  match sep_by st "," plist with [ p ] -> p | ps -> Tree.Ptuple ps

and plist (st : state) : Tree.pat =
  let p = papp st in
  if accept st "::" then Tree.Pconstr ("::", [ p; plist st ]) else p

and papp (st : state) : Tree.pat =
  match peek st with
  | Lexer.Uid m ->
      advance st;
      let c = constr_path st m in
      if starts_patom st then Tree.Pconstr (c, args_of (patom st))
      else Tree.Pconstr (c, [])
  | _ -> patom st

and starts_patom (st : state) : bool =
  match peek st with
  | Lexer.Int _ | Lexer.Char _ | Lexer.String _ | Lexer.Lid _ | Lexer.Uid _ ->
      true
  | Lexer.Kw k -> List.mem k [ "_"; "("; "["; "{"; "true"; "false"; "-" ]
  | _ -> false

and patom (st : state) : Tree.pat =
  let t = peek st in
  advance st;
  match t with
  | Lexer.Kw "_" -> Tree.Pany
  | Lexer.Lid x -> Tree.Pvar x
  | Lexer.Int n -> Tree.Pint n
  | Lexer.Char c -> Tree.Pchar c
  | Lexer.String s -> Tree.Pstring s
  | Lexer.Kw "-" -> (
      match peek st with
      | Lexer.Int n ->
          advance st;
          Tree.Pint (-n)
      | _ -> error st "a number expected")
  | Lexer.Kw "true" -> Tree.Pconstr ("true", [])
  | Lexer.Kw "false" -> Tree.Pconstr ("false", [])
  | Lexer.Uid m -> Tree.Pconstr (constr_path st m, [])
  | Lexer.Kw "(" ->
      if accept st ")" then Tree.Pconstr ("()", [])
      else begin
        let p = pattern st in
        let p = if accept st ":" then Tree.Ptyped (p, ty st) else p in
        expect st ")";
        p
      end
  | Lexer.Kw "[" ->
      List.fold_right
        (fun p l -> Tree.Pconstr ("::", [ p; l ]))
        (items st ";" "]" pattern) (Tree.Pconstr ("[]", []))
  | Lexer.Kw "{" -> Tree.Precord (pfields st)
  | _ ->
      st.p <- st.p - 1;
      error st "a pattern expected"

(* { x = p; y; _ }: the fields, y alone y = y, _ the others *)
and pfields (st : state) : (string * Tree.pat) list =
  if accept st "_" then begin
    ignore (accept st ";");
    expect st "}";
    []
  end
  else begin
    let f = lid st in
    let p = if accept st "=" then pattern st else Tree.Pvar f in
    if accept st ";" then (f, p) :: pfields st
    else begin
      expect st "}";
      [ (f, p) ]
    end
  end

(*****************************************************************************)
(* Expressions *)
(*****************************************************************************)

let fresh : int ref = ref 0

let fresh_name () : string =
  incr fresh;
  "_p" ^ string_of_int !fresh

let unit_expr : Tree.expr = Tree.Constr ("()", [])

(* fun p1 ... pn -> body, each parameter that is not a name matched *)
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

(* The binary operators by level, the loosest first, each level's
 * associativity: right (true) or left. *)
let levels : (string list * bool) list =
  [ ([ "||" ], true); ([ "&&" ], true);
    ([ "="; "<>"; "<"; ">"; "<="; ">="; "=="; "!=" ], false);
    ([ "@"; "^" ], true); ([ "::" ], true); ([ "+"; "-" ], false);
    ([ "*"; "/"; "mod"; "land"; "lor"; "lxor" ], false);
    ([ "lsl"; "lsr"; "asr" ], true) ]

let binary (op : string) (a : Tree.expr) (b : Tree.expr) : Tree.expr =
  match op with
  | "&&" -> Tree.If (a, b, Tree.Constr ("false", []))
  | "||" -> Tree.If (a, Tree.Constr ("true", []), b)
  | "::" -> Tree.Constr ("::", [ a; b ])
  | _ -> Tree.Apply (Tree.Var op, [ a; b ])

let operator (st : state) : string option =
  match peek st with
  | Lexer.Kw k when List.exists (fun (ops, _) -> List.mem k ops) levels ->
      Some k
  | Lexer.Kw ":=" -> Some ":="
  | Lexer.Kw "!" -> Some "!"
  | _ -> None

let rec expr (st : state) : Tree.expr =
  let e = exprnoseq st in
  if accept st ";" && starts_expr st then Tree.Seq (e, expr st) else e

and starts_expr (st : state) : bool =
  match peek st with
  | Lexer.Eof -> false
  | Lexer.Kw k ->
      not (List.mem k [ ")"; "]"; "}"; "end"; "done"; "in"; "|"; "then";
                        "else"; "with"; ";"; "and"; "do"; "to"; "downto" ])
  | _ -> true

and exprnoseq (st : state) : Tree.expr =
  let ln = line st in
  match peek st with
  | Lexer.Kw "let" ->
      advance st;
      let_in st ln
  | Lexer.Kw "fun" ->
      advance st;
      let params = fun_params st in
      expect st "->";
      lambda params (expr st) ln
  | Lexer.Kw "function" ->
      advance st;
      let x = fresh_name () in
      Tree.Fun (x, None, Tree.Match (Tree.Var x, cases st, ln))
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

and assign (st : state) : Tree.expr =
  let e = tuple st in
  if accept st ":=" then Tree.Apply (Tree.Var ":=", [ e; exprnoseq st ])
  else if accept st "<-" then begin
    let v = exprnoseq st in
    match e with
    | Tree.Field (r, f) -> Tree.Setfield (r, f, v)
    | Tree.Apply (Tree.Var "Array.get", [ a; i ]) ->
        Tree.Apply (Tree.Var "Array.set", [ a; i; v ])
    | _ -> error st "<- of what is not a field nor an array's element"
  end
  else e

and tuple (st : state) : Tree.expr =
  match sep_by st "," (fun st -> binop st levels) with
  | [ e ] -> e
  | es -> Tree.Tuple es

and binop (st : state) (lv : (string list * bool) list) : Tree.expr =
  match lv with
  | [] -> unary st
  | (ops, right) :: tighter ->
      let a = binop st tighter in
      let rec more (a : Tree.expr) : Tree.expr =
        match peek st with
        | Lexer.Kw k when List.mem k ops ->
            advance st;
            if right then binary k a (binop st lv)
            else more (binary k a (binop st tighter))
        | _ -> a
      in
      more a

and unary (st : state) : Tree.expr =
  if accept st "-" then
    match unary st with
    | Tree.Int n -> Tree.Int (-n)
    | e -> Tree.Apply (Tree.Var "~-", [ e ])
  else app st

and app (st : state) : Tree.expr =
  match peek st with
  | Lexer.Uid m when peek2 st <> Lexer.Kw "." || is_constr_path st ->
      advance st;
      let c = constr_path st m in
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

and is_constr_path (st : state) : bool =
  st.p + 2 < Array.length st.toks
  && (match st.toks.(st.p + 2).tok with Lexer.Uid _ -> true | _ -> false)

and starts_atom (st : state) : bool =
  match peek st with
  | Lexer.Int _ | Lexer.Char _ | Lexer.String _ | Lexer.Lid _ | Lexer.Uid _ ->
      true
  | Lexer.Kw k ->
      List.mem k
        [ "("; "["; "{"; "true"; "false"; "begin"; "!"; "while"; "for" ]
  | _ -> false

and prefix (st : state) : Tree.expr =
  if accept st "!" then Tree.Apply (Tree.Var "!", [ prefix st ]) else dotted st

and dotted (st : state) : Tree.expr =
  let rec more (e : Tree.expr) : Tree.expr =
    if is st "." then begin
      advance st;
      if accept st "(" then begin
        let i = expr st in
        expect st ")";
        more (Tree.Apply (Tree.Var "Array.get", [ e; i ]))
      end
      else if accept st "[" then begin
        let i = expr st in
        expect st "]";
        more (Tree.Apply (Tree.Var "String.get", [ e; i ]))
      end
      else more (Tree.Field (e, field_name st))
    end
    else e
  in
  more (atom st)

and field_name (st : state) : string =
  match peek st with
  | Lexer.Uid m ->
      advance st;
      expect st ".";
      m ^ "." ^ lid st
  | _ -> lid st

and atom (st : state) : Tree.expr =
  let ln = line st in
  let t = peek st in
  advance st;
  match t with
  | Lexer.Int n -> Tree.Int n
  | Lexer.Char c -> Tree.Char c
  | Lexer.String s -> Tree.String s
  | Lexer.Lid x -> Tree.Var x
  | Lexer.Kw "true" -> Tree.Constr ("true", [])
  | Lexer.Kw "false" -> Tree.Constr ("false", [])
  | Lexer.Uid m ->
      if accept st "." then
        match peek st with
        | Lexer.Lid x ->
            advance st;
            Tree.Var (m ^ "." ^ x)
        | Lexer.Uid c ->
            advance st;
            Tree.Constr (m ^ "." ^ c, [])
        | _ -> error st "a name expected"
      else Tree.Constr (m, [])
  | Lexer.Kw "(" -> (
      if accept st ")" then unit_expr
      else
        match operator st with
        | Some op when peek2 st = Lexer.Kw ")" ->
            advance st;
            advance st;
            Tree.Var op
        | _ ->
            let e = expr st in
            let e = if accept st ":" then Tree.Annot (e, ty st) else e in
            expect st ")";
            e)
  | Lexer.Kw "begin" ->
      let e = if is st "end" then unit_expr else expr st in
      expect st "end";
      e
  | Lexer.Kw "[" ->
      List.fold_right
        (fun e l -> Tree.Constr ("::", [ e; l ]))
        (items st ";" "]" exprnoseq) (Tree.Constr ("[]", []))
  | Lexer.Kw "{" -> record st
  | Lexer.Kw "while" ->
      let c = expr st in
      expect st "do";
      let b = if is st "done" then unit_expr else expr st in
      expect st "done";
      Tree.While (c, b)
  | Lexer.Kw "for" ->
      let i = lid st in
      expect st "=";
      let a = expr st in
      let up = if accept st "to" then true else (expect st "downto"; false) in
      let b = expr st in
      expect st "do";
      let body = if is st "done" then unit_expr else expr st in
      expect st "done";
      Tree.For (i, a, up, b, body)
  | _ ->
      st.p <- st.p - 1;
      ignore ln;
      error st "an expression expected"

and record (st : state) : Tree.expr =
  let field (st : state) : string * Tree.expr =
    let f = field_name st in
    if accept st "=" then (f, exprnoseq st) else (f, Tree.Var f)
  in
  if peek2 st = Lexer.Kw "with" then begin
    let r = atom st in
    expect st "with";
    Tree.With (r, items st ";" "}" field)
  end
  else Tree.Record (items st ";" "}" field)

and cases (st : state) : Tree.case list =
  ignore (accept st "|");
  let c = case st in
  if accept st "|" then c :: cases_rest st else [ c ]

and cases_rest (st : state) : Tree.case list =
  let c = case st in
  if accept st "|" then c :: cases_rest st else [ c ]

and case (st : state) : Tree.case =
  let p = pattern st in
  let g = if accept st "when" then Some (expr st) else None in
  expect st "->";
  ({ cpat = p; cguard = g; cbody = expr st } : Tree.case)

and fun_params (st : state) : (Tree.pat * Tree.ty option) list =
  if is st "->" || is st "=" || is st ":" then []
  else begin
    let p = patom st in
    let p =
      match p with
      | Tree.Ptyped (p, t) -> (p, Some t)
      | Tree.Pconstr ("()", []) -> (p, Some (Tree.Tycon ("unit", [])))
      | p -> (p, None)
    in
    p :: fun_params st
  end

(* let [rec] b and ... in e, after the let *)
and let_in (st : state) (ln : int) : Tree.expr =
  let recursive = accept st "rec" in
  if binds_name st then begin
    let bs = sep_by st "and" binding in
    expect st "in";
    Tree.Let (recursive, bs, expr st)
  end
  else begin
    let p = pattern st in
    expect st "=";
    let e = expr st in
    expect st "in";
    let case : Tree.case = { cpat = p; cguard = None; cbody = expr st } in
    Tree.Match (e, [ case ], ln)
  end

(* Whether a binding defines a name (x = e, f a b = e, x : t = e), and
 * not a pattern (x, y = e). *)
and binds_name (st : state) : bool =
  match (peek st, peek2 st) with
  | Lexer.Lid _, (Lexer.Lid _ | Lexer.Kw ("(" | "_" | "=" | ":")) -> true
  | Lexer.Kw "(", _ -> (
      match st.toks.(st.p + 1).tok with
      | Lexer.Kw k ->
          k <> ")" && operator st = None
          && List.exists (fun (ops, _) -> List.mem k ops) levels
          || k = ":=" || k = "!"
      | _ -> false)
  | _ -> false

and binding (st : state) : string * Tree.expr =
  let ln = line st in
  let name =
    if accept st "(" then begin
      let op =
        match peek st with
        | Lexer.Kw k -> k
        | _ -> error st "an operator expected"
      in
      advance st;
      expect st ")";
      op
    end
    else lid st
  in
  let params = fun_params st in
  let result = if accept st ":" then Some (ty st) else None in
  expect st "=";
  let body = expr st in
  let body = match result with Some t -> Tree.Annot (body, t) | None -> body in
  (name, lambda params body ln)

(*****************************************************************************)
(* Toplevel *)
(*****************************************************************************)

let constructor (st : state) : string * Tree.ty list =
  match peek st with
  | Lexer.Uid c ->
      advance st;
      if accept st "of" then (c, sep_by st "*" tapp) else (c, [])
  | _ -> error st "a constructor expected"

let tydef (st : state) : Tree.tydef =
  let params =
    match peek st with
    | Lexer.Tvar v ->
        advance st;
        [ v ]
    | Lexer.Kw "(" ->
        advance st;
        let vs =
          sep_by st "," (fun st ->
              match peek st with
              | Lexer.Tvar v ->
                  advance st;
                  v
              | _ -> error st "a type variable expected")
        in
        expect st ")";
        vs
    | _ -> []
  in
  let name = lid st in
  let kind =
    if not (accept st "=") then Tree.Abstract
    else if accept st "{" then
      Tree.Recordty
        (items st ";" "}" (fun st ->
             let m = accept st "mutable" in
             let f = lid st in
             expect st ":";
             (f, m, ty st)))
    else if
      is st "|"
      || (match peek st with
          | Lexer.Uid _ -> peek2 st <> Lexer.Kw "."
          | _ -> false)
    then begin
      ignore (accept st "|");
      Tree.Variant (sep_by st "|" constructor)
    end
    else Tree.Alias (ty st)
  in
  ({ tname = name; tparams = params; tkind = kind } : Tree.tydef)

let value_name (st : state) : string =
  if accept st "(" then begin
    let op =
      match peek st with
      | Lexer.Kw k -> k
      | _ -> error st "an operator expected"
    in
    advance st;
    expect st ")";
    op
  end
  else lid st

let item (st : state) : Tree.item =
  let ln = line st in
  let t = peek st in
  advance st;
  match t with
  | Lexer.Kw "let" ->
      let recursive = accept st "rec" in
      if binds_name st then Tree.Ilet (recursive, sep_by st "and" binding, ln)
      else begin
        (match pattern st with
         | Tree.Pany | Tree.Pconstr ("()", []) -> ()
         | _ -> error st "a toplevel pattern other than () or _");
        expect st "=";
        Tree.Ilet (false, [ ("_", expr st) ], ln)
      end
  | Lexer.Kw "type" -> Tree.Itype (sep_by st "and" tydef)
  | Lexer.Kw "exception" ->
      let c, args = constructor st in
      Tree.Iexn (c, args)
  | Lexer.Kw "external" ->
      let x = value_name st in
      expect st ":";
      let t = ty st in
      expect st "=";
      (match peek st with
       | Lexer.String s ->
           advance st;
           Tree.Iext (x, t, s)
       | _ -> error st "a primitive's name expected")
  | Lexer.Kw "val" ->
      let x = value_name st in
      expect st ":";
      Tree.Ival (x, ty st, ln)
  | _ ->
      st.p <- st.p - 1;
      error st "a definition expected"

let parse (file : string) (text : string) : Tree.item list =
  let st = { toks = Lexer.tokens file text; p = 0; pfile = file } in
  let rec loop () : Tree.item list =
    if peek st = Lexer.Eof then [] else
      let i = item st in
      i :: loop ()
  in
  loop ()
