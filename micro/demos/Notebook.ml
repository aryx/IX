(*s: micro/demos/Notebook.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A notebook, as Jupyter's, in a document: each line that is only code
 * is a cell, and Notebook.run () puts each cell's answer on the line
 * under it, the answer of a run before replaced. A cell whose value is
 * an element (Calc.element ()) gets the element itself, alive, which
 * the document's file keeps as its phrase (Markdown). The toplevel, the
 * documents and their elements do all the work; this is the glue.
 *
 *     `List.map (fun x -> x * x) [1; 2; 3]`
 *     > - : int list = [1; 4; 9]
 *
 * Notebook.check () runs the cells again, as doctests (Python's,
 * 1999), and lists those whose answer changed, each a place.
 *
 * dropped:
 * Against Jupyter: the cells' own definitions (a phrase of u-IX is an
 * expression), the order of the runs, and a kernel of its own.
 *)

(*s: function [[Notebook.is_cell]] *)
(* Whether t's line from a to z is a cell: code, and code alone. *)
let is_cell (t : Texts.t) (a : int) (z : int) : bool =
  let rec code (i : int) : bool =
    i >= z || (Texts.style t i = Texts.Code && code (i + 1)) in
  a < z && code a
(*e: function [[Notebook.is_cell]] *)

(*s: function [[Notebook.forget]] *)
(* The answer on the line after z, the end of a cell's line, taken out:
 * a line that starts with "> ", or an element alone. *)
let forget (t : Texts.t) (z : int) : unit =
  if z < Texts.length t then
    let b, c = Texts.line t (z + 1) in
    let s = Texts.sub t b c in
    if String.starts_with "> " s
       || (c = b + 1 && Texts.element t b <> None)
    then Texts.delete t z c
(*e: function [[Notebook.forget]] *)

(*s: function [[Notebook.answer]] *)
(* [answer t z phrase]: the cell's answer put after z, on a line of its
 * own; where this line ends. *)
let answer (t : Texts.t) (z : int) (phrase : string) : int =
  match (try Some (Command.value phrase "UI.element") with _ -> None) with
  | Some e ->
      Texts.insert t z "\n";
      Texts.insert_element t (z + 1) phrase e;
      z + 2
  | None ->
      let s = "\n> " ^ Command.run phrase in
      Texts.insert t z s;
      Texts.set_styles t [ (z + 1, z + String.length s, Texts.Emphasis) ];
      z + String.length s
(*e: function [[Notebook.answer]] *)

(*s: function [[Notebook.run]] *)
(* [run ()]: the cells of the current pane's document run, in order;
 * how many. One undo takes their answers back. *)
let run () : int =
  let t = (Edit.edited "Notebook.run").body.text in
  Texts.mark t;
  let n = ref 0 and i = ref 0 in
  while !i < Texts.length t do
    let a, z = Texts.line t !i in
    if is_cell t a z then begin
      forget t z;
      incr n;
      i := answer t z (Texts.sub t a z) + 1
    end
    else i := z + 1
  done;
  !n
(*e: function [[Notebook.run]] *)

(*s: function [[Notebook.check]] *)
(* [check ()]: the cells of the current pane's document that have an
 * answer run again, as doctests: those whose answer is no longer the
 * same, each its place, the phrase and its new answer; [] when all
 * are. The document is not changed. *)
let check () : string list =
  let p = Edit.edited "Notebook.check" in
  let t = p.body.text in
  let rec go (i : int) (line : int) : string list =
    if i >= Texts.length t then []
    else
      let a, z = Texts.line t i in
      let changed =
        if is_cell t a z && z < Texts.length t then
          let b, c = Texts.line t (z + 1) in
          let old = Texts.sub t b c and phrase = Texts.sub t a z in
          if String.starts_with "> " old then
            let now = Command.run phrase in
            if "> " ^ now = old then []
            else [ p.name ^ ":" ^ string_of_int line ^ " " ^ phrase
                   ^ " gives " ^ now ^ ", not "
                   ^ String.sub old 2 (String.length old - 2) ]
          else []
        else []
      in
      changed @ go (z + 1) (line + 1)
  in
  go 0 1
(*e: function [[Notebook.check]] *)
(*e: micro/demos/Notebook.ml *)
