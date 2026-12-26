(*s: micro/office/Slides.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The slides: a document (Markdown) shown a section at a time, each from
 * a heading (#) to the next, as a deck of slides. The pane's toolbar
 * says which slide it shows and has the phrases that turn them, to
 * click with the middle button:
 *
 *     Slides.view "micro/docs/pages/Talk.md"
 *
 *     Slides Talk.md 2/5 | Slides.back () | Slides.next () | Panes.close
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

(*s: function [[Slides.split]] *)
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
(*e: function [[Slides.split]] *)

(*s: type [[Slides.deck]] *)
type deck = {
  name : string;
  slides : string array;
  mutable at : int;
  pane : Panes.pane;
}
(*e: type [[Slides.deck]] *)

(*s: constant [[Slides.deck_]] *)
(* The deck last opened, which back and next turn. *)
let deck_ : deck option ref = ref None
(*e: constant [[Slides.deck_]] *)

(*s: function [[Slides.show]] *)
(* The slide at d.at shown, and the toolbar saying it. *)
let show (d : deck) : unit =
  let p = d.pane in
  Texts.replace p.body.text (Markdown.read d.slides.(d.at));
  Texts.replace p.toolbar.text
    (Texts.create
       ("Slides " ^ d.name ^ " " ^ string_of_int (d.at + 1) ^ "/"
       ^ string_of_int (Array.length d.slides)
       ^ " | Slides.back () | Slides.next () | Panes.close"));
  p.body.org <- 0;
  p.body.caret <- -1;
  p.body.sel <- (0, 0);
  TextView.forget p.body;
  TextView.forget p.toolbar;
  Panes.repaint ()
(*e: function [[Slides.show]] *)

(*s: function [[Slides.turn]] *)
(* The slide n after the one shown, if there is one. *)
let turn (n : int) : unit =
  match !deck_ with
  | None -> failwith "Slides: no deck"
  | Some d ->
      d.at <- max 0 (min (Array.length d.slides - 1) (d.at + n));
      show d
(*e: function [[Slides.turn]] *)

(*s: functions [[Slides]] next and view *)
let next () : unit = turn 1
let back () : unit = turn (-1)

(* [view r file]: the file's first slide in a pane. *)
let view (r : Cap.read) (file : string) : unit =
  let slides = Array.of_list (split (Files.read r file)) in
  let p = Panes.open_text "Slides" (Texts.create "") Panes.Left in
  let name = List.hd (List.rev (String.split_on_char '/' file)) in
  let d = { name; slides; at = 0; pane = p } in
  deck_ := Some d;
  show d
(*e: functions [[Slides]] next and view *)
(*e: micro/office/Slides.ml *)
