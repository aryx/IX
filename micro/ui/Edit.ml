(*s: micro/ui/Edit.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The editor's commands, as one clicks them in any text: a command
 * takes the capability it needs first, which the toplevel binds
 * (Toplevel). It prints nothing; it returns a value, which the
 * toplevel prints with its type in the log.
 *
 *     Edit.view env.read "notes"  - : unit = ()
 *     Edit.save env.disk          - : int = 1834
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
(* A file in a pane *)
(*****************************************************************************)

(*s: function [[Edit.view]] *)
(* [view r file]: a pane of the file, empty when there is none; a
 * document (Markdown) when its name ends in .md. *)
let view (r : Cap.read) (file : string) : unit =
  let s = try Files.read r file with Not_found -> "" in
  let t : Texts.t =
    if Markdown.is_doc file then Markdown.read s else Texts.create s in
  let p = Panes.open_text file t Panes.Left in
  if String.ends_with ".ml" file then begin
    p.body.ocaml <- true;
    Texts.insert p.toolbar.text (String.length file) " | Edit.load"
  end
(*e: function [[Edit.view]] *)

(*****************************************************************************)
(* The last selection *)
(*****************************************************************************)

(*s: function [[Edit.selected]] *)
(* The last selection's view; Failure, said by who, when there is none. *)
let selected (who : string) : TextView.t =
  match !TextView.selection with
  | Some v -> v
  | None -> failwith (who ^ ": no selection")
(*e: function [[Edit.selected]] *)

(*s: function [[Edit.style]] *)
(* [style l]: the last selection given the style l, wherever it is:
 *     Edit.style Texts.Strong
 * Oberon's Edit.ChangeFont, ChangeColor and ChangeOffset. *)
let style (l : Texts.style) : unit =
  let v = selected "Edit.style" in
  let a, z = v.sel in
  Texts.set_styles v.text [ (a, z, l) ]
(*e: function [[Edit.style]] *)

(*s: function [[Edit.insert]] *)
(* [insert phrase]: the element the phrase makes put at the last
 * selection's start, and kept as the phrase in its document:
 * Edit.insert "Calc.element ()". *)
let insert (phrase : string) : unit =
  let v = selected "Edit.insert" in
  let e : UI.element = Command.value phrase "UI.element" in
  Texts.insert_element v.text (fst v.sel) phrase e
(*e: function [[Edit.insert]] *)

(*****************************************************************************)
(* The current pane *)
(*****************************************************************************)

(*s: function [[Edit.edited]] *)
(* The current pane, of a text; Failure, said by who, when it is not. *)
let edited (who : string) : Panes.pane =
  match Panes.current () with
  | None -> failwith (who ^ ": no pane")
  | Some p when p.app <> None -> failwith (who ^ ": an application")
  | Some p -> p
(*e: function [[Edit.edited]] *)

(*s: function [[Edit.save]] *)
(* [save d]: the current pane's text written to its file; the bytes
 * written. Oberon's Edit.Store. *)
let save (d : Cap.disk) : int =
  let p = edited "Edit.save" in
  let t = p.body.text in
  let s =
    if Markdown.is_doc p.name then Markdown.write t else Texts.contents t in
  Files.write d p.name s;
  String.length s
(*e: function [[Edit.save]] *)

(*s: function [[Edit.load]] *)
(* [load env]: the current pane's text, a module, compiled and run,
 * saved or not; its values, which a phrase in any text can then use,
 * as Oberon's user compiles a module and clicks its commands. Loaded
 * again, it takes the place of the one before. Failure, saying the
 * line, when it is wrong. *)
let load (_ : Cap.t) : string list =
  let p = edited "Edit.load" in
  Command.load p.name (Texts.contents p.body.text)
(*e: function [[Edit.load]] *)
(*e: micro/ui/Edit.ml *)
