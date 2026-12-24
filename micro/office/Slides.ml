(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The slides: a document (Doc) shown a section at a time, each from
 * a heading (#) to the next, as a deck of slides. The viewer's menu
 * says which slide it shows and has the phrases that turn them, to
 * click with the middle button:
 *
 *     Slides.view "micro/docs/pages/Talk.md"
 *
 *     Slides Talk.md 2/5 | Slides.back () | Slides.next () | Viewers.close
 *
 * u-IX's own: a deck is any document, with nothing to say where a
 * slide ends but its heading, so the same file is read as a page by
 * Edit.view; a slide holds what a page holds, its elements too, a
 * {{Calc.element ()}} a calculator on the slide.
 *
 * dropped:
 * t-IX's office has no slides. Against m-IX's (apps/office/, its show
 * and its slides of parts placed on them): the boxes placed on a
 * slide, the large letters, the show filling the screen, and the
 * slides drawn small in a row to pick one.
 *)

(*****************************************************************************)
(* The deck *)
(*****************************************************************************)

(* [split s]: the sections of s, each from a heading to the next; what
 * comes before the first heading is the first slide's. *)
let split (s : string) : string list =
  let add (acc : string list) (line : string) : string list =
    match acc with
    | cur :: rest when not (String.starts_with "# " line) || cur = "" ->
        (if cur = "" then line else cur ^ "\n" ^ line) :: rest
    | _ -> line :: acc
  in
  List.rev (List.fold_left add [ "" ] (String.split_on_char '\n' s))

type deck = {
  name : string;
  slides : string array;
  mutable at : int;
  viewer : Viewers.viewer;
}

(* The deck last opened, which back and next turn. *)
let deck_ : deck option ref = ref None

(* The slide at d.at shown, and the menu saying it. *)
let show (d : deck) : unit =
  let v = d.viewer in
  Texts.replace v.body.text (Doc.read d.slides.(d.at));
  Texts.replace v.menu.text
    (Texts.create
       ("Slides " ^ d.name ^ " " ^ string_of_int (d.at + 1) ^ "/"
       ^ string_of_int (Array.length d.slides)
       ^ " | Slides.back () | Slides.next () | Viewers.close"));
  v.body.org <- 0;
  v.body.caret <- -1;
  v.body.sel <- (0, 0);
  Frames.forget v.body;
  Frames.forget v.menu;
  Viewers.repaint ()

(* The slide n after the one shown, if there is one. *)
let turn (n : int) : unit =
  match !deck_ with
  | None -> failwith "Slides: no deck"
  | Some d ->
      d.at <- max 0 (min (Array.length d.slides - 1) (d.at + n));
      show d

let next () : unit = turn 1
let back () : unit = turn (-1)

(* [view r file]: the file's first slide in a viewer. *)
let view (r : Cap.read) (file : string) : unit =
  let slides = Array.of_list (split (Files.read r file)) in
  let v = Viewers.open_text "Slides" (Texts.create "") Viewers.Left in
  let name = List.hd (List.rev (String.split_on_char '/' file)) in
  let d = { name; slides; at = 0; viewer = v } in
  deck_ := Some d;
  show d
