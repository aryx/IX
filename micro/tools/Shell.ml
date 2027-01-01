(*s: micro/tools/Shell.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The shell: a line of commands, as Unix's, translated to a phrase and
 * run by the toplevel. A command is a value of Utils, NetUtils or Web,
 * which the toplevel knows with its type:
 *
 *     cat notes                Utils.cat "notes"
 *     cat notes | head 5       Utils.head 5 (Utils.cat "notes")
 *     1 + 2                    1 + 2: not a command, a phrase
 *
 * A word is a string, a number an int, and a stage's value the next
 * one's last argument; a stage not a command is a function as typed:
 * ls | List.length. A command's answer is printed as a shell does: a
 * string as it is, a string list a line each (Toplevel.answer); a
 * phrase's as the toplevel does, with its type: - : int = 3. In a pane
 * (view), or on the console (Console), where each line is a command.
 *
 * The files' names make directories ("micro/system/Help.md": micro/, then
 * ui/), though Files has none: ls lists the current directory, cd and
 * pwd change and print it, and a disk command's words (its type starts
 * with Cap.read or Cap.disk: cat, cp, rm) are files from it; a
 * filter's (grep, head) are not. Two directories are made of the
 * toplevel's values, as Plan 9's /proc is of its processes: /bin,
 * the commands, and /mod/M, the values of the module M, each with its
 * type.
 * micro/docs/plans/plan_micro_ix.md, "The shell", says why.
 *
 * dropped:
 * Against t-IX's rc (TinyShell), the whole language: variables and
 * their lists, quotes (a word is what spaces separate), globbing,
 * redirections, if, for, while, && and ||, functions, `{} and $status.
 * A phrase of u-ML does what they did. And the processes: a stage of a
 * pipe is a function applied, run whole before the next, not a program
 * beside the others; there is no &, and no script but a u-ML file.
 *)

(*****************************************************************************)
(* Words and paths *)
(*****************************************************************************)

(*s: constants [[Shell]] *)
(* The console's and the pane's prompt. *)
let prompt : string = "% "

(* The current directory: "" the top, no '/' at its ends. One for the
 * console and every shell's pane. *)
let dir_ : string ref = ref ""
(*e: constants [[Shell]] *)

(*s: function [[Shell.words]] *)
let words (s : string) : string list =
  String.split_on_char ' ' s |> List.filter (fun (w : string) -> w <> "")
(*e: function [[Shell.words]] *)

(*s: function [[Shell.digits]] *)
let rec digits (w : string) (i : int) : bool =
  i = String.length w
  || (String.get w i >= '0' && String.get w i <= '9' && digits w (i + 1))
(*e: function [[Shell.digits]] *)

(*s: function [[Shell.quote]] *)
let quote (s : string) : string = "\"" ^ s ^ "\""
(*e: function [[Shell.quote]] *)

(*s: function [[Shell.path]] *)
(* [path w] is w from the current directory, its . and .. resolved. *)
let path (w : string) : string =
  let full = if w <> "" && String.get w 0 = '/' then w else !dir_ ^ "/" ^ w in
  let step (up : string list) (x : string) : string list =
    if x = "" || x = "." then up
    else if x = ".." then (match up with _ :: rest -> rest | [] -> [])
    else x :: up
  in
  String.split_on_char '/' full
  |> List.fold_left step []
  |> List.rev
  |> String.concat "/"
(*e: function [[Shell.path]] *)

(*****************************************************************************)
(* The directories, files and values *)
(*****************************************************************************)

(*s: functions [[Shell]] commands and modules *)
(* The modules whose values are commands. *)
let sources : string list = [ "Utils."; "NetUtils."; "Web." ]

let commands () : (string * string) list =
  List.concat (List.map Command.names sources)
(*e: functions [[Shell]] commands and modules *)

(*s: function [[Shell.unique]] *)
(* [unique l] is the sorted list l without its repeats. *)
let rec unique (l : string list) : string list =
  match l with
  | a :: b :: rest when a = b -> unique (b :: rest)
  | a :: rest -> a :: unique rest
  | [] -> []
(*e: function [[Shell.unique]] *)

(*s: function [[Shell.modules]] *)
(* The modules loaded. *)
let modules () : string list =
  let name ((q, _) : string * string) : string =
    String.sub q 0 (String.index q '.')
  in
  unique (List.map name (Command.names ""))
(*e: function [[Shell.modules]] *)

(*s: function [[Shell.entries]] *)
(* [entries r p] is the entries of the directory p, a subdirectory's
 * name ending in '/', or None if there is no such directory. *)
let entries (r : Cap.read) (p : string) : string list option =
  match p with
  | "bin" -> Some (Command.typed (commands ()))
  | "mod" -> Some (modules () |> List.map (fun (m : string) -> m ^ "/"))
  | _ when String.starts_with "mod/" p ->
      let m = String.sub p 4 (String.length p - 4) in
      if not (List.mem m (modules ())) then None
      else Some (Command.typed (Command.names (m ^ ".")))
  | _ -> (
      let prefix = if p = "" then "" else p ^ "/" in
      let n = String.length prefix in
      let entry (f : string) : string =
        let rest = String.sub f n (String.length f - n) in
        if String.contains rest '/' then
          String.sub rest 0 (String.index rest '/' + 1)
        else rest
      in
      let under =
        Files.list r |> List.filter (fun (f : string) ->
          String.length f > n && String.starts_with prefix f
        )
      in
      let l = unique (List.sort compare (List.map entry under)) in
      match (p, l) with
      | "", _ -> Some ("bin/" :: "mod/" :: l)
      | _, [] -> None
      | _ -> Some l)
(*e: function [[Shell.entries]] *)

(*s: function [[Shell.target]] *)
let target (args : string list) : string =
  match args with w :: _ -> path w | [] -> !dir_
(*e: function [[Shell.target]] *)

(*****************************************************************************)
(* A pipe, made a phrase *)
(*****************************************************************************)

(*s: function [[Shell.stage]] *)
(* [stage r before s] is the phrase of the stage s of a pipe, the phrase
 * before given as its last argument. ls gives its entries as a list, a
 * command its words, and anything else is a function as typed. *)
let stage (r : Cap.read) (before : string) (s : string) : string =
  let f =
    match words s with
    (*s: [[Shell.stage()]] case of ls *)
    | "ls" :: args ->
        let l = match entries r (target args) with Some l -> l | None -> [] in
        "[" ^ String.concat "; " (List.map quote l) ^ "]"
    (*e: [[Shell.stage()]] case of ls *)
    | c :: args when List.mem_assoc c (commands ()) ->
        let ty = List.assoc c (commands ()) in
        let disk =
          String.starts_with "Cap.read " ty || String.starts_with "Cap.disk " ty
        in
        let arg (a : string) : string =
          if a <> "" && digits a 0 then " " ^ a
          else " " ^ quote (if disk then path a else a)
        in
        let has (m : string) : bool = List.mem_assoc c (Command.names m) in
        List.hd (List.filter has sources)
        ^ c ^ String.concat "" (List.map arg args)
    | _ -> s
  in
  if before = "" then f else f ^ " (" ^ before ^ ")"
(*e: function [[Shell.stage]] *)

(*s: function [[Shell.is_command]] *)
let is_command (line : string) : bool =
  match words line with
  | c :: _ -> c = "ls" || List.mem_assoc c (commands ())
  | [] -> false
(*e: function [[Shell.is_command]] *)

(*****************************************************************************)
(* Running a line *)
(*****************************************************************************)

(*s: function [[Shell.help]] *)
let help (args : string list) : string =
  match args with
  | m :: _ -> String.concat "\n" (Command.typed (Command.names (m ^ ".")))
  | [] ->
      String.concat "\n" (Command.typed (commands ()))
      ^ "\n(ls /bin: these; ls /mod/M: the values of the module M, one of "
      ^ String.concat " " (modules ()) ^ "; cd, pwd)"
(*e: function [[Shell.help]] *)

(*s: function [[Shell.run]] *)
(* [run r line] is the answer to line. help lists the commands, and
 * help M the values of the module M. *)
let run (r : Cap.read) (line : string) : string =
  match words line with
  | [] -> ""
  | "help" :: args -> help args
  | [ "pwd" ] -> "/" ^ !dir_
  | "cd" :: args -> (
      let p = match args with w :: _ -> path w | [] -> "" in
      match entries r p with
      | Some _ -> dir_ := p; ""
      | None -> "cd: no directory /" ^ p)
  | "ls" :: args when not (String.contains line '|') -> (
      match entries r (target args) with
      | Some l -> String.concat "\n" l
      | None -> "ls: no directory /" ^ target args)
  | _ ->
      if is_command line then
        String.split_on_char '|' line
        |> List.fold_left (stage r) ""
        |> Command.answer
      else Command.run line
(*e: function [[Shell.run]] *)

(*s: function [[Shell.enter]] *)
(* What a shell's pane appends to its line, prompt included: the
 * answer, then a prompt. *)
let enter (r : Cap.read) (line : string) : string =
  let n = String.length prompt in
  let typed =
    if String.starts_with prompt line then
      String.sub line n (String.length line - n)
    else line
  in
  let a = run r typed in
  "\n" ^ (if a = "" then "" else a ^ "\n") ^ prompt
(*e: function [[Shell.enter]] *)

(*s: function [[Shell.view]] *)
(* [view r] opens a pane of the shell, in the user's column. *)
let view (r : Cap.read) : unit =
  let intro = "Commands, as Unix's: help lists them.\n" in
  ignore
    (Panes.open_shell "Shell" (Texts.create (intro ^ prompt)) (enter r))
(*e: function [[Shell.view]] *)
(*e: micro/tools/Shell.ml *)
