(*s: micro/kernel/image/Toplevel.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The toplevel, which is u-IX's shell: a phrase, an expression of u-ML
 * selected or clicked in any text, compiled against every module
 * loaded, run, and its value printed with its type, as OCaml's
 * toplevel prints it:
 *
 *     Files.list env.read       - : string list = ["init"; ...]
 *     1 + 2                     - : int = 3
 *
 * A phrase is a module of its own, Phrase1, Phrase2..., whose one
 * value is it = fun (env : Cap.t) -> phrase: env is how a command gets
 * the capabilities, and what it may touch is in its type. A function
 * whose first parameter is a capability is given it from env when the
 * phrase does not (Types.var), as Oberon's commands take no argument:
 * Edit.save is Edit.save env.disk, Files.list is Files.list env.read.
 * The value is printed by walking it with its type: ints, strings,
 * chars, bools, lists, tuples, options and records; a function is
 * <fun>, any other value <abstr>.
 *
 * The toplevel is the image's, since only the image's loader knows the
 * loaded modules; they call it through Command, for which serve()
 * leaves it at the kernel's entry.
 *)

(*****************************************************************************)
(* The toplevel *)
(*****************************************************************************)

(*s: type [[Toplevel.t]] *)
type t = { load : Load.t; env : Cap.t; mutable n : int }

(* [create l env]: the toplevel of the loader l, its phrases given env. *)
let create (l : Load.t) (env : Cap.t) : t = { load = l; env; n = 0 }
(*e: type [[Toplevel.t]] *)

(*****************************************************************************)
(* Values shown *)
(*****************************************************************************)

