(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The editor's commands, as one clicks them in any text: a command
 * takes the capability it needs first, which the toplevel binds
 * (Toplevel). It prints nothing; it returns a value, which the
 * toplevel prints with its type in the log.
 *
 *     Edit.view env.read "notes"  - : unit = ()
 *     Edit.store env.disk         - : int = 1834
 *     Edit.load env               - : string list = ["main : unit -> unit"]
 *
 * dropped:
 * Against t-IX's editors, emacs (TinyEditorScreen) and ed
 * (TinyEditorLine): Emacs's keys, the kill and the yank, undo, the
 * search, macros and M-x; and sam's language of commands. A text is
 * typed in where the caret is, moved in with the arrows and the mouse,
 * and changed by a command clicked.
 *)

(*****************************************************************************)
(* A file in a viewer *)
(*****************************************************************************)

(* [view r file]: a viewer of the file, empty when there is none; a
 * document (Doc) when its name ends in .md. *)
let view (r : Cap.read) (file : string) : unit =
  let s = try Files.read r file with Not_found -> "" in
  let t : Texts.t = if Doc.is_doc file then Doc.read s else Texts.create s in
  let v = Viewers.open_text file t Viewers.Left in
  if String.ends_with ".ml" file then begin
    v.body.ocaml <- true;
    Texts.insert v.menu.text (String.length file) " | Edit.load"
  end

(*****************************************************************************)
(* The last selection *)
(*****************************************************************************)

(* The last selection's frame; Failure, said by who, when there is none. *)
let selected (who : string) : Frames.t =
  match !Frames.selection with
  | Some f -> f
  | None -> failwith (who ^ ": no selection")

(* [look l]: the last selection given the look l, wherever it is:
 *     Edit.look Texts.Strong *)
let look (l : Texts.look) : unit =
  let f = selected "Edit.look" in
  let a, z = f.sel in
  Texts.set_looks f.text [ (a, z, l) ]

(* [insert phrase]: the element the phrase makes put at the last
 * selection's start, and kept as the phrase in its document:
 * Edit.insert "Calc.element ()". *)
let insert (phrase : string) : unit =
  let f = selected "Edit.insert" in
  let e : Texts.element = Command.value phrase "Texts.element" in
  Texts.insert_element f.text (fst f.sel) phrase e

(*****************************************************************************)
(* The current viewer *)
(*****************************************************************************)

(* The current viewer, of a text; Failure, said by who, when it is not. *)
let edited (who : string) : Viewers.viewer =
  match Viewers.current () with
  | None -> failwith (who ^ ": no viewer")
  | Some v when v.handler <> None -> failwith (who ^ ": an application")
  | Some v -> v

(* [store d]: the current viewer's text written to its file; the bytes
 * written. *)
let store (d : Cap.disk) : int =
  let v = edited "Edit.store" in
  let t = v.body.text in
  let s = if Doc.is_doc v.name then Doc.write t else Texts.contents t in
  Files.write d v.name s;
  String.length s

(* [load env]: the current viewer's text, a module, compiled and run,
 * stored or not; its values, which a phrase in any text can then use,
 * as Oberon's user compiles a module and clicks its commands. Loaded
 * again, it takes the place of the one before. Failure, saying the
 * line, when it is wrong. *)
let load (_ : Cap.t) : string list =
  let v = edited "Edit.load" in
  Command.load v.name (Texts.contents v.body.text)
