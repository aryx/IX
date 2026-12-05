(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Allowed.mli *)

(* a/b/C.ml and b/C.ml, or C.ml: one ends with the other, at a / *)
let same_file (a : string) (b : string) : bool =
  let ends (long : string) (short : string) : bool =
    String.ends_with ~suffix:short long
    && (String.length long = String.length short
        || long.[String.length long - String.length short - 1] = '/') in
  ends a b || ends b a

(* the message's first word: "swallowed" of "swallowed: in Maild..." *)
let first_word (msg : string) : string =
  let n = String.length msg in
  let rec go i =
    if i < n && msg.[i] <> ':' && msg.[i] <> ' ' then go (i + 1) else i in
  String.sub msg 0 (go 0)

let allowed (analysis : string) (file : string) (line : int) (msg : string)
    : bool =
  let accepts (f : string) ((first, last, what) : int * int * string) : bool =
    first <= line && line <= last && same_file f file
    && (what = analysis || what = first_word msg) in
  line > 0
  && Hashtbl.fold (fun f a (found : bool) -> found || accepts f a)
       Annotations.allows false

let allowed_line (analysis : string) (report : string) : bool =
  match String.split_on_char ':' report with
  | file :: line :: _ -> (
      match int_of_string_opt line with
      | Some l ->
          (* (the message after "file:line: ") *)
          let skip = String.length file + String.length line + 3 in
          skip <= String.length report
          && allowed analysis file l
               (String.sub report skip (String.length report - skip))
      | None -> false)
  | _ -> false
