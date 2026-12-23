(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * OCaml's highlighting, as basic as can be: the class of each
 * character of a text, scanned anew at each draw, so it is right while
 * the text is typed in and nothing of it is stored with the file. The
 * classes, a byte a character: 'k' a keyword, 'c' a comment (nested),
 * 's' a string or a character, 'u' a capitalized name (a module or a
 * constructor), ' ' the rest. Not OCaml's lexer: a quote is a
 * character's only when it closes two or three characters on (so 'a
 * is a type variable), and a string's escapes are \ and the next.
 *
 * dropped:
 * Against t-IX's emacs' colours (TinyEditorScreen's faces): C, and the
 * cache that keeps a line's colours while the line is the same string.
 *)

(*****************************************************************************)
(* The words *)
(*****************************************************************************)

let keywords : string list =
  [ "let"; "rec"; "in"; "and"; "if"; "then"; "else"; "match"; "with";
    "fun"; "function"; "type"; "of"; "begin"; "end"; "try"; "raise";
    "when"; "as"; "mutable"; "module"; "struct"; "sig"; "val"; "open";
    "exception"; "external"; "for"; "to"; "downto"; "do"; "done";
    "while"; "true"; "false"; "not"; "assert" ]

let is_word (c : char) : bool =
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
  || c = '_' || c = '\''

(*****************************************************************************)
(* The classes of a text *)
(*****************************************************************************)

let classes (s : string) : string =
  let n = String.length s in
  let out = Bytes.make n ' ' in
  let at (i : int) : char = if i < n then s.[i] else ' ' in
  let mark (a : int) (b : int) (k : char) : unit =
    for i = a to min b n - 1 do Bytes.set out i k done
  in
  (* the end of the comment from i, after its opening, depth deep *)
  let rec comment (i : int) (depth : int) : int =
    if i >= n || depth = 0 then i
    else if at i = '(' && at (i + 1) = '*' then comment (i + 2) (depth + 1)
    else if at i = '*' && at (i + 1) = ')' then comment (i + 2) (depth - 1)
    else comment (i + 1) depth
  in
  let rec str (i : int) : int =
    if i >= n || at i = '"' then i + 1
    else if at i = '\\' then str (i + 2)
    else str (i + 1)
  in
  let rec word (i : int) : int =
    if i < n && is_word s.[i] then word (i + 1) else i
  in
  (* the class of what starts at i marked; where the next starts *)
  let next (i : int) : int =
    match s.[i] with
    | '(' when at (i + 1) = '*' ->
        let e = comment (i + 2) 1 in
        mark i e 'c';
        e
    | '"' ->
        let e = str (i + 1) in
        mark i e 's';
        e
    | '\'' when at (i + 2) = '\'' -> mark i (i + 3) 's'; i + 3
    | '\'' when at (i + 1) = '\\' && at (i + 3) = '\'' ->
        mark i (i + 4) 's';
        i + 4
    | c when is_word c && c <> '\'' ->
        let e = word i in
        if List.mem (String.sub s i (e - i)) keywords then mark i e 'k'
        else if c >= 'A' && c <= 'Z' then mark i e 'u';
        e
    | _ -> i + 1
  in
  let rec go (i : int) : unit = if i < n then go (next i) in
  go 0;
  Bytes.to_string out
