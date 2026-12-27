(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Index_facts.mli *)

type fact = string -> Closure_facts.arg list -> unit

let sym (s : string) : Closure_facts.arg = Closure_facts.Sym s

(*****************************************************************************)
(* The tokens *)
(*****************************************************************************)

(* a token of the text: where it starts, its line, its text; the lexer
 * leaves the comments out, so a name in one is not found *)
type token = { at : int; tline : int; word : string }

let tokens (text : string) : token array =
  let lexbuf = Lexing.from_string text in
  let rec go (acc : token list) : token list =
    match Lexer.token lexbuf with
    | Parser.EOF -> acc
    | _ ->
        let at = Lexing.lexeme_start lexbuf in
        let tline = lexbuf.lex_start_p.pos_lnum in
        go ({ at; tline; word = Lexing.lexeme lexbuf } :: acc) in
  Array.of_list (List.rev (go []))

(* the first token that starts at or after an offset, by dichotomy *)
let first_from (ts : token array) (at : int) : int =
  let rec go (lo : int) (hi : int) : int =
    if lo >= hi then lo
    else
      let mid = (lo + hi) / 2 in
      if ts.(mid).at < at then go (mid + 1) hi else go lo mid in
  go 0 (Array.length ts)

(* the line of the last token of this text that starts before an offset;
 * of the first after one *)
let rec back (ts : token array) (i : int) (word : string) : int option =
  if i < 0 then None
  else if ts.(i).word = word then Some ts.(i).tline
  else back ts (i - 1) word

let line_before (ts : token array) (at : int) (word : string) : int option =
  back ts (first_from ts at - 1) word

let line_after (ts : token array) (at : int) (word : string) : int option =
  let n = Array.length ts in
  let rec go (i : int) : int option =
    if i >= n then None
    else if ts.(i).word = word then Some ts.(i).tline
    else go (i + 1) in
  go (first_from ts at)

(*****************************************************************************)
(* The definitions *)
(*****************************************************************************)

let dot (path : string) (x : string) : string = path ^ "." ^ x

(* Function or Constant: what is bound, or the type written, says it; a
 * ref is what syncweb calls a Global *)
let rec kind_of (p : Ast.pattern) (e : Ast.expr) : string =
  match p.p, e.e with
  | Pconstraint (_, Tarrow _), _ -> "Function"
  | Pconstraint (q, _), _ -> kind_of q e
  | _, Efunction _ | _, Econstraint (_, Tarrow _) -> "Function"
  | _, Econstraint (e, _) -> kind_of p e
  | _, Eapply ({ e = Eident [ "ref" ]; _ }, _) -> "Global"
  | _ -> "Constant"

let rec variables (p : Ast.pattern) : (string * int) list =
  match p.p with
  | Pvar x -> [ (x, fst p.pspan) ]
  | Palias (q, x) -> (x, snd q.pspan) :: variables q
  | Ptuple l -> List.concat_map variables l
  | Precord l ->
      l |> List.concat_map (fun ((_, q) : Ast.longid * Ast.pattern) ->
        variables q)
  | Pconstruct (_, Some q) | Pconstraint (q, _) -> variables q
  | _ -> []

