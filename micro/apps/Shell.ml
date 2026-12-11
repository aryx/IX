(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Shell.mli
 *)

let prompt : string = "% "

let words (s : string) : string list =
  List.filter (fun (w : string) -> w <> "") (String.split_on_char ' ' s)

(* A word as an argument: a number as it is, any other word a string. *)
let argument (w : string) : string =
  let rec digits (i : int) : bool =
    i = String.length w
    || (String.get w i >= '0' && String.get w i <= '9' && digits (i + 1))
  in
  if w <> "" && digits 0 then w else "\"" ^ w ^ "\""

let commands () : (string * string) list = Command.names "Utils."

(* A stage of a pipe, then the stage before as its last argument: a
 * command and its words, or else a function as typed. *)
let stage (before : string) (s : string) : string =
  let arg (a : string) : string = " " ^ argument a in
  let f =
    match words s with
    | c :: args when List.mem_assoc c (commands ()) ->
        "Utils." ^ c ^ String.concat "" (List.map arg args)
    | _ -> s
  in
  if before = "" then f else f ^ " (" ^ before ^ ")"

let is_command (line : string) : bool =
  match words line with
  | c :: _ -> List.mem_assoc c (commands ())
  | [] -> false

let translate (line : string) : string =
  if is_command line then
    List.fold_left stage "" (String.split_on_char '|' line)
  else line

let rec unique (l : string list) : string list =
  match l with
  | a :: rest -> (
      match rest with b :: _ when a = b -> unique rest | _ -> a :: unique rest)
  | [] -> []

let listing (l : (string * string) list) : string =
  String.concat "\n" (List.map (fun ((n, t) : string * string) -> n ^ " : " ^ t) l)

let help (args : string list) : string =
  match args with
  | m :: _ -> listing (Command.names (m ^ "."))
  | [] ->
      let name ((q, _) : string * string) : string =
        String.sub q 0 (String.index q '.')
      in
      let loaded (m : string) : bool =
        String.length m < 6 || String.sub m 0 6 <> "Phrase"
      in
      let modules = unique (List.map name (Command.names "")) in
      listing (commands ()) ^ "\n(help M: the values of the module M, one of "
      ^ String.concat " " (List.filter loaded modules) ^ ")"

let run (line : string) : string =
  match words line with
  | [] -> ""
  | "help" :: args -> help args
  | _ ->
      if is_command line then Command.answer (translate line)
      else Command.run line

(* What a shell's viewer appends to its line, prompt included: the
 * answer, then a prompt. *)
let enter (line : string) : string =
  let n = String.length prompt in
  let typed =
    if String.length line >= n && String.sub line 0 n = prompt then
      String.sub line n (String.length line - n)
    else line
  in
  let a = run typed in
  "\n" ^ (if a = "" then "" else a ^ "\n") ^ prompt

let open_ (_ : Cap.t) : unit =
  let intro = "Commands, as Unix's: help lists them.\n" in
  ignore (Viewers.open_shell "Shell" (Texts.create (intro ^ prompt)) enter)
