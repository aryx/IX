(*s: micro/office/Chart.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A chart: a sheet's cells drawn as bars, each scaled against the
 * largest, its value above it and its label under it, as t-IX's
 * (TinyOffice's Chart, whose header tells of Lotus 1-2-3's graphs):
 *
 *     Chart.view "budget.sheet" "b1:b3" "a1:a3"
 *
 *          500
 *          ###   120
 *          ###   ###    80
 *          ###   ###   ###
 *         -----------------
 *          Rent  Food  Bus
 *
 * A range is the cells from one corner to the other, as a formula's
 * sum(a1:a3); "" gives no labels. A cell that is not a number, or is
 * below 0, is a bar of 0. The chart holds only where its numbers are:
 * it reads the sheet's file again at each tick and is drawn again when
 * the file changed, so it follows a sheet's pane at each Enter. In a
 * page, Edit.insert "Chart.element \"budget.sheet\" \"b1:b3\" \"\"".
 *
 * dropped:
 * Against t-IX's chart: the chart made from a sheet's chosen column,
 * and the sheet's renaming followed by its charts.
 *)

(*s: type [[Chart.t]] *)
type t = {
  read : Cap.read;
  file : string;
  values : string list;  (* the cells' names *)
  labels : string list;
  mutable text : string;  (* the sheet's file, as read last *)
}
(*e: type [[Chart.t]] *)

(*s: function [[Chart.load]] *)
let load (c : t) : string = try Files.read c.read c.file with Not_found -> ""
(*e: function [[Chart.load]] *)

(*s: constants [[Chart]] size *)
let width : int = 400
let height : int = 220
(*e: constants [[Chart]] size *)

(*s: function [[Chart.bars]] *)
(* The bars from the sheet's text: each its number and its label. *)
let bars (c : t) : (int * string) list =
  let value = Sheet.values (Sheet.parse c.text) in
  let n = List.length c.labels in
  c.values |> List.mapi (fun (i : int) (name : string) ->
    let v = match value name with Sheet.Num k -> max 0 k | _ -> 0 in
    let l = if i < n then fst (Sheet.shown (value (List.nth c.labels i)))
      else "" in
    (v, l))
(*e: function [[Chart.bars]] *)

(*s: function [[Chart.draw]] *)
let draw (c : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color UI.look.paper) (Box r);
  let bars = bars c in
  let n = max 1 (List.length bars) in
  let top = List.fold_left (fun (m : int) ((v, _) : int * string) -> max m v)
      1 bars in
  (* the axis, a label's line under it and a value's above the tallest *)
  let base = r.bottom - Font.height - 8 in
  let tall = base - r.top - Font.height - 12 in
  let slot = (r.right - r.left - 16) / n in
  let text (x : int) (y : int) (s : string) : unit =
    let s = if Graphics.text_width s > slot then
        String.sub s 0 (slot / Font.width) else s in
    let x = x + ((slot - Graphics.text_width s) / 2) in
    Graphics.draw b r (Color UI.look.ink) (Text (font, (x, y), s))
  in
  bars |> List.iteri (fun (i : int) ((v, l) : int * string) ->
    let x = r.left + 8 + (i * slot) in
    let h = v * tall / top in
    let bar = if UI.look.dark then Graphics.pale_blue else Graphics.dark_blue in
    Graphics.draw b r (Color bar)
      (Box { left = x + (slot / 6); top = base - h;
             right = x + slot - (slot / 6); bottom = base });
    text x (base - h - Font.height - 2) (string_of_int v);
    text x (base + 4) l);
  Graphics.draw b r (Color UI.look.ink)
    (Graphics.Line ((r.left + 4, base), (r.right - 4, base)))
(*e: function [[Chart.draw]] *)

(*s: function [[Chart.update]] *)
(* A tick reads the file again: drawn again when it changed. *)
let update (c : t) (e : UI.event) : bool =
  match e with
  | UI.Tick ->
      let s = load c in
      if s = c.text then false else begin c.text <- s; true end
  | UI.Press _ | UI.Drag _ | UI.Key _ | UI.Release _ -> false
(*e: function [[Chart.update]] *)

(*s: functions [[Chart]] element and view *)
(* [element r file values labels]: the chart of the cells values of the
 * sheet in file, labelled by the cells labels. *)
let element (r : Cap.read) (file : string) (values : string)
    (labels : string) : UI.element =
  let c = { read = r; file; values = Sheet.cells values;
            labels = Sheet.cells labels; text = "" } in
  c.text <- load c;
  { size = (width, height); paint = draw c; update = update c }

(* [view r file values labels] opens the chart in a pane. *)
let view (r : Cap.read) (file : string) (values : string) (labels : string)
    : unit =
  ignore (Panes.open_app ("Chart " ^ file) (element r file values labels)
            Panes.Left)
(*e: functions [[Chart]] element and view *)
(*e: micro/office/Chart.ml *)
