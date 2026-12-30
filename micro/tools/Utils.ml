(*s: micro/tools/Utils.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The utilities, as functions to apply at the toplevel: t-IX's
 * tiny-utils (cat, ls, wc, grep...) without the programs. A filter is
 * a function from a string to a value, and a pipe is an application:
 *
 *     t-IX:  grep let Edit.ml | wc -l
 *     u-IX:  List.length (Utils.grep "let" (Utils.cat env.read "Edit.ml"))
 *
 * What is lost is the stream: the whole text is in memory before the
 * first function starts, where cat prints each piece as it is read. What
 * is won: a result keeps its type (wc's three ints, grep's lines, a
 * list to give List.length), not text that each program parses again.
 *
 * The shell takes every value of this module for a command (Shell), so a
 * helper is local to the function it helps, unless it is worth a
 * command itself, as lines() is.
 *
 * dropped:
 * Of t-IX's utils, only ls, cat, cp, rm, wc, grep, sort and date are
 * here, and with no option: not mv, tail, tee, xd, cmp, seq, echo, test,
 * du, walk and the others, nor ls -l (a file has only its name and its
 * bytes), nor utils' fold over a tree of directories, which Files does
 * not have. grep's patterns are substrings, not regular expressions.
 * head, load and uptime are u-IX's own; get and ping are t-IX's programs of
 * those names in C (user/get.c, user/ping.c), here a function each.
 *)

(*****************************************************************************)
(* Files *)
(*****************************************************************************)

(*s: functions [[Utils]] files *)
(* The files, in the order of the directory. *)
let ls (r : Cap.read) : string list = Files.list r
let cat (r : Cap.read) (file : string) : string = Files.read r file

(* [cp d from to_] copies the file from to the file to_. *)
let cp (d : Cap.disk) (from : string) (to_ : string) : unit =
  Files.write d to_ (Files.read (Cap.read d) from)

let rm (d : Cap.disk) (file : string) : unit = Files.remove d file

(* [load r file] compiles and runs the module of file, as Edit.load does
 * a pane's text, and gives its values: load prog.ml, then
 * Prog.main (). *)
let load (r : Cap.read) (file : string) : string list =
  Command.load file (Files.read r file)
(*e: functions [[Utils]] files *)

(*****************************************************************************)
(* Two commands that go wrong *)
(*****************************************************************************)

(*s: functions [[Utils]] mistakes *)
(* [forever ()] never ends, and [deep n] calls itself without end: to see
 * the kernel stop them (Trap). *)
let rec forever () : unit = forever ()
let rec deep (n : int) : int = 1 + deep (n + 1)
(*e: functions [[Utils]] mistakes *)

(*****************************************************************************)
(* Filters on text *)
(*****************************************************************************)

(*s: function [[Utils.lines]] *)
(* [lines s] is the lines of s; a final newline starts no empty line. *)
let lines (s : string) : string list =
  match List.rev (String.split_on_char '\n' s) with
  | "" :: rest -> List.rev rest
  | l -> List.rev l
(*e: function [[Utils.lines]] *)

(*s: function [[Utils.wc]] *)
(* [wc s] counts the lines, the words and the bytes of s. *)
let wc (s : string) : int * int * int =
  let words = ref 0 in
  let inside = ref false in
  s |> String.iter (fun (c : char) ->
    let blank = c = ' ' || c = '\n' || c = '\t' in
    if not blank && not !inside then words := !words + 1;
    inside := not blank
  );
  (List.length (lines s), !words, String.length s)
(*e: function [[Utils.wc]] *)

(*s: function [[Utils.grep]] *)
(* [grep pattern text] is the lines of text where pattern is. *)
let grep (pattern : string) (text : string) : string list =
  let n = String.length pattern in
  let rec found (l : string) (i : int) : bool =
    i + n <= String.length l
    && (String.sub l i n = pattern || found l (i + 1))
  in
  lines text |> List.filter (fun (l : string) -> found l 0)
(*e: function [[Utils.grep]] *)

(*s: functions [[Utils]] head and sort *)
(* [head n text] is the first n lines of text. *)
let head (n : int) (text : string) : string list =
  lines text |> List.filteri (fun (i : int) (_ : string) -> i < n)

(* [sort text] is the lines of text, sorted. *)
let sort (text : string) : string list = List.sort compare (lines text)
(*e: functions [[Utils]] head and sort *)

(*****************************************************************************)
(* The network *)
(*****************************************************************************)

(*s: functions [[Utils]] network *)
(* The page at a URL, as t-IX's get: "example.com/a.txt",
 * "http://10.0.0.1/" or "https://...". *)
let get (n : Cap.net) (url : string) : string = Http.get n url

(* [ping n host] says whether host, by name or address, answers an echo. *)
let ping (n : Cap.net) (host : string) : string =
  if Net.ping n (Net.address n host) then host ^ " is alive"
  else host ^ ": no answer"
(*e: functions [[Utils]] network *)

(*****************************************************************************)
(* The clock *)
(*****************************************************************************)

(*s: functions [[Utils]] clock *)
(* The date and the time now, in UTC (Clock). *)
let date (c : Cap.clock) : string = Clock.show (Clock.now c)

(* The milliseconds on u-IX's clock (Thread.now). It is close to the
 * time since the boot only while u-IX waits more than it computes. *)
let uptime (c : Cap.clock) : int = Thread.now c
(*e: functions [[Utils]] clock *)
(*e: micro/tools/Utils.ml *)
