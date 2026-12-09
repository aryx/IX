(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Syntax.mli
 *)

let keywords : string list =
  [ "let"; "rec"; "in"; "and"; "if"; "then"; "else"; "match"; "with";
    "fun"; "function"; "type"; "of"; "begin"; "end"; "try"; "raise";
    "when"; "as"; "mutable"; "module"; "struct"; "sig"; "val"; "open";
    "exception"; "external"; "for"; "to"; "downto"; "do"; "done";
    "while"; "true"; "false"; "not"; "assert" ]

let is_word (c : char) : bool =
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
  || c = '_' || c = '\''

let is_ocaml (file : string) : bool =
  let ends (e : string) : bool =
    let n = String.length file in
    let m = String.length e in
    n >= m && String.sub file (n - m) m = e
  in
  ends ".ml" || ends ".mli"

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
  let rec word (i : int) : int = if i < n && is_word s.[i] then word (i + 1) else i in
  let rec go (i : int) : unit =
    if i < n then begin
      let c = s.[i] in
      let j =
        if c = '(' && at (i + 1) = '*' then begin
          let e = comment (i + 2) 1 in mark i e 'c'; e end
        else if c = '"' then begin let e = str (i + 1) in mark i e 's'; e end
        else if c = '\'' && at (i + 2) = '\'' then begin mark i (i + 3) 's'; i + 3 end
        else if c = '\'' && at (i + 1) = '\\' && at (i + 3) = '\'' then begin
          mark i (i + 4) 's'; i + 4 end
        else if is_word c && c <> '\'' then begin
          let e = word i in
          if List.mem (String.sub s i (e - i)) keywords then mark i e 'k'
          else if c >= 'A' && c <= 'Z' then mark i e 'u';
          e
        end
        else i + 1
      in
      go j
    end
  in
  go 0;
  Bytes.to_string out