(* Is a toplevel name one of the printers that mlpp derives from a type
 * of the unit ([@@deriving show]: pp_t and show_t)? Their code is
 * nobody's text, and its lines are those of what follows the type. *)
let derived (items : Ast.structure) : string -> bool =
  let names : (string, unit) Hashtbl.t = Hashtbl.create 16 in
  items |> List.iter (fun (i : Ast.item) ->
    match i.i with
    | Itype l
      when l |> List.exists (fun (d : Ast.type_decl) ->
             d.tattrs |> List.exists (fun (a : Ast.attribute) ->
               a.aname = "deriving")) ->
        l |> List.iter (fun (d : Ast.type_decl) ->
          Hashtbl.replace names ("pp_" ^ d.tname) ();
          Hashtbl.replace names ("show_" ^ d.tname) ())
    | _ -> ());
  Hashtbl.mem names

(* a definition, before its fact is said *)
type definition =
  { kind : string; dfile : string; line : int; mutable name : string }

type interface = { ifile : string; itext : string; itree : Ast.signature }

(* the types that an interface declares, by name *)
let declared (i : interface) : (string * Ast.type_decl) list =
  i.itree |> List.concat_map (fun (x : Ast.sig_item) ->
    match x.s with
    | Stype l -> List.map (fun (d : Ast.type_decl) -> (d.tname, d)) l
    | _ -> [])

let definitions (fact : fact) (file : string) (unit_name : string)
    (text : string) (items : Ast.structure) ~(holes : int list)
    (interface : interface option) : unit =
  let ts = tokens text in
  let found = ref [] in
  let add ?(dfile : string = file) (kind : string) (line : int)
      (name : string) : unit =
    found := { kind; dfile; line; name } :: !found in
  let after (at : int) (word : string) (otherwise : int) : int =
    Option.value (line_after ts at word) ~default:otherwise in
  let interface_types =
    match interface with
    | Some i when holes <> [] ->
        let its = tokens i.itext in
        List.map (fun (x, d) -> (x, (i.ifile, its, d))) (declared i)
    | _ -> [] in
  let type_decl (path : string) (d : Ast.type_decl) : unit =
    (* (type t = [%mli]: its text is the interface's) *)
    let dfile, ts, d =
      match List.assoc_opt d.tname interface_types with
      | Some there when List.mem d.tloc holes -> there
      | _ -> (file, ts, d) in
    let t = dot path d.tname in
    add ~dfile "Type" d.tloc t;
    (* (after the =, where tspan starts) *)
    let part (kind : string) (x : string) : unit =
      let line =
        Option.value (line_after ts (fst d.tspan) x) ~default:d.tloc in
      add ~dfile kind line (dot t x) in
    match d.tkind with
    | Variant l ->
        l |> List.iter (fun ((c, _) : string * Ast.ty list) ->
          part "Constructor" c)
    | Record l ->
        l |> List.iter (fun ((x, _, _) : string * bool * Ast.ty) ->
          part "Field" x)
    | Abstract | Hole -> () in
  let rec item (path : string) (i : Ast.item) : unit =
    match i.i with
    | Ivalue (_, bindings, _) ->
        bindings |> List.iter (fun ((p, e) : Ast.binding) ->
          variables p |> List.iter (fun ((x, at) : string * int) ->
            add (kind_of p e) (after at x p.ploc) (dot path x)))
    | Iexternal (x, t, _) ->
        let kind = match t with Tarrow _ -> "Function" | _ -> "Constant" in
        add kind i.iloc (dot path x)
    | Itype l -> List.iter (type_decl path) l
    | Iexception (x, _) -> add "Exception" i.iloc (dot path ("exn." ^ x))
    | Imodule (m, e) -> module_expr (dot path m) e
    | Ieval _ | Iopen _ -> ()
  and module_expr (path : string) (m : Ast.module_expr) : unit =
    match m with
    | Mstruct items -> List.iter (item path) items
    | Mconstraint (m, _) -> module_expr path m
    | Mident _ -> () in
  List.iter (item unit_name) items;
  (* Scope renames a value that a later one of the same name shadows, when
   * it comes to the later one: Toy.x is then Toy.x/1, or Toy.y/2 if it is
   * the unit's second. The same is done here, for the uses to agree. *)
  let last : (string, definition) Hashtbl.t = Hashtbl.create 64 in
  let shadowed = ref 0 in
  let defined = List.rev !found in
  defined |> List.iter (fun (e : definition) ->
    match e.kind with
    | "Function" | "Constant" | "Global" ->
        let name = e.name in
        Hashtbl.find_opt last name
        |> Option.iter (fun (old : definition) ->
               incr shadowed;
               old.name <- Printf.sprintf "%s/%d" name !shadowed);
        Hashtbl.replace last name e
    | _ -> ());
  let derived = derived items in
  let is_derived (e : definition) : bool =
    (match e.kind with "Function" | "Constant" -> true | _ -> false)
    && (match String.split_on_char '.' e.name with
        | [ _; x ] -> derived (List.hd (String.split_on_char '/' x))
        | _ -> false) in
  defined |> List.filter (fun e -> not (is_derived e))
  |> List.iter (fun (e : definition) ->
    fact "defined_at"
      [ sym e.name; sym e.kind; sym e.dfile; Closure_facts.Num e.line ])

(*****************************************************************************)
(* The uses *)
(*****************************************************************************)

let uses (fact : fact) (file : string) (unit_name : string) (text : string)
    (tree : Ast.structure) (items : Scope.item list) : unit =
  let ts = tokens text in
  let add (line : int) (name : string) : unit =
    fact "used_at" [ sym name; sym file; Closure_facts.Num line ] in
  (* an external's name, as written there: its module may be an alias of
   * the unit's (module M = Mem) *)
  let aliases =
    tree |> List.filter_map (fun (i : Ast.item) ->
      match i.i with
      | Imodule (m, Mident id) -> Some (m, Ast.name id)
      | _ -> None) in
  let real (id : string) : string =
    match String.index_opt id '.' with
    | None -> dot unit_name id
    | Some i ->
        let m = String.sub id 0 i in
        let rest = String.sub id i (String.length id - i) in
        Option.value (List.assoc_opt m aliases) ~default:m ^ rest in
  let written ((start, stop) : Ast.span) : string =
    if start >= 0 && stop <= String.length text && start < stop
    then String.sub text start (stop - start)
    else "" in
  let cons (line : int) (c : Scope.cons) : unit =
    match c.kind, c.ctype with
    | Exn { gpath = []; _ }, _ -> ()
    | Exn g, _ -> add line (dot (Ast.name g.gpath) ("exn." ^ g.gname))
    | _, (_, _, Tconstr (d, _)) -> add line (dot d.tpath c.cname)
    | _ -> () in
  let label (line : int) (l : Scope.label) : unit =
    match l.ltype with
    | _, _, Tconstr (d, _) -> add line (dot d.tpath l.lname)
    | _ -> () in
  (* (a toplevel let rec's own names are locals in its code) *)
  let toplevel : (int, Scope.global) Hashtbl.t = Hashtbl.create 64 in
  items |> List.iter (fun (i : Scope.item) ->
    match i with
    | Ivalue (_, _, l) ->
        l |> List.iter (fun ((v, g) : Scope.var * Scope.global) ->
          Hashtbl.replace toplevel v.vid g)
    | Ieval _ | Iexception _ | Iexternal _ -> ());
  (* the line of a name before an offset, else the one given *)
  let before (at : int) (word : string) (otherwise : int) : int =
    Option.value (line_before ts at word) ~default:otherwise in
  (* a pattern's constructors and fields, before what follows it *)
  let rec pattern (stop : Scope.expr) (p : Scope.pattern) : unit =
    let line (x : string) : int = before (fst stop.span) x stop.loc in
    match p with
    | Pcons (c, l) -> cons (line c.cname) c; List.iter (pattern stop) l
    | Precord l ->
        l |> List.iter (fun ((x, q) : Scope.label * Scope.pattern) ->
          label (line x.lname) x;
          pattern stop q)
    | Palias (q, _) | Pconstraint (q, _) -> pattern stop q
    | Ptuple l -> List.iter (pattern stop) l
    | Por (a, b) -> pattern stop a; pattern stop b
    | Pany | Pvar _ | Pconst _ | Prange _ -> () in
  let rec expr (x : Scope.expr) : unit =
    match x.e with
    | Evar (Global g) -> add x.loc g.gsym
    | Evar (Prim _) ->
        let id = written x.span in
        if id <> "" then add x.loc (real id)
    | Evar (Local v) ->
        Hashtbl.find_opt toplevel v.vid
        |> Option.iter (fun (g : Scope.global) -> add x.loc g.gsym)
    | Econst _ -> ()
    | Elet (_, bindings, body) -> List.iter binding bindings; expr body
    | Efunction cases -> List.iter case cases
    | Eapply (f, args) -> expr f; List.iter expr args
    | Ematch (e, cases) | Etry (e, cases) -> expr e; List.iter case cases
    | Etuple l | Earray l -> List.iter expr l
    | Econs (c, l) -> cons x.loc c; List.iter expr l
    | Erecord (_, l) -> List.iter field l
    | Ewith (e, _, l) -> expr e; List.iter field l
    | Efield (e, l) ->
        expr e;
        label (before (snd x.span) l.lname x.loc) l
    | Esetfield (e, l, v) -> expr e; field (l, v)
    | Eif (a, b, c) -> expr a; expr b; Option.iter expr c
    | Eseq (a, b) | Ewhile (a, b) -> expr a; expr b
    | Efor (_, a, b, _, c) -> expr a; expr b; expr c
    | Eassert e | Econstraint (e, _) -> expr e
  (* l = v, or l alone, v then in its place *)
  and field ((l, v) : Scope.label * Scope.expr) : unit =
    label (before (fst v.span) l.lname v.loc) l;
    expr v
  and binding ((p, e) : Scope.pattern * Scope.expr) : unit = pattern e p; expr e
  and case ((p, guard, body) : Scope.case) : unit =
    pattern (Option.value guard ~default:body) p;
    Option.iter expr guard;
    expr body in
  let derived = derived tree in
  List.iter
    (fun (i : Scope.item) ->
      match i with
      | Ieval e -> expr e
      | Ivalue (_, _, ((v, _) :: _)) when derived v.vname -> ()
      | Ivalue (_, bindings, _) -> List.iter binding bindings
      | Iexception _ | Iexternal _ -> ())
    items
