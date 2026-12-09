(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Utils.mli
 *)

let ls (env : Cap.t) : string list = Files.list env.disk
let cat (env : Cap.t) (file : string) : string = Files.read env.disk file

let cp (env : Cap.t) (from : string) (to_ : string) : unit =
  Files.write env.disk to_ (Files.read env.disk from)

let rm (env : Cap.t) (file : string) : unit = Files.remove env.disk file

let lines (s : string) : string list =
  match List.rev (String.split_on_char '\n' s) with
  | "" :: rest -> List.rev rest
  | l -> List.rev l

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

(* Whether p is in s from i on. *)
let rec found (p : string) (s : string) (i : int) : bool =
  let n = String.length p in
  if i + n > String.length s then false
  else String.sub s i n = p || found p s (i + 1)

let grep (pattern : string) (text : string) : string list =
  List.filter (fun (l : string) -> found pattern l 0) (lines text)

let rec take (n : int) (l : string list) : string list =
  match l with
  | x :: rest when n > 0 -> x :: take (n - 1) rest
  | _ -> []

let head (n : int) (text : string) : string list = take n (lines text)
let sort (text : string) : string list = List.sort compare (lines text)
