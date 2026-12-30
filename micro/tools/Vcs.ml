(*s: micro/tools/Vcs.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Version control by snapshots, t-IX's vcs in a page for one person's
 * disk. commit keeps the disk's files as they are in one file, vcs/n,
 * and any snapshot's file can be read back. A snapshot keeps the bytes
 * of the files changed since the one before it, and only the names of
 * the others, as Plan 9's dump keeps a day's blocks once (Quinlan's
 * Venti, without the hashes). So a file that does not change costs
 * nothing more than its name.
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

(*****************************************************************************)
(* The snapshots on the disk *)
(*****************************************************************************)

(*s: functions [[Vcs]] names *)
let is_vcs (f : string) : bool = String.starts_with "vcs/" f

(* Snapshot n is the file vcs/n, from 1, so count() is the last's n. *)
let name (n : int) : string = "vcs/" ^ string_of_int n

let count (r : Cap.read) : int =
  Files.list r |> List.filter is_vcs |> List.length

let files (r : Cap.read) : string list =
  Files.list r |> List.filter (fun (f : string) -> not (is_vcs f))
(*e: functions [[Vcs]] names *)

(*s: function [[Vcs.read]] *)
(* [read r n] is snapshot n as it is written: its message, and each
 * file's bytes, or None when they are the snapshot before's. *)
let read (r : Cap.read) (n : int) : string * (string * string option) list =
  let s = Files.read r (name n) in
  let pos = ref 0 in
  let line () : string =
    let i = String.index_from s !pos '\n' in
    let l = String.sub s !pos (i - !pos) in
    pos := i + 1;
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
(*e: function [[Vcs.read]] *)

(*s: function [[Vcs.contents]] *)
(* [contents r n] is each file of snapshot n with its bytes. It reads
 * the snapshots before once each, back to one that has all its bytes. *)
let rec contents (r : Cap.read) (n : int) : (string * string) list =
  let _, l = read r n in
  let prev =
    if List.exists (fun (_, b) -> b = None) l then contents r (n - 1)
    else []
  in
  l |> List.map (fun ((f, b) : string * string option) ->
    match b with Some b -> (f, b) | None -> (f, List.assoc f prev)
  )
(*e: function [[Vcs.contents]] *)

(*****************************************************************************)
(* The commands *)
(*****************************************************************************)

(*s: function [[Vcs.commit]] *)
(* [commit d message] keeps the files, but vcs/'s, in a new snapshot and
 * gives its number. The message is one line. *)
let commit (d : Cap.disk) (message : string) : int =
  let r = Cap.read d in
  let n = count r + 1 in
  let prev = if n > 1 then contents r (n - 1) else [] in
  let out = Buffer.create 4096 in
  Buffer.add_string out (message ^ "\n");
  files r |> List.iter (fun (f : string) ->
    let now = Files.read r f in
    Buffer.add_string out (f ^ "\n");
    if List.assoc_opt f prev = Some now then Buffer.add_string out "=\n"
    else Buffer.add_string out (string_of_int (String.length now) ^ "\n" ^ now)
  );
  Files.write d (name n) (Buffer.contents out);
  n
(*e: function [[Vcs.commit]] *)

(*s: function [[Vcs.log]] *)
(* The snapshots, "n message" each, the first first. *)
let log (r : Cap.read) : string list =
  let rec from (n : int) : string list =
    if n > count r then []
    else (string_of_int n ^ " " ^ fst (read r n)) :: from (n + 1)
  in
  from 1
(*e: function [[Vcs.log]] *)

(*s: function [[Vcs.changed]] *)
(* [changed r n] says how the files differ from snapshot n's, a line
 * each: "new f", "changed f" or "gone f". *)
let changed (r : Cap.read) (n : int) : string list =
  let old = contents r n in
  let now = files r in
  let each (f : string) : string list =
    match List.assoc_opt f old with
    | None -> [ "new " ^ f ]
    | Some b -> if b <> Files.read r f then [ "changed " ^ f ] else []
  in
  List.concat (List.map each now)
  @ (List.map fst old
     |> List.filter (fun (f : string) -> not (List.mem f now))
     |> List.map (fun (f : string) -> "gone " ^ f))
(*e: function [[Vcs.changed]] *)

(*s: function [[Vcs.get]] *)
(* [get r n f] is f's bytes in snapshot n (Not_found if f was not in it). *)
let get (r : Cap.read) (n : int) (f : string) : string =
  List.assoc f (contents r n)
(*e: function [[Vcs.get]] *)

(*s: function [[Vcs.restore]] *)
(* [restore d n f] writes f back as it was in snapshot n. *)
let restore (d : Cap.disk) (n : int) (f : string) : unit =
  Files.write d f (get (Cap.read d) n f)
(*e: function [[Vcs.restore]] *)
(*e: micro/tools/Vcs.ml *)
