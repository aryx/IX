(*s: micro/ui/Syntax.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * OCaml's highlighting, as basic as can be: the class of each
 * character of a text, scanned anew at each draw, so it is right while
 * the text is typed in and nothing of it is stored with the file. The
 * classes, a byte a character: 'k' a keyword, 'c' a comment (nested),
 * 'm' a mark of syncweb's, 's' a string or a character, 'u' a
 * capitalized name (a module or a constructor), ' ' the rest. Not
 * OCaml's lexer: a quote is a character's only when it closes two or
 * three characters on (so 'a is a type variable), and a string's
 * escapes are \ and the next.
 *
 * dropped:
 * Against t-IX's emacs' colours (TinyEditorScreen's faces): C, and the
 * cache that keeps a line's colours while the line is the same string.
 *)

(*****************************************************************************)
(* The words *)
(*****************************************************************************)

(*s: constant [[Syntax.keywords]] *)
let keywords : string list =
  [ "let"; "rec"; "in"; "and"; "if"; "then"; "else"; "match"; "with";
    "fun"; "function"; "type"; "of"; "begin"; "end"; "try"; "raise";
    "when"; "as"; "mutable"; "module"; "struct"; "sig"; "val"; "open";
    "exception"; "external"; "for"; "to"; "downto"; "do"; "done";
    "while"; "true"; "false"; "not"; "assert" ]
(*e: constant [[Syntax.keywords]] *)

(*s: functions [[Syntax]] words *)
let is_word (c : char) : bool =
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
  || c = '_' || c = '\''

(* [word s i]: the end of the word from i. *)
let rec word (s : string) (i : int) : int =
  if i < String.length s && is_word s.[i] then word s (i + 1) else i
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
(*e: functions [[Syntax]] comments and strings *)

(*****************************************************************************)
(* The classes of a text *)
(*****************************************************************************)

(*s: function [[Syntax.mark]] *)
(* [mark out a b k]: the characters from a to b, b excluded, given the
 * class k. *)
let mark (out : bytes) (a : int) (b : int) (k : char) : unit =
  for i = a to min b (Bytes.length out) - 1 do Bytes.set out i k done
(*e: function [[Syntax.mark]] *)

(*s: function [[Syntax.next]] *)
(* [next s out i]: the class of what starts at i marked in out; where
 * the next starts. *)
let next (s : string) (out : bytes) (i : int) : int =
  match s.[i] with
  | '(' when at s (i + 1) = '*' ->
      let e = comment s (i + 2) 1 in
      mark out i e (if is_mark s i then 'm' else 'c');
      e
  | '"' ->
      let e = str s (i + 1) in
      mark out i e 's';
      e
  | '\'' when at s (i + 2) = '\'' -> mark out i (i + 3) 's'; i + 3
  | '\'' when at s (i + 1) = '\\' && at s (i + 3) = '\'' ->
      mark out i (i + 4) 's';
      i + 4
  | c when is_word c && c <> '\'' ->
      let e = word s i in
      if List.mem (String.sub s i (e - i)) keywords then mark out i e 'k'
      else if c >= 'A' && c <= 'Z' then mark out i e 'u';
      e
  | _ -> i + 1
(*e: function [[Syntax.next]] *)

(*s: function [[Syntax.classes]] *)
let classes (s : string) : string =
  let out = Bytes.make (String.length s) ' ' in
  let i = ref 0 in
  while !i < String.length s do i := next s out !i done;
  Bytes.to_string out
(*e: function [[Syntax.classes]] *)
(*e: micro/ui/Syntax.ml *)
