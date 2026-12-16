(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The shell: a line of commands, as Unix's, translated to a phrase and
 * run by the toplevel. A command is a value of Utils (or of Web), which
 * the toplevel knows with its type:
 *
 *     cat notes                Utils.cat "notes"
 *     cat notes | head 5       Utils.head 5 (Utils.cat "notes")
 *     1 + 2                    1 + 2: not a command, a phrase
 *
 * A word is a string, a number an int, and a stage's value the next
 * one's last argument; a stage not a command is a function as typed:
 * ls | List.length. A command's answer is printed as a shell does: a
 * string as it is, a string list a line each (Toplevel.answer); a
 * phrase's as the toplevel does, with its type: - : int = 3. In a viewer
 * (view), or on the console (Console), where each line is a command.
 *
 * The files' names make directories ("micro/ui/Help.md": micro/, then
 * ui/), though Files has none: ls lists the current directory, cd and
 * pwd change and print it, and a disk command's words (its type starts
 * with Cap.t: cat, cp, rm) are files from it; a filter's (grep, head)
 * are not. Two directories are made of the toplevel's values, as Plan
 * 9's /proc is of its processes: /bin, Utils' and Web's, the
 * commands, and /mod/M, the module M's, each with its type.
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

(* The console's and the viewer's prompt. *)
let prompt : string = "% "

(* The current directory: "" the top, no '/' at its ends. One for the
 * console and every shell's viewer. *)
let dir_ : string ref = ref ""

let words (s : string) : string list =
  List.filter (fun (w : string) -> w <> "") (String.split_on_char ' ' s)

let rec digits (w : string) (i : int) : bool =
  i = String.length w
  || (String.get w i >= '0' && String.get w i <= '9' && digits w (i + 1))

let quote (s : string) : string = "\"" ^ s ^ "\""

(* w against the current directory, its . and .. done. *)
let path (w : string) : string =
  let full = if w <> "" && String.get w 0 = '/' then w else !dir_ ^ "/" ^ w in
  let step (up : string list) (x : string) : string list =
    if x = "" || x = "." then up
    else if x = ".." then (match up with _ :: rest -> rest | [] -> [])
    else x :: up
  in
  String.concat "/"
    (List.rev (List.fold_left step [] (String.split_on_char '/' full)))

let starts (p : string) (s : string) : bool =
  String.length s >= String.length p
  && String.sub s 0 (String.length p) = p

let commands () : (string * string) list =
  Command.names "Utils." @ Command.names "Web."

let rec unique (l : string list) : string list =
  match l with
  | a :: rest -> (
      match rest with b :: _ when a = b -> unique rest | _ -> a :: unique rest)
  | [] -> []

let modules () : string list =
  let name ((q, _) : string * string) : string =
    String.sub q 0 (String.index q '.')
  in
  List.filter
    (fun (m : string) -> not (starts "Phrase" m))
    (unique (List.map name (Command.names "")))

let typed (l : (string * string) list) : string list =
  List.map (fun ((n, t) : string * string) -> n ^ " : " ^ t) l

(* The entries of the directory p, a subdirectory's with a '/' after;
 * None if there is none. /bin and /mod are made of the toplevel's
 * values: /bin Utils' and Web's, /mod/M the module M's. *)
let entries (env : Cap.t) (p : string) : string list option =
  if p = "bin" then Some (typed (commands ()))
  else if p = "mod" then
    Some (List.map (fun (m : string) -> m ^ "/") (modules ()))
  else if starts "mod/" p then begin
    let m = String.sub p 4 (String.length p - 4) in
    if List.mem m (modules ()) then Some (typed (Command.names (m ^ ".")))
    else None
  end
  else begin
    let prefix = if p = "" then "" else p ^ "/" in
    let n = String.length prefix in
    let entry (f : string) : string =
      let rest = String.sub f n (String.length f - n) in
      if String.contains rest '/' then
        String.sub rest 0 (String.index rest '/' + 1)
      else rest
    in
    let under =
      List.filter
        (fun (f : string) -> String.length f > n && starts prefix f)
        (Files.list env.disk)
    in
    let l = unique (List.sort compare (List.map entry under)) in
    if p = "" then Some ("bin/" :: "mod/" :: l)
    else match l with [] -> None | _ -> Some l
  end

let target (args : string list) : string =
  match args with w :: _ -> path w | [] -> !dir_

(* A stage of a pipe, then the stage before as its last argument: ls's
 * entries as a list, a command and its words (a disk command's words
 * are files, from the current directory), or else a function as
 * typed. *)
let stage (env : Cap.t) (before : string) (s : string) : string =
  let f =
    match words s with
    | "ls" :: args ->
        let l = match entries env (target args) with Some l -> l | None -> [] in
        "[" ^ String.concat "; " (List.map quote l) ^ "]"
    | c :: args when List.mem_assoc c (commands ()) ->
        let disk = starts "Cap.t " (List.assoc c (commands ())) in
        let arg (a : string) : string =
          if a <> "" && digits a 0 then " " ^ a
          else " " ^ quote (if disk then path a else a)
        in
        (if List.mem_assoc c (Command.names "Web.") then "Web." else "Utils.")
        ^ c ^ String.concat "" (List.map arg args)
    | _ -> s
  in
  if before = "" then f else f ^ " (" ^ before ^ ")"

let is_command (line : string) : bool =
  match words line with
  | c :: _ -> c = "ls" || List.mem_assoc c (commands ())
  | [] -> false

let help (args : string list) : string =
  match args with
  | m :: _ -> String.concat "\n" (typed (Command.names (m ^ ".")))
  | [] ->
      String.concat "\n" (typed (commands ()))
      ^ "\n(ls /bin: these; ls /mod/M: the values of the module M, one of "
      ^ String.concat " " (modules ()) ^ "; cd, pwd)"

(* run env line: its answer; help lists the commands, help M the values
 * of the module M. *)
let run (env : Cap.t) (line : string) : string =
  match words line with
  | [] -> ""
  | "help" :: args -> help args
  | [ "pwd" ] -> "/" ^ !dir_
  | "cd" :: args -> (
      let p = match args with w :: _ -> path w | [] -> "" in
      match entries env p with
      | Some _ -> dir_ := p; ""
      | None -> "cd: no directory /" ^ p)
  | "ls" :: args when not (String.contains line '|') -> (
      match entries env (target args) with
      | Some l -> String.concat "\n" l
      | None -> "ls: no directory /" ^ target args)
  | _ ->
      if is_command line then
        Command.answer
          (List.fold_left (stage env) "" (String.split_on_char '|' line))
      else Command.run line

(* What a shell's viewer appends to its line, prompt included: the
 * answer, then a prompt. *)
let enter (env : Cap.t) (line : string) : string =
  let n = String.length prompt in
  let typed =
    if String.length line >= n && String.sub line 0 n = prompt then
      String.sub line n (String.length line - n)
    else line
  in
  let a = run env typed in
  "\n" ^ (if a = "" then "" else a ^ "\n") ^ prompt

(* view env: a viewer of the shell, in the user's track. *)
let view (env : Cap.t) : unit =
  let intro = "Commands, as Unix's: help lists them.\n" in
  ignore
    (Viewers.open_shell "Shell" (Texts.create (intro ^ prompt)) (enter env))
