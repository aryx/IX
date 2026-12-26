(*s: micro/office/Word.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The word processor: a document (Markdown), its styles kept as Markdown's
 * marks in its file, beside a pane of the commands that a word
 * processor has on its bar. Select with the right button, then click
 * a command with the middle one:
 *
 *     Word.view "letter.md"
 *
 *     Word.bold () | Word.italic ()      the selection's style, or plain
 *     Word.title () | Word.code ()       again when it has it already
 *     Word.bullets () | Word.numbers ()  its lines made a list
 *     Word.words ()                      the document's words, counted
 *
 * u-IX's own: the commands are a text of phrases in a pane
 * of the right column, as Oberon's Edit.Tool and Draw.Tool are, not a
 * bar of buttons; a document not yet on the disk starts as its title;
 * Edit.save, in the document's toolbar, writes it.
 *
 * dropped:
 * Against t-IX's text (TinyOffice's Text): the underlined and large
 * letters, the clipboard, the text boxes placed on a page, and the text
 * laid out in its style's own font.
 *)

(*****************************************************************************)
(* The styles *)
(*****************************************************************************)

(*s: function [[Word.toggle]] *)
(* [toggle l]: the last selection given the style l, or made plain when
 * its first character has l already. *)
let toggle (l : Texts.style) : unit =
  let v = Edit.selected "Word" in
  let a = fst v.sel in
  let had = a < Texts.length v.text && Texts.style v.text a = l in
  Edit.style (if had then Texts.Plain else l)
(*e: function [[Word.toggle]] *)

(*s: functions [[Word]] styles *)
let bold () : unit = toggle Texts.Strong
let italic () : unit = toggle Texts.Emphasis
let title () : unit = toggle Texts.Heading
let code () : unit = toggle Texts.Code
(*e: functions [[Word]] styles *)

(*****************************************************************************)
(* Lists and words *)
(*****************************************************************************)

(*s: function [[Word.starts]] *)
(* [starts t z i]: the starts of the lines from the one at i, up to z. *)
let rec starts (t : Texts.t) (z : int) (i : int) : int list =
  let next = snd (Texts.line t i) + 1 in
  if next >= z || next >= Texts.length t then [ i ] else i :: starts t z next
(*e: function [[Word.starts]] *)

(*s: function [[Word.list]] *)
(* [list mark]: each line of the last selection begun by mark k, k its
 * number from 1; the selection then the whole list. *)
let list (mark : int -> string) : unit =
  let v = Edit.selected "Word" in
  let a, z = v.sel in
  let n = Texts.length v.text in
  let ls = starts v.text z (fst (Texts.line v.text a)) in
  List.rev (List.mapi (fun k i -> (k + 1, i)) ls)
  |> List.iter (fun (k, i) -> Texts.insert v.text i (mark k));
  v.sel <- (List.hd ls, z + Texts.length v.text - n)
(*e: function [[Word.list]] *)

(*s: functions [[Word]] lists *)
let bullets () : unit = list (fun _ -> "- ")
let numbers () : unit = list (fun k -> string_of_int k ^ ". ")
(*e: functions [[Word]] lists *)

(*s: function [[Word.words]] *)
let words () : int =
  let v = Edit.selected "Word" in
  Texts.contents v.text
  |> String.map (fun c -> if c = '\n' then ' ' else c)
  |> String.split_on_char ' '
  |> List.filter (fun w -> w <> "")
  |> List.length
(*e: function [[Word.words]] *)

(*****************************************************************************)
(* Its panes *)
(*****************************************************************************)

(*s: constant [[Word.commands]] *)
let commands : string =
  "Word.bold () | Word.italic ()\nWord.title () | Word.code ()\n"
  ^ "Word.bullets () | Word.numbers ()\nWord.words ()\n"
(*e: constant [[Word.commands]] *)

(*s: function [[Word.view]] *)
(* [view r file]: the document in a pane, file.md when the name has no
 * .md, its name alone as its title when it is not on the disk; Word's
 * commands beside it. *)
let view (r : Cap.read) (file : string) : unit =
  let name =
    if Markdown.is_doc file then String.sub file 0 (String.length file - 3)
    else file in
  let file = name ^ ".md" in
  let s = try Files.read r file with Not_found -> "# " ^ name ^ "\n" in
  ignore (Panes.open_text "Word" (Texts.create commands) Panes.Right);
  ignore (Panes.open_text file (Markdown.read s) Panes.Left)
(*e: function [[Word.view]] *)
(*e: micro/office/Word.ml *)
