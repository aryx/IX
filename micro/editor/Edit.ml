(*s: micro/editor/Edit.ml *)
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
 * The right button's menu (Desktop) cuts, copies, pastes and undoes in
 * the text clicked, by cut, copy, paste and undo below.
 *
 * dropped:
 * Against t-IX's editors, emacs (TinyEditorScreen) and ed
 * (TinyEditorLine): Emacs's keys, the kill ring (one text is kept, the
 * last cut or copied), redo, the search, macros and M-x; and sam's
 * language of commands. A text is typed in where the caret is, moved
 * in with the arrows and the mouse, and changed by a command clicked.
 *)

(*****************************************************************************)
(* A file in a pane *)
(*****************************************************************************)

(*s: function [[Edit.view]] *)
(* [opened r file]: a pane of the file, empty when there is none; a
 * document (Markdown) when its name ends in .md, a module analysed
 * (Ide) when it ends in .ml. *)
let opened (r : Cap.read) (file : string) : Panes.pane =
  let s = try Files.read r file with Not_found -> "" in
  let t : Texts.t =
    if Markdown.is_doc file then Markdown.read s else Texts.create s in
  let p = Panes.open_text file t Panes.Left in
  if String.ends_with ".ml" file then begin
    p.body.syntax <- Some Syntax.styles;
    Ide.watch p.body file;
    Texts.insert p.toolbar.text (String.length file) " | Edit.load"
  end;
  p

let view (r : Cap.read) (file : string) : unit = ignore (opened r file)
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
  Texts.mark v.text;
  Texts.set_styles v.text [ (a, z, l) ]
(*e: function [[Edit.style]] *)

(*s: function [[Edit.insert]] *)
(* [insert phrase]: the element the phrase makes put at the last
 * selection's start, and kept as the phrase in its document:
 * Edit.insert "Calc.element ()". *)
let insert (phrase : string) : unit =
  let v = selected "Edit.insert" in
  let e : UI.element = Command.value phrase "UI.element" in
  Texts.mark v.text;
  Texts.insert_element v.text (fst v.sel) phrase e
(*e: function [[Edit.insert]] *)

(*****************************************************************************)
(* Cut, copy, paste and undo *)
(*****************************************************************************)

(*s: constant [[Edit.snarf_]] *)
(* The text cut or copied last, its styles and elements with it: Plan
 * 9's snarf. *)
let snarf_ : Texts.t ref = ref (Texts.create "")
(*e: constant [[Edit.snarf_]] *)

(*s: function [[Edit.copy]] *)
(* [copy v]: v's selection kept, when it is not empty. *)
let copy (v : TextView.t) : unit =
  let a, z = v.sel in
  if a < z then snarf_ := Texts.copy v.text a z
(*e: function [[Edit.copy]] *)

(*s: function [[Edit.place]] *)
(* v's caret, and its empty selection, at i. *)
let place (v : TextView.t) (i : int) : unit =
  v.sel <- (i, i);
  if v.caret >= 0 then v.caret <- i
(*e: function [[Edit.place]] *)

(*s: function [[Edit.cut]] *)
(* [cut v]: v's selection kept, and taken out of its text. *)
let cut (v : TextView.t) : unit =
  let a, z = v.sel in
  if a < z then begin
    copy v;
    Texts.mark v.text;
    Texts.delete v.text a z;
    place v a
  end
(*e: function [[Edit.cut]] *)

(*s: function [[Edit.paste]] *)
(* [paste v]: what was kept put in place of v's selection, or where it
 * is when empty. An element cannot be in two places, since it has a
 * state of its own: each is made again by its phrase, as when a page is
 * read (Markdown), and is the same one when that fails. *)
let paste (v : TextView.t) : unit =
  let u = !snarf_ in
  let again ((p, e) : string * UI.element) : string * UI.element =
    try (p, UI.guard (Command.value p "UI.element")) with _ -> (p, e) in
  let a, z = v.sel in
  Texts.mark v.text;
  Texts.delete v.text a z;
  Texts.paste v.text a { u with elements = List.map again u.elements };
  place v (a + Texts.length u)
(*e: function [[Edit.paste]] *)

(*s: function [[Edit.undo]] *)
(* [undo v]: v's text as before its last edit. *)
let undo (v : TextView.t) : unit =
  if Texts.undo v.text then
    place v (min (fst v.sel) (Texts.length v.text))
(*e: function [[Edit.undo]] *)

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

(*s: function [[Edit.at]] *)
(* Whether word is in s at i. *)
let at (s : string) (word : string) (i : int) : bool =
  i + String.length word <= String.length s
  && String.sub s i (String.length word) = word
(*e: function [[Edit.at]] *)

(*s: function [[Edit.find]] *)
(* [find t word from]: where word is next in t from from, again from
 * the start after the end, as acme's Look; None when it is nowhere. *)
let find (t : Texts.t) (word : string) (from : int) : int option =
  let n = Texts.length t in
  let rec go (i : int) (k : int) : int option =
    if k > n || word = "" then None
    else if at t.s word (i mod (n + 1)) then Some (i mod (n + 1))
    else go (i + 1) (k + 1)
  in
  go from 0
(*e: function [[Edit.find]] *)

(*s: function [[Edit.grep]] *)
(* [grep r word]: each line of each file of the disk where word is, its
 * place first, as grep -n says it: micro/ui/Panes.ml:42  let ... *)
let grep (r : Cap.read) (word : string) : string list =
  let has (l : string) : bool =
    let rec go (i : int) : bool =
      i + String.length word <= String.length l && (at l word i || go (i + 1))
    in
    go 0
  in
  let rec lines (f : string) (ls : string list) (k : int) : string list =
    match ls with
    | l :: rest ->
        if has l then (f ^ ":" ^ string_of_int k ^ "  " ^ String.trim l)
                      :: lines f rest (k + 1)
        else lines f rest (k + 1)
    | [] -> []
  in
  List.fold_right (fun (f : string) acc ->
      lines f (String.split_on_char '\n' (Files.read r f)) 1 @ acc)
    (Files.list r) []
(*e: function [[Edit.grep]] *)
(*e: micro/editor/Edit.ml *)
