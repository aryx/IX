(*s: micro/compiler/Lexer.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The lexer of u-ML: a file's text to its tokens, each with its line.
 * The keywords and symbols are those of micro/docs/language.md's
 * grammar; a keyword is a Kw, as a symbol is ("let", "->").
 *
 * dropped:
 * Against tiny-ml's lexer (TinyML's Lexer): the attributes ([@...]),
 * which it skips, u-ML having none.
 *)

(*****************************************************************************)
(* Tokens *)
(*****************************************************************************)

(*s: type [[Lexer.token]] *)
type token =
  | Int of int
  | Char of int
  | String of string
  | Lid of string  (* x, x', M.x *)
  | Uid of string  (* X, M.X *)
  | Tvar of string  (* 'a, without its quote *)
  | Kw of string
  | Eof
(*e: type [[Lexer.token]] *)

(*s: type [[Lexer.t]] *)
(* A token, its line, and the offset in the text where it ends, for the
 * editor (Parser.notes). *)
type t = { tok : token; tline : Tree.loc; tend : int }
(*e: type [[Lexer.t]] *)

(*s: exception [[Lexer.Error]] *)
(* An error: the file, its line, what is wrong. *)
exception Error of string * Tree.loc * string
(*e: exception [[Lexer.Error]] *)

(*s: constant [[Lexer.keywords]] *)
let keywords : string list =
  [ "let"; "rec"; "and"; "in"; "fun"; "function"; "match"; "with"; "try";
    "if"; "then"; "else"; "type"; "of"; "exception"; "external"; "mutable";
    "when"; "begin"; "end"; "while"; "do"; "done"; "for"; "to"; "downto";
    "true"; "false"; "mod"; "land"; "lor"; "lxor"; "lsl"; "lsr"; "asr";
    "val"; "open" ]
let keywords_ : (string, unit) Hashtbl.t = Hashtbl.create 64
let () = keywords |> List.iter (fun k -> Hashtbl.replace keywords_ k ())
(*e: constant [[Lexer.keywords]] *)

(*s: constants [[Lexer]] symbols *)
(* The symbols of two characters, tried before those of one. *)
let symbols2 : string list =
  [ "->"; "::"; ":="; "<-"; "<="; ">="; "<>"; "=="; "!="; "&&"; "||"; "~-";
    "|>" ]

let symbols1 : string = "()[]{},;:=<>+-*/^@!|._"
(*e: constants [[Lexer]] symbols *)

(*s: function [[Lexer.show]] *)
let show (t : token) : string =
  match t with
  | Int n -> string_of_int n
  | Char c -> "'" ^ String.make 1 (Char.chr c) ^ "'"
  | String s -> "\"" ^ s ^ "\""
  | Lid s -> s
  | Uid s -> s
  | Kw s -> s
  | Tvar s -> "'" ^ s
  | Eof -> "the end"
(*e: function [[Lexer.show]] *)

(*****************************************************************************)
(* Characters *)
(*****************************************************************************)

(*s: functions [[Lexer]] kinds of characters *)
let is_digit (c : char) : bool = c >= '0' && c <= '9'
let is_lower (c : char) : bool = (c >= 'a' && c <= 'z') || c = '_'
let is_upper (c : char) : bool = c >= 'A' && c <= 'Z'

let is_ident (c : char) : bool =
  is_lower c || is_upper c || is_digit c || c = '\''
(*e: functions [[Lexer]] kinds of characters *)

(*s: function [[Lexer.hex]] *)
let hex (c : char) : int =
  if is_digit c then Char.code c - 48
  else if c >= 'a' && c <= 'f' then Char.code c - 87
  else if c >= 'A' && c <= 'F' then Char.code c - 55
  else -1
(*e: function [[Lexer.hex]] *)

(*****************************************************************************)
(* The lexer *)
(*****************************************************************************)

(*s: type [[Lexer.state]] *)
(* The lexer's state: the text, where it is, its line. *)
type state = {
  file : string;
  text : string;
  mutable pos : int;
  mutable line : Tree.loc;
}
(*e: type [[Lexer.state]] *)

(*s: function [[Lexer.error]] *)
let error (st : state) (msg : string) : 'a =
  raise (Error (st.file, st.line, msg))
(*e: function [[Lexer.error]] *)

(*s: function [[Lexer.peek]] *)
let peek (st : state) (k : int) : char =
  if st.pos + k < String.length st.text then st.text.[st.pos + k] else '\000'
(*e: function [[Lexer.peek]] *)

(*s: function [[Lexer.comment]] *)
let rec comment (st : state) (depth : int) : unit =
  if st.pos >= String.length st.text then error st "a comment not closed";
  let c = peek st 0 in
  if c = '\n' then st.line <- st.line + 1;
  match c with
  | '(' when peek st 1 = '*' ->
      st.pos <- st.pos + 2;
      comment st (depth + 1)
  | '*' when peek st 1 = ')' ->
      st.pos <- st.pos + 2;
      if depth > 1 then comment st (depth - 1)
  | _ ->
      st.pos <- st.pos + 1;
      comment st depth
(*e: function [[Lexer.comment]] *)

(*s: function [[Lexer.char_in]] *)
(* [char_in st]: a char of a string or a char literal, its escapes
 * read. *)
let char_in (st : state) : int =
  let c = peek st 0 in
  st.pos <- st.pos + 1;
  if c <> '\\' then Char.code c
  else
    let e = peek st 0 in
    st.pos <- st.pos + 1;
    match e with
    | 'n' -> 10
    | 't' -> 9
    | 'r' -> 13
    | '\\' | '"' | '\'' -> Char.code e
    | _ when is_digit e && is_digit (peek st 0) && is_digit (peek st 1) ->
        let n = ((Char.code e - 48) * 100) + ((Char.code (peek st 0) - 48) * 10)
                + (Char.code (peek st 1) - 48) in
        st.pos <- st.pos + 2;
        n
    | _ -> error st ("an unknown escape \\" ^ String.make 1 e)
(*e: function [[Lexer.char_in]] *)

(*s: function [[Lexer.string_lit]] *)
let string_lit (st : state) : token =
  let b = Buffer.create 16 in
  while peek st 0 <> '"' do
    if st.pos >= String.length st.text then error st "a string not closed";
    if peek st 0 = '\n' then st.line <- st.line + 1;
    Buffer.add_char b (Char.chr (char_in st))
  done;
  st.pos <- st.pos + 1;
  String (Buffer.contents b)
(*e: function [[Lexer.string_lit]] *)

(*s: function [[Lexer.quoted]] *)
(* [quoted st]: {|...|}, its text as it is, with no escape. *)
let quoted (st : state) : token =
  let start = st.pos in
  while not (peek st 0 = '|' && peek st 1 = '}') do
    if st.pos >= String.length st.text then error st "a string not closed";
    if peek st 0 = '\n' then st.line <- st.line + 1;
    st.pos <- st.pos + 1
  done;
  st.pos <- st.pos + 2;
  String (String.sub st.text start (st.pos - 2 - start))
(*e: function [[Lexer.quoted]] *)

(*s: function [[Lexer.number]] *)
let number (st : state) : token =
  let start = st.pos in
  let base = if peek st 0 = '0' && peek st 1 = 'x' then 16 else 10 in
  if base = 16 then st.pos <- st.pos + 2;
  let n = ref 0 in
  while hex (peek st 0) >= 0 && hex (peek st 0) < base || peek st 0 = '_' do
    let d = hex (peek st 0) in
    (* u-ML's ints are 30 bits: 536870911 at most *)
    if peek st 0 <> '_' && !n > (0x1fffffff - d) / base then
      error st "an integer beyond 30 bits";
    if peek st 0 <> '_' then n := (!n * base) + d;
    st.pos <- st.pos + 1
  done;
  if st.pos = start then error st "a number expected";
  Int !n
(*e: function [[Lexer.number]] *)

(*s: function [[Lexer.ident]] *)
let ident (st : state) : string =
  let start = st.pos in
  while is_ident (peek st 0) do st.pos <- st.pos + 1 done;
  String.sub st.text start (st.pos - start)
(*e: function [[Lexer.ident]] *)

(*s: function [[Lexer.name]] *)
(* [name st]: x, X, or a path, M.x or M.X, one token. *)
let rec name (st : state) : token =
  let s = ident st in
  let next = peek st 1 in
  match () with
  | _ when is_lower s.[0] -> Lid s
  | _ when peek st 0 = '.' && (is_lower next || is_upper next) -> (
      st.pos <- st.pos + 1;
      match name st with
      | Lid x -> Lid (s ^ "." ^ x)
      | Uid x -> Uid (s ^ "." ^ x)
      | t -> t)
  | _ -> Uid s
(*e: function [[Lexer.name]] *)

(*s: function [[Lexer.symbol]] *)
let symbol (st : state) : token =
  let two =
    String.sub st.text st.pos (min 2 (String.length st.text - st.pos))
  in
  match () with
  | _ when List.mem two symbols2 ->
      st.pos <- st.pos + 2;
      Kw two
  | _ when String.contains symbols1 (peek st 0) ->
      st.pos <- st.pos + 1;
      Kw (String.make 1 (peek st (-1)))
  | _ -> error st ("an unexpected character " ^ String.make 1 (peek st 0))
(*e: function [[Lexer.symbol]] *)

(*s: function [[Lexer.next]] *)
(* [next st]: the next token, the blanks and comments before it
 * skipped. *)
let rec next (st : state) : token =
  let c = peek st 0 in
  match c with
  | _ when st.pos >= String.length st.text -> Eof
  | '\n' | ' ' | '\t' | '\r' ->
      if c = '\n' then st.line <- st.line + 1;
      st.pos <- st.pos + 1;
      next st
  | '(' when peek st 1 = '*' ->
      st.pos <- st.pos + 2;
      comment st 1;
      next st
  | _ when is_digit c -> number st
  | '"' ->
      st.pos <- st.pos + 1;
      string_lit st
  | '{' when peek st 1 = '|' ->
      st.pos <- st.pos + 2;
      quoted st
  | '\'' when peek st 2 = '\'' || peek st 1 = '\\' ->
      st.pos <- st.pos + 1;
      let n = char_in st in
      if peek st 0 <> '\'' then error st "a char not closed";
      st.pos <- st.pos + 1;
      Char n
  | '\'' ->
      st.pos <- st.pos + 1;
      Tvar (ident st)
  | _ when is_upper c -> name st
  | _ when is_lower c && not (c = '_' && not (is_ident (peek st 1))) ->
      let s = ident st in
      if Hashtbl.mem keywords_ s then Kw s else Lid s
  | _ -> symbol st
(*e: function [[Lexer.next]] *)

(*s: functions [[Lexer]] all the tokens *)
(* [all st acc]: the tokens read before (acc, the last first), then
 * those from st's place on. *)
let rec all (st : state) (acc : t list) : t list =
  let tok = next st in
  let t = { tok; tline = st.line; tend = st.pos } in
  if tok = Eof then List.rev (t :: acc) else all st (t :: acc)

let tokens (file : string) (text : string) : t array =
  Array.of_list (all { file; text; pos = 0; line = 1 } [])
(*e: functions [[Lexer]] all the tokens *)
(*e: micro/compiler/Lexer.ml *)
