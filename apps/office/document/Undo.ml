(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* ix: the author's playground's appkits/document/Undo.ml; start's limit and record's name are said, where they were optional (100, none) (docs/plans/plan_gui.md) *)

(* See Undo.mli *)

(* a version, and the name of the edit that made it *)
(*****************************************************************************)
(* Types *)
(*****************************************************************************)

(* ix: [id], the version's own number (version()), [next] the one the
   next record takes *)
type 'a step = { value : 'a; name : string option; id : int }

type 'a t = { now : 'a step; past : 'a step list; future : 'a step list; limit : int; next : int }

(*****************************************************************************)
(* Functions *)
(*****************************************************************************)

let start ~(limit : int) value = { now = { value; name = None; id = 0 }; past = []; future = []; limit; next = 1 }
let now t = t.now.value

(* the oldest versions are forgotten: an editor's memory has to stop
 * somewhere, and it stops at the end furthest from the person *)
let rec keep n = function [] -> [] | x :: rest -> if n <= 0 then [] else x :: keep (n - 1) rest

let record ~(name : string option) value t =
  { t with now = { value; name; id = t.next }; past = keep t.limit (t.now :: t.past); future = []; next = t.next + 1 }

let amend value t = { t with now = { t.now with value } }

let undo t =
  match t.past with
  | [] -> t
  | step :: past -> { t with now = step; past; future = t.now :: t.future }

let redo t =
  match t.future with
  | [] -> t
  | step :: future -> { t with now = step; future; past = t.now :: t.past }

let can_undo t = t.past <> []
let can_redo t = t.future <> []

(* undo takes back the edit that made the state we are in, so its name
 * is the one to show *)
let undo_name t = if can_undo t then t.now.name else None
let redo_name t = match t.future with [] -> None | step :: _ -> step.name
let version t = t.now.id
let undos t = List.length t.past
let redos t = List.length t.future