(*s: function [[Toplevel.escaped]] *)
(* [escaped s]: s as OCaml writes it between quotes: a newline, a tab,
 * a backslash and a double quote each after a backslash, and \ddd for
 * the other control characters. Not a printer's nicety: an
 * element's character (Texts.element_char) printed as it is would be
 * taken for an element by the text it is written in, the Log's. *)
let escaped (s : string) : string =
  let b = Buffer.create (String.length s) in
  let digit (n : int) : unit = Buffer.add_char b (Char.chr (48 + n)) in
  s |> String.iter (fun c ->
      let n = Char.code c in
      if c = '\n' then Buffer.add_string b "\\n"
      else if c = '\t' then Buffer.add_string b "\\t"
      else if c = '\\' || c = '"' then begin
        Buffer.add_char b '\\';
        Buffer.add_char b c
      end
      else if n < 32 || n = 127 then begin
        Buffer.add_char b '\\';
        digit (n / 100);
        digit (n / 10 mod 10);
        digit (n mod 10)
      end
      else Buffer.add_char b c);
  Buffer.contents b
(*e: function [[Toplevel.escaped]] *)

(*s: function [[Toplevel.show]] *)
(* [show l ty v]: the value v of type ty, as OCaml's toplevel prints it,
 * with the types and the records' fields of the modules l loaded. *)
let rec show (l : Load.t) (ty : Types.ty) (v : 'a) : string =
  let ts = l.types in
  match Types.head ts ty with
  | Types.Tcon ("int", []) -> string_of_int (magic_ v)
  | Types.Tcon ("bool", []) -> if magic_ v then "true" else "false"
  | Types.Tcon ("char", []) -> "'" ^ escaped (String.make 1 (magic_ v)) ^ "'"
  | Types.Tcon ("string", []) -> "\"" ^ escaped (magic_ v) ^ "\""
  | Types.Tcon ("unit", []) -> "()"
  | Types.Tcon ("->", _) -> "<fun>"
  | Types.Tcon ("list", [ a ]) ->
      "[" ^ String.concat "; " (List.map (show l a) (magic_ v)) ^ "]"
  | Types.Tcon ("*", tys) ->
      let fields = List.mapi (fun i t -> show l t (field_ v i)) tys in
      "(" ^ String.concat ", " fields ^ ")"
  | Types.Tcon ("Stdlib.option", [ _ ]) when is_int_ v -> "None"
  | Types.Tcon ("Stdlib.option", [ a ]) -> "Some " ^ show l a (field_ v 0)
  | Types.Tcon (n, args) when Hashtbl.find_opt ts.kinds n = Some Types.Drecord
    ->
      record l n args v
  | _ -> "<abstr>"

(* The record v of type n with args: each field, in the order of the
 * block (Emit.finfo), with its value; a field that is a record itself
 * is { ... }, so that a pane does not print its texts. *)
and record (l : Load.t) (n : string) (args : Types.ty list) (v : 'a)
    : string =
  let fields =
    Hashtbl.fold (fun (q : string) (d : Types.fdecl) acc ->
        if d.ftype = n then (q, d) :: acc else acc) l.types.fdecls []
  in
  let index ((q, _) : string * Types.fdecl) : int =
    (Hashtbl.find l.code.fields q).findex in
  let sorted = List.sort (fun a b -> compare (index a) (index b)) fields in
  let one ((q, d) : string * Types.fdecl) : string =
    let name = List.nth (List.rev (String.split_on_char '.' q)) 0 in
    let ty = Types.subst args d.fty in
    let shown =
      match Types.head l.types ty with
      | Types.Tcon (m, _)
        when Hashtbl.find_opt l.types.kinds m = Some Types.Drecord ->
          "{ ... }"
      | _ -> show l ty (field_ v (index (q, d)))
    in
    name ^ " = " ^ shown
  in
  "{ " ^ String.concat "; " (List.map one sorted) ^ " }"
(*e: function [[Toplevel.show]] *)

(*****************************************************************************)
(* A phrase run *)
(*****************************************************************************)

(*s: function [[Toplevel.run]] *)
(* The phrase compiled and run: its value and its type. *)
let run (t : t) (phrase : string) : 'a * Types.ty =
  t.n <- t.n + 1;
  let m = "Phrase" ^ string_of_int t.n in
  let text = "let it = fun (env : Cap.t) -> (" ^ phrase ^ ")\n" in
  let ts = t.load.types in
  try
    let ty =
      Trap.critical (fun () ->
          let items, ty =
            Types.check_phrase ts m (Parser.parse "phrase" text) in
          Load.run_checked t.load "phrase" m items;
          ty)
    in
    let slot = Compile.global t.load.code (m ^ ".it") in
    let f : Cap.t -> 'a = Mem.obj (Mem.peek slot) in
    let v = f t.env in
    match Types.head ts ty with
    | Types.Tcon ("->", [ _; r ]) -> (v, r)
    | _ -> failwith "Toplevel.run"
  with Emit.Error (file, msg) ->
    (* what was compiled of the phrase, dropped *)
    ignore (Compile.link t.load.code);
    raise (Emit.Error (file, msg))
(*e: function [[Toplevel.run]] *)

(*s: function [[Toplevel.raised]] *)
(* An exception of the loaded modules, whose Failure is not the image's:
 * seen by its name. *)
let raised (e : exn) : string =
  let name : string = field_ e 0 in
  "exception " ^ name
  ^ (if name = "Failure" then " \"" ^ field_ e 1 ^ "\"" else "")
(*e: function [[Toplevel.raised]] *)

(*s: function [[Toplevel.attempt]] *)
(* The phrase run, its value given to out with its type; or what went
 * wrong. *)
let attempt (t : t) (phrase : string) (out : Types.ty -> 'a -> string)
    : string =
  try
    let v, r = run t phrase in
    out r v
  with
  | Lexer.Error (_, _, msg) -> msg
  | Emit.Error (_, msg) -> msg
  | e -> raised e
(*e: function [[Toplevel.attempt]] *)

(*****************************************************************************)
(* The commands *)
(*****************************************************************************)

(*s: function [[Toplevel.eval]] *)
(* [eval t phrase]: what it printed, or the error or the exception. *)
let eval (t : t) (phrase : string) : string =
  attempt t phrase (fun (r : Types.ty) (v : 'a) ->
      "- : " ^ Types.show_type r ^ " = " ^ show t.load r v)
(*e: function [[Toplevel.eval]] *)

(*s: function [[Toplevel.is_string]] *)
let is_string (ts : Types.state) (a : Types.ty) : bool =
  match Types.head ts a with Types.Tcon ("string", []) -> true | _ -> false
(*e: function [[Toplevel.is_string]] *)

(*s: function [[Toplevel.plain]] *)
(* As a shell prints v: a string as it is, a string list a line each. *)
let plain (l : Load.t) (ty : Types.ty) (v : 'a) : string =
  let ts = l.types in
  match Types.head ts ty with
  | Types.Tcon ("unit", []) -> ""
  | Types.Tcon ("list", [ a ]) when is_string ts a ->
      String.concat "\n" (magic_ v)
  | _ when is_string ts ty -> magic_ v
  | _ -> show l ty v
(*e: function [[Toplevel.plain]] *)

(*s: function [[Toplevel.answer]] *)
(* [answer t phrase]: as eval, the value printed as a shell prints it, a
 * string as it is, a string list a line each, unit as nothing, any
 * other value as eval does, without its type (Shell). *)
let answer (t : t) (phrase : string) : string =
  attempt t phrase (plain t.load)
(*e: function [[Toplevel.answer]] *)

(*s: function [[Toplevel.names]] *)
(* [names t prefix]: the values loaded whose name starts with prefix,
 * "Utils." say, without it, sorted, each with its type as printed; but
 * those that end in _, their modules' own (language.md). *)
let names (t : t) (prefix : string) : (string * string) list =
  let n = String.length prefix in
  Types.values t.load.types
  |> List.filter (fun ((q, _) : string * Types.ty) ->
         String.length q > n && String.sub q 0 n = prefix
         && q.[String.length q - 1] <> '_')
  |> List.map (fun ((q, ty) : string * Types.ty) ->
         (String.sub q n (String.length q - n), Types.show_type ty))
  |> List.sort compare
(*e: function [[Toplevel.names]] *)

(*s: function [[Toplevel.value]] *)
(* [value t phrase ty]: the phrase's value, its type ty as printed
 * ("UI.element"); Failure when it is another, the error or the
 * exception raised when there is one. *)
let value (t : t) (phrase : string) (ty : string) : 'a =
  let v, r = run t phrase in
  if Types.show_type r = ty then v else failwith (phrase ^ ": not a " ^ ty)
(*e: function [[Toplevel.value]] *)

(*s: function [[Toplevel.trace]] *)
(* [trace t name]: for the debugger (Trace), the toplevel function
 * name's code, where a known call goes (Expr.known), the arguments it
 * takes there, and a printer of argument i's value, or of the result's
 * when i is their number, by their types. Not_found if name is not such
 * a function. *)
let trace (t : t) (name : string) : int * int * (int -> 'a -> string) =
  let st = t.load.code and ts = t.load.types in
  match Hashtbl.find st.values name with
  | Emit.Gslot (_, Some (code, n)) ->
      let rec after (ty : Types.ty) (i : int) : Types.ty =
        match Types.head ts ty with
        | Types.Tcon ("->", [ _; r ]) when i > 0 -> after r (i - 1)
        | u -> u
      in
      let ty = List.assoc name (Types.values ts) in
      let typed (i : int) : Types.ty =
        match after ty i with
        | Types.Tcon ("->", [ a; _ ]) when i < n -> a
        | u -> u
      in
      (Compile.address st code, n, (fun i v -> show t.load (typed i) v))
  | _ -> raise Not_found
(*e: function [[Toplevel.trace]] *)

(*s: function [[Toplevel.load]] *)
(* [load t file text]: the module of file loaded from its text, in place of
 * the one of that name if there is one (Load.again). Its name, and "" or
 * what went wrong, with the file and, for a type or the syntax, the
 * line. *)
let load (t : t) (file : string) (text : string) : string * string =
  let error =
    try Trap.critical (fun () -> Load.again t.load file text); "" with
    | Lexer.Error (f, n, msg) -> f ^ ":" ^ string_of_int n ^ ": " ^ msg
    | Emit.Error (f, msg) -> f ^ ": " ^ msg
    | e -> file ^ ": " ^ raised e
  in
  (Sources.module_name file, error)
(*e: function [[Toplevel.load]] *)

(*s: function [[Toplevel.notes]] *)
(* [notes t file text]: the names of text, for the editor (Ide): each
 * one's start, length, role (Parser.role#, as a letter) and the start
 * of the name it is bound to, -1 for a global; then the first error,
 * the parser's or the type checker's, which checks the module against
 * the others loaded, "" if none. *)
let notes (t : t) (file : string) (text : string)
    : (int * int * char * int) list * string =
  try
    let st, items, error = Parser.notes file text in
    let m = Sources.module_name file in
    let error =
      if error <> "" then error
      else
        try
          ignore (Types.check_module (Types.without t.load.types m) file m
                    items);
          ""
        with Lexer.Error (_, n, msg) -> string_of_int n ^ ": " ^ msg
    in
    let size (i : int) : int = String.length (Lexer.show st.toks.(i).tok) in
    let start (i : int) : int =
      if i < 0 then -1 else st.toks.(i).tend - size i in
    let letter (r : Parser.role) : char =
      match r with
      | Parser.Defined -> 'd' | Parser.Param -> 'p' | Parser.Local -> 'l'
      | Parser.Field -> 'f' | Parser.Type -> 't' | Parser.Global -> 'g'
    in
    ( List.map (fun ((i, r, at) : int * Parser.role * int) ->
          (start i, size i, letter r, start at)) (List.rev st.notes),
      error )
  with
  | Lexer.Error (_, n, msg) -> ([], string_of_int n ^ ": " ^ msg)
  | e -> ([], raised e)
(*e: function [[Toplevel.notes]] *)

(*****************************************************************************)
(* The kernel's entry *)
(*****************************************************************************)

(*s: function [[Toplevel.serve]] *)
(* [serve t]: eval t, value t, answer t, names t, load t, notes t and
 * trace t at the kernel's entry, for Command. *)
let serve (t : t) : unit =
  let a = Heap.code 4 in
  let f
      : (string -> string) * (string -> string -> 'a) * (string -> string)
        * (string -> (string * string) list)
        * (string -> string -> string * string)
        * (string -> string -> (int * int * char * int) list * string)
        * (string -> int * int * (int -> 'a -> string)) =
    (eval t, value t, answer t, names t, load t, notes t, trace t)
  in
  Mem.poke a (Mem.addr f);
  Heap.add_roots a (a + 4);
  Mem.set_entry a
(*e: function [[Toplevel.serve]] *)
(*e: micro/kernel/image/Toplevel.ml *)
