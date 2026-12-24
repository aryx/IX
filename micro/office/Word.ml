(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The word processor: a document (Doc), its looks kept as Markdown's
 * marks in its file, beside a tool of the commands that a word
 * processor has on its bar. Select with the right button, then click
 * a command with the middle one:
 *
 *     Word.view "letter.md"
 *
 *     Word.bold () | Word.italic ()      the selection's look, or plain
 *     Word.title () | Word.code ()       again when it has it already
 *     Word.bullets () | Word.numbers ()  its lines made a list
 *     Word.words ()                      the document's words, counted
 *
 * u-IX's own: the commands are a tool, a text of phrases in a viewer
 * of the right track, as Oberon's Edit.Tool and Draw.Tool are, not a
 * bar of buttons; a document not yet on the disk starts as its title;
 * Edit.store, in the document's menu, writes it.
 *
 * dropped:
 * Against t-IX's text (TinyOffice's Text): the underlined and large
 * letters, the clipboard, the text boxes placed on a page, and the text
 * laid out in its look's own font.
 *)

(*****************************************************************************)
(* The looks *)
(*****************************************************************************)

(* [toggle l]: the last selection given the look l, or made plain when
 * its first character has l already. *)
let toggle (l : Texts.look) : unit =
  let f = Edit.selected "Word" in
  let a = fst f.sel in
  let had = a < Texts.length f.text && Texts.look f.text a = l in
  Edit.look (if had then Texts.Plain else l)

let bold () : unit = toggle Texts.Strong
let italic () : unit = toggle Texts.Emphasis
let title () : unit = toggle Texts.Heading
let code () : unit = toggle Texts.Code

(*****************************************************************************)
(* Lists and words *)
(*****************************************************************************)

(* [starts t z i]: the starts of the lines from the one at i, up to z. *)
let rec starts (t : Texts.t) (z : int) (i : int) : int list =
  let next = snd (Texts.line t i) + 1 in
  if next >= z || next >= Texts.length t then [ i ] else i :: starts t z next

(* [list mark]: each line of the last selection begun by mark k, k its
 * number from 1; the selection then the whole list. *)
let list (mark : int -> string) : unit =
  let f = Edit.selected "Word" in
  let a, z = f.sel in
  let n = Texts.length f.text in
  let ls = starts f.text z (fst (Texts.line f.text a)) in
  List.rev (List.mapi (fun k i -> (k + 1, i)) ls)
  |> List.iter (fun (k, i) -> Texts.insert f.text i (mark k));
  f.sel <- (List.hd ls, z + Texts.length f.text - n)

let bullets () : unit = list (fun _ -> "- ")
let numbers () : unit = list (fun k -> string_of_int k ^ ". ")

let words () : int =
  let f = Edit.selected "Word" in
  Texts.contents f.text
  |> String.map (fun c -> if c = '\n' then ' ' else c)
  |> String.split_on_char ' '
  |> List.filter (fun w -> w <> "")
  |> List.length

(*****************************************************************************)
(* Its viewers *)
(*****************************************************************************)

let tool : string =
  "Word.bold () | Word.italic ()\nWord.title () | Word.code ()\n"
  ^ "Word.bullets () | Word.numbers ()\nWord.words ()\n"

(* [view r file]: the document in a viewer, file.md when the name has no
 * .md, its name alone as its title when it is not on the disk; Word's
 * tool beside it. *)
let view (r : Cap.read) (file : string) : unit =
  let name = if Doc.is_doc file then String.sub file 0 (String.length file - 3)
    else file in
  let file = name ^ ".md" in
  let s = try Files.read r file with Not_found -> "# " ^ name ^ "\n" in
  ignore (Viewers.open_text "Word" (Texts.create tool) Viewers.Right);
  ignore (Viewers.open_text file (Doc.read s) Viewers.Left)
