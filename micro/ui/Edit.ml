(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The editor's commands, as one clicks them in any text: a command
 * takes the capabilities first, env, which the
 * toplevel binds (Toplevel). It prints nothing; it returns a
 * value, which the toplevel prints with its type in the log.
 *
 *     Edit.view env "notes"       - : unit = ()
 *     Edit.store env              - : int = 1834
 *
 * dropped:
 * Against t-IX's editors, emacs (TinyEditorScreen) and ed
 * (TinyEditorLine): Emacs's keys, the kill and the yank, undo, the
 * search, macros and M-x; and sam's language of commands. A text is
 * typed in where the caret is, moved in with the arrows and the mouse,
 * and changed by a command clicked.
 *)

(* view env file: a viewer of the file, empty when there is none; a
 * document (Doc) when its name ends in .md. *)
let view (env : Cap.t) (file : string) : unit =
  let s = try Files.read env.disk file with Not_found -> "" in
  let t = if Doc.is_doc file then Doc.read s else Texts.create s in
  let v = Viewers.open_text file t 0 in
  v.body.ocaml <- Syntax.is_ocaml file

(* look l: the last selection given the look l, wherever it is:
 *     Edit.look Texts.Strong *)
let look (l : Texts.look) : unit =
  match !Frames.selection with
  | None -> failwith "Edit.look: no selection"
  | Some f ->
      let a, z = f.sel in
      Texts.set_looks f.text [ (a, z, l) ]

(* insert phrase: the element the phrase makes put at the last
 * selection's start, and kept as the phrase in its document:
 * Edit.insert "Calc.element ()". *)
let insert (phrase : string) : unit =
  match !Frames.selection with
  | None -> failwith "Edit.insert: no selection"
  | Some f ->
      let e : Texts.element = Command.value phrase "Texts.element" in
      Texts.insert_element f.text (fst f.sel) phrase e

(* store env: the current viewer's text written to its file; the bytes
 * written. *)
let store (env : Cap.t) : int =
  match Viewers.current () with
  | None -> failwith "Edit.store: no viewer"
  | Some v when v.handler <> None -> failwith "Edit.store: an application"
  | Some v ->
      let t = v.body.text in
      let s = if Doc.is_doc v.name then Doc.write t else Texts.contents t in
      Files.write env.disk v.name s;
      String.length s
