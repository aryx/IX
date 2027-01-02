(*s: micro/editor/Syntax.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * OCaml's highlighting, by the characters alone: the style of each
 * character of a text (Texts.style, a program's), scanned anew when
 * the text changes, so it is right while the text is typed in and
 * nothing of it is stored with the file. The kinds are those of the
 * author's own editor, efuns, that a scan can find: the keywords by
 * kind, a name after let, rec or and (defined), a capitalized name
 * after module or before a dot (a module) or not (a constructor), a
 * lowercase one after a dot that follows no module (a field), numbers,
 * strings and characters, comments (nested) and syncweb's marks,
 * punctuation and operators. Not OCaml's lexer: a quote is a
 * character's only when it closes two or three characters on (so 'a is
 * a type variable), and a string's escapes are \ and the next.
 *
 * dropped:
 * Against t-IX's emacs' colours (TinyEditorScreen's faces): C, and the
 * cache that keeps a line's colours while the line is the same string.
 * Against efuns: what needs the program parsed, such as a field where
 * its record is defined, a parameter and a local, a type, and how often
 * a name is used.
 *)

(*****************************************************************************)
(* The words *)
(*****************************************************************************)

(*s: constant [[Syntax.keywords]] *)
(* The keywords, by their style; true and false are constructors. *)
let keywords : (Texts.style * string list) list =
  [ (Texts.Control, [ "if"; "then"; "else"; "match"; "with"; "when" ]);
    (Texts.Loop, [ "for"; "to"; "downto"; "do"; "done"; "while" ]);
    (Texts.Exn, [ "try"; "raise"; "exception"; "assert" ]);
    (Texts.Modular,
     [ "module"; "struct"; "sig"; "open"; "include"; "functor" ]);
    (Texts.Constructor, [ "true"; "false" ]);
    (Texts.Keyword,
     [ "let"; "rec"; "in"; "and"; "fun"; "function"; "type"; "of";
       "begin"; "end"; "as"; "mutable"; "val"; "external"; "not" ]) ]
(*e: constant [[Syntax.keywords]] *)

(*s: function [[Syntax.keyword]] *)
let keyword (w : string) : Texts.style option =
  let rec find (l : (Texts.style * string list) list) : Texts.style option =
    match l with
    | [] -> None
    | (k, ws) :: rest -> if List.mem w ws then Some k else find rest
  in
  find keywords
(*e: function [[Syntax.keyword]] *)

(*s: functions [[Syntax]] words *)
let is_word (c : char) : bool =
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
  || c = '_' || c = '\''

(* [word s i]: the end of the word from i. *)
let rec word (s : string) (i : int) : int =
  if i < String.length s && is_word s.[i] then word s (i + 1) else i

(* Whether the word before the dot at i is a module's: the map of
 * List.map is no field. *)
let after_module (s : string) (i : int) : bool =
  let rec back (j : int) : int =
    if j > 0 && is_word s.[j - 1] then back (j - 1) else j in
  let a = back i in
  a < i && s.[a] >= 'A' && s.[a] <= 'Z'
(*e: functions [[Syntax]] words *)

(*****************************************************************************)
(* Comments and strings *)
(*****************************************************************************)

(*s: functions [[Syntax]] comments and strings *)
(* The character at i, a space past the end. *)
let at (s : string) (i : int) : char =
  if i < String.length s then s.[i] else ' '

(* [comment s i depth]: the end of the comment from i, after its
 * opening, depth deep. *)
let rec comment (s : string) (i : int) (depth : int) : int =
  match (at s i, at s (i + 1)) with
  | _ when i >= String.length s || depth = 0 -> i
  | '(', '*' -> comment s (i + 2) (depth + 1)
  | '*', ')' -> comment s (i + 2) (depth - 1)
  | _ -> comment s (i + 1) depth

(* Whether the comment that opens at i is one of the marks that syncweb
 * puts around a piece of the literate book: s:, e: or x: right after
 * the opening, with no space. *)
let is_mark (s : string) (i : int) : bool =
  String.contains "sex" (at s (i + 2)) && at s (i + 3) = ':'

(* [str s i]: the end of the string from i, after its opening quote. *)
let rec str (s : string) (i : int) : int =
  match at s i with
  | _ when i >= String.length s -> i + 1
  | '"' -> i + 1
  | '\\' -> str s (i + 2)
  | _ -> str s (i + 1)

(* [quoted s i]: the same for a string between {| and |}. *)
let rec quoted (s : string) (i : int) : int =
  match (at s i, at s (i + 1)) with
  | _ when i >= String.length s -> i
  | '|', '}' -> i + 2
  | _ -> quoted s (i + 1)
(*e: functions [[Syntax]] comments and strings *)

(*****************************************************************************)
(* The styles of a text *)
(*****************************************************************************)

(*s: function [[Syntax.mark]] *)
(* [mark out a b l]: the characters from a to b, b excluded, given the
 * style l. *)
let mark (out : bytes) (a : int) (b : int) (l : Texts.style) : unit =
  let k = Texts.style_byte l in
  for i = a to min b (Bytes.length out) - 1 do Bytes.set out i k done

(* [put out a b l]: the same, then b, where the next starts. *)
let put (out : bytes) (a : int) (b : int) (l : Texts.style) : int =
  mark out a b l;
  b
(*e: function [[Syntax.mark]] *)

(*s: function [[Syntax.word_style]] *)
(* The style of the word w at i, n the name's style that the word before
 * asks (Defined after let), if any. *)
let word_style (s : string) (i : int) (w : string) (n : Texts.style option)
    : Texts.style =
  let c = s.[i] in
  match (keyword w, n) with
  | Some l, _ -> l
  | None, _ when c >= '0' && c <= '9' -> Texts.Number
  | None, Some l -> l
  | None, _ when c >= 'A' && c <= 'Z' ->
      if at s (i + String.length w) = '.' then Texts.Module
      else Texts.Constructor
  | None, None ->
      if i > 0 && s.[i - 1] = '.' && not (after_module s (i - 1)) then
        Texts.Field
      else Texts.Plain
(*e: function [[Syntax.word_style]] *)

(*s: function [[Syntax.next]] *)
(* [next s out i name]: the style of what starts at i marked in out;
 * where the next starts. name is the style that a word after the one
 * at i is to have: let, rec and and say the next word is defined,
 * mutable that it is a field, and module that it is a module; spaces
 * keep it, anything else forgets it. *)
let next (s : string) (out : bytes) (i : int)
    (name : Texts.style option ref) : int =
  let n = !name in
  match s.[i] with
  (* opti: the spaces first, the most frequent, before the tests of
   * the other cases: a key typed in Desktop.ml's pane, which scans its
   * styles again, 21% faster *)
  | ' ' | '\n' -> i + 1
  | c -> (
      name := None;
      match c with
      | '(' when at s (i + 1) = '*' ->
          put out i (comment s (i + 2) 1)
            (if is_mark s i then Texts.Mark else Texts.Comment)
      | '"' -> put out i (str s (i + 1)) Texts.Literal
      | '{' when at s (i + 1) = '|' ->
          put out i (quoted s (i + 2)) Texts.Literal
      | '\'' when at s (i + 2) = '\'' -> put out i (i + 3) Texts.Literal
      | '\'' when at s (i + 1) = '\\' && at s (i + 3) = '\'' ->
          put out i (i + 4) Texts.Literal
      | _ when is_word c && c <> '\'' ->
          let e = word s i in
          let w = String.sub s i (e - i) in
          if w = "let" || w = "rec" || w = "and" then
            name := Some Texts.Defined
          else if w = "mutable" then name := Some Texts.Field
          else if w = "module" then name := Some Texts.Module;
          put out i e (word_style s i w n)
      | '(' | ')' | '[' | ']' | '{' | '}' | ';' | ',' | '.' ->
          put out i (i + 1) Texts.Punctuation
      | '+' | '-' | '*' | '/' | '=' | '<' | '>' | '@' | '^' | '|' | '&'
      | '!' | ':' | '~' | '%' | '$' | '?' | '#' ->
          put out i (i + 1) Texts.Operator
      | _ -> i + 1)
(*e: function [[Syntax.next]] *)

(*s: function [[Syntax.styles]] *)
let styles (s : string) : string =
  let out = Bytes.make (String.length s) (Texts.style_byte Texts.Plain) in
  let name = ref None in
  let i = ref 0 in
  while !i < String.length s do i := next s out !i name done;
  Bytes.to_string out
(*e: function [[Syntax.styles]] *)
(*e: micro/editor/Syntax.ml *)
