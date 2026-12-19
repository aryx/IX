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
 * helper is local to the function it helps.
 *
 * dropped:
 * Of t-IX's utils, only ls, cat, cp, rm, wc, grep, head, sort, date and
 * uptime are here, and with no option: not mv, tail, tee, xd, cmp, seq, echo,
 * test, du, find and the others, nor ls -l (a file has only its name and
 * its bytes), nor utils' fold over a tree of directories, which Files
 * does not have. grep's patterns are substrings, not regular
 * expressions.
 *)

(* The files, in the order of the directory. *)
let ls (r : Cap.read) : string list = Files.list r
let cat (r : Cap.read) (file : string) : string = Files.read r file

(* cp d from to *)
let cp (d : Cap.disk) (from : string) (to_ : string) : unit =
  Files.write d to_ (Files.read (Cap.read d) from)

let rm (d : Cap.disk) (file : string) : unit = Files.remove d file

(* The text's lines; a last newline ends a line, not starts one. *)
let lines (s : string) : string list =
  match List.rev (String.split_on_char '\n' s) with
  | "" :: rest -> List.rev rest
  | l -> List.rev l

(* Lines, words, bytes. *)
let wc (s : string) : int * int * int =
  let words = ref 0 in
  let inside = ref false in
  String.iter
    (fun (c : char) ->
      let blank = c = ' ' || c = '\n' || c = '\t' in
      if not blank && not !inside then words := !words + 1;
      inside := not blank)
    s;
  (List.length (lines s), !words, String.length s)

(* grep pattern text: the lines where pattern is. *)
let grep (pattern : string) (text : string) : string list =
  let n = String.length pattern in
  let rec found (l : string) (i : int) : bool =
    i + n <= String.length l
    && (String.sub l i n = pattern || found l (i + 1))
  in
  List.filter (fun (l : string) -> found l 0) (lines text)

(* head n text: its first n lines. *)
let head (n : int) (text : string) : string list =
  List.filteri (fun (i : int) (_ : string) -> i < n) (lines text)

(* The lines, sorted. *)
let sort (text : string) : string list = List.sort compare (lines text)

(* The page at a URL, as t-IX's get: "example.com/a.txt",
 * "http://10.0.0.1/" or "https://...". *)
let get (n : Cap.net) (url : string) : string = Http.get n url

(* Whether the host (a name or an address) answers an echo. *)
let ping (n : Cap.net) (host : string) : string =
  if Net.ping n (Net.address n host) then host ^ " is alive"
  else host ^ ": no answer"

(* The date and the time now, in UTC (Clock). *)
let date (c : Cap.clock) : string = Clock.show (Clock.now c)

(* The milliseconds on u-IX's clock (Thread.now). It is close to the
 * time since the boot only while u-IX waits more than it computes. *)
let uptime (c : Cap.clock) : int = Thread.now c
