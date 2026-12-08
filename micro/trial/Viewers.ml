(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Viewers.mli
 *)

type t = { name : string; text : Texts.t; mutable caret : int }

let focused : t option ref = ref None

let open_text (_ : Cap.screen) (name : string) (text : Texts.t) : t =
  let v = { name; text; caret = 0 } in
  focused := Some v;
  v

let focus (_ : Cap.screen) : t option = !focused

let name (v : t) : string = v.name
let text (v : t) : Texts.t = v.text
let caret (v : t) : int = v.caret
let set_caret (v : t) (at : int) : unit = v.caret <- at
