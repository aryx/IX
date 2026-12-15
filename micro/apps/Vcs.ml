(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Version control by snapshots: commit keeps the disk's files as they
 * are, in one file vcs/n, and any snapshot's file can be read back.
 * A snapshot keeps the bytes of the files changed since the one before
 * it, and only the names of the others, as Plan 9's dump keeps a day's
 * blocks once (Quinlan's Venti, without the hashes): what does not
 * change costs nothing more: t-IX's vcs in a page, for one person's
 * disk.
 *
 *     vcs/n:  the message '\n'
 *             then for each file:  its name '\n'
 *                                  "=" '\n'  (the bytes of vcs/n-1)
 *                               or its length '\n' its bytes
 *
 * dropped:
 * Against t-IX's vcs (TinyVCS): the hashes that name its objects, so a
 * file unchanged is found by comparing its bytes with the snapshot
 * before's; the trees, the branches and the merges, the history being a
 * line of snapshots; diff (changed names the files, not their lines);
 * the log of operations and undo; remotes; and .tvcsignore, vcs/'s own
 * files being the only ones left out.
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

(* commit env message: the files (but vcs/'s) kept in a new snapshot;
 * its number, from 1. The message is one line. *)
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

(* The snapshots, "n message" each, the first first. *)
let log (env : Cap.t) : string list =
  let rec from (n : int) : string list =
    if n > count env then []
    else (string_of_int n ^ " " ^ fst (read env n)) :: from (n + 1)
  in
  from 1

(* changed env n: how the files differ from snapshot n's, a line each:
 * "new f", "changed f" or "gone f". *)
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

(* get env n f: f's bytes in snapshot n; Not_found if f was not in it. *)
let get (env : Cap.t) (n : int) (f : string) : string =
  List.assoc f (contents env n)

(* restore env n f: f written back as it was in snapshot n. *)
let restore (env : Cap.t) (n : int) (f : string) : unit =
  Files.write env.disk f (get env n f)
