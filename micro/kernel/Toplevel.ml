(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Toplevel.mli
 *)

type t = { load : Load.t; env : Cap.t; mutable n : int }

let create (l : Load.t) (env : Cap.t) : t = { load = l; env; n = 0 }

(* The value v of type ty, as OCaml's toplevel prints it. *)
let rec show (ts : Types.state) (ty : Types.ty) (v : 'a) : string =
  match Types.head ts ty with
  | Types.Tcon ("int", []) -> string_of_int (magic_ v)
  | Types.Tcon ("bool", []) -> if magic_ v then "true" else "false"
  | Types.Tcon ("char", []) -> "'" ^ String.make 1 (magic_ v) ^ "'"
  | Types.Tcon ("string", []) -> "\"" ^ magic_ v ^ "\""
  | Types.Tcon ("unit", []) -> "()"
  | Types.Tcon ("->", _) -> "<fun>"
  | Types.Tcon ("list", [ a ]) ->
      "[" ^ String.concat "; " (elements ts a v) ^ "]"
  | Types.Tcon ("*", tys) ->
      let fields = List.mapi (fun i t -> show ts t (field_ v i)) tys in
      "(" ^ String.concat ", " fields ^ ")"
  | Types.Tcon ("Stdlib.option", [ a ]) ->
      if is_int_ v then "None" else "Some " ^ show ts a (field_ v 0)
  | _ -> "<abstr>"

and elements (ts : Types.state) (a : Types.ty) (v : 'a) : string list =
  if is_int_ v then [] else show ts a (field_ v 0) :: elements ts a (field_ v 1)

(* The phrase compiled and run: its value and its type. *)
let run (t : t) (phrase : string) : 'a * Types.ty =
  t.n <- t.n + 1;
  let m = "Phrase" ^ string_of_int t.n in
  let text = "let it = fun (env : Cap.t) -> (" ^ phrase ^ "\n)\n" in
  let ts = t.load.types in
  try
    let items, ty = Types.check_phrase ts m (Parser.parse "phrase" text) in
    Load.run_checked t.load "phrase" m items;
    let slot = Compile.global t.load.code (m ^ ".it") in
    let f : Cap.t -> 'a = Mem.obj (Mem.peek slot) in
    let v = f t.env in
    match Types.head ts ty with
    | Types.Tcon ("->", [ _; r ]) -> (v, r)
    | _ -> failwith "Toplevel.run"
  with Compile.Error (file, msg) ->
    (* what was compiled of the phrase, dropped *)
    ignore (Compile.link t.load.code);
    raise (Compile.Error (file, msg))

(* The phrase run, its value given to out with its type; or what went
 * wrong. *)
let attempt (t : t) (phrase : string) (out : Types.ty -> 'a -> string)
    : string =
  try
    let v, r = run t phrase in
    out r v
  with
  | Lexer.Error (_, _, msg) -> msg
  | Compile.Error (_, msg) -> msg
  | e -> "exception " ^ field_ e 0

let eval (t : t) (phrase : string) : string =
  attempt t phrase (fun (r : Types.ty) (v : 'a) ->
      "- : " ^ Types.show_type r ^ " = " ^ show t.load.types r v)

let rec strings (v : 'a) : string list =
  if is_int_ v then [] else magic_ (field_ v 0) :: strings (field_ v 1)

(* As a shell prints v: a string as it is, a string list a line each. *)
let plain (ts : Types.state) (ty : Types.ty) (v : 'a) : string =
  let is_string (a : Types.ty) : bool =
    match Types.head ts a with Types.Tcon ("string", []) -> true | _ -> false
  in
  match Types.head ts ty with
  | Types.Tcon ("unit", []) -> ""
  | Types.Tcon ("list", [ a ]) when is_string a -> String.concat "\n" (strings v)
  | _ -> if is_string ty then magic_ v else show ts ty v

let answer (t : t) (phrase : string) : string =
  attempt t phrase (plain t.load.types)

let names (t : t) (prefix : string) : (string * string) list =
  let n = String.length prefix in
  let mine ((q, _) : string * Types.ty) : bool =
    String.length q > n && String.sub q 0 n = prefix
  in
  let name ((q, ty) : string * Types.ty) : string * string =
    (String.sub q n (String.length q - n), Types.show_type ty)
  in
  List.sort compare (List.map name (List.filter mine (Types.values t.load.types)))

let value (t : t) (phrase : string) (ty : string) : 'a =
  let v, r = run t phrase in
  if Types.show_type r = ty then v else failwith (phrase ^ ": not a " ^ ty)

let serve (t : t) : unit =
  let a = Heap.code 4 in
  let f
      : (string -> string) * (string -> string -> 'a) * (string -> string)
        * (string -> (string * string) list) =
    (eval t, value t, answer t, names t)
  in
  Mem.poke a (Mem.addr f);
  Heap.add_roots a (a + 4);
  Mem.set_entry a
