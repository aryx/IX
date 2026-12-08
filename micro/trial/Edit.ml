(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Edit.mli
 *)

let open_ (env : Env.t) (name : string) : unit =
  let f = Files.open_ env.disk name in
  ignore (Viewers.open_text env.screen name (Texts.of_file f))

let focused (env : Env.t) : Viewers.t =
  match Viewers.focus env.screen with
  | Some v -> v
  | None -> failwith "no viewer has the focus"

let search (env : Env.t) (word : string) : int option =
  let v = focused env in
  match Texts.search (Viewers.text v) word (Viewers.caret v) with
  | Some at ->
      Viewers.set_caret v (at + String.length word);
      Some at
  | None -> None

let store (env : Env.t) : int =
  let v = focused env in
  Files.store env.disk (Viewers.name v) (Texts.contents (Viewers.text v))
