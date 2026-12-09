(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Vcs.mli
 *)

let is_vcs (f : string) : bool =
  String.length f > 4 && String.sub f 0 4 = "vcs/"

let name (n : int) : string = "vcs/" ^ string_of_int n

let count (env : Cap.t) : int =
  List.length (List.filter is_vcs (Files.list env.disk))

let files (env : Cap.t) : string list =
  List.filter (fun (f : string) -> not (is_vcs f)) (Files.list env.disk)

(* A snapshot as written: its message, each file's bytes or None when
 * they are the snapshot before's. *)
let read (env : Cap.t) (n : int) : string * (string * string option) list =
  let s = Files.read env.disk (name n) in
  let pos = ref 0 in
  let line () : string =
    let i = ref !pos in
    while s.[!i] <> '\n' do i := !i + 1 done;
    let l = String.sub s !pos (!i - !pos) in
    pos := !i + 1;
    l
  in
  let message = line () in
  let rec entries () : (string * string option) list =
    if !pos >= String.length s then []
    else begin
      let f = line () in
      let l = line () in
      let e =
        if l = "=" then (f, None)
        else begin
          let b = String.sub s !pos (int_of_string l) in
          pos := !pos + String.length b;
          (f, Some b)
        end
      in
      e :: entries ()
    end
  in
  (message, entries ())

(* Each file of snapshot n with its bytes, the snapshots before read
 * once each, back to the last that has them all. *)
let rec contents (env : Cap.t) (n : int) : (string * string) list =
  let _, l = read env n in
  let prev =
    if List.exists (fun (_, b) -> b = None) l then contents env (n - 1)
    else []
  in
  List.map
    (fun ((f, b) : string * string option) ->
      match b with Some b -> (f, b) | None -> (f, List.assoc f prev))
    l

let commit (env : Cap.t) (message : string) : int =
  let n = count env + 1 in
  let prev = if n > 1 then contents env (n - 1) else [] in
  let out = Buffer.create 4096 in
  Buffer.add_string out (message ^ "\n");
  List.iter
    (fun (f : string) ->
      let now = Files.read env.disk f in
      Buffer.add_string out (f ^ "\n");
      if List.mem_assoc f prev && List.assoc f prev = now then
        Buffer.add_string out "=\n"
      else Buffer.add_string out (string_of_int (String.length now) ^ "\n" ^ now))
    (files env);
  Files.write env.disk (name n) (Buffer.contents out);
  n

let log (env : Cap.t) : string list =
  let rec from (n : int) : string list =
    if n > count env then []
    else (string_of_int n ^ " " ^ fst (read env n)) :: from (n + 1)
  in
  from 1

let changed (env : Cap.t) (n : int) : string list =
  let old = contents env n in
  let now = files env in
  let each (f : string) : string list =
    if not (List.mem_assoc f old) then [ "new " ^ f ]
    else if List.assoc f old <> Files.read env.disk f then [ "changed " ^ f ]
    else []
  in
  List.concat (List.map each now)
  @ List.map
      (fun ((f, _) : string * string) -> "gone " ^ f)
      (List.filter (fun ((f, _) : string * string) -> not (List.mem f now)) old)

let get (env : Cap.t) (n : int) (f : string) : string =
  List.assoc f (contents env n)

let restore (env : Cap.t) (n : int) (f : string) : unit =
  Files.write env.disk f (get env n f)
