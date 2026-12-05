(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Model.mli *)
module G = TinyLibGUI

(* the page's colours, bytes of the machine's palette: white, black, a
 * frame's grey, the selected box's blue, the status line's light grey,
 * selected text's pale blue *)
let white = 255
let black = 0
let grey = 153
let blue = 3
let light_grey = 204
let pale_blue = 188

type kind = [%mli]

type obj = [%mli]

(* a kind's word, as a file and a box's tab say it *)
let kind_name (k : kind) : string =
  match k with
  | Box_text -> "text"
  | Box_sheet -> "sheet"
  | Box_drawing -> "drawing"
  | Box_paint -> "paint"
  | Box_chart -> "chart"

type window = [%mli]

type doc = [%mli]

type edit = [%mli]

type command = [%mli]

type office = {
  mutable page : obj list;       (* the objects, the bottom one first *)
  mutable undo : obj list list;  (* the pages before, the last first *)
  mutable clean : obj list;      (* the page as it was last saved *)
  mutable sel : int option;      (* the selected object, its place in
                                  * page *)
  mutable editing : edit;        (* what the selected box is edited by *)
  mutable drag : (int * int * int * obj * bool) option;
                                 (* a box grabbed: the object, where the
                                  * mouse was, the object then, resizing *)
  mutable at : int * int;        (* the last click *)
  menu : G.menu_state;             (* the menus', and the mouse's buttons as
                                  * last seen *)
  mutable message : string;      (* the status line's *)
  mutable prefix : bool;         (* C-x typed *)
  where : window;                (* the file, the window's size, the page
                                  * shown *)
}

(* (eleven fields: tiny-ml's most on tiny-machine) *)

(*****************************************************************************)
(* The page's objects *)
(*****************************************************************************)

(* the page with its i-th object replaced, or removed (None) *)
let rec replace (l : obj list) (i : int) (b : obj option) : obj list =
  match l with
  | x :: rest ->
    if i > 0 then x :: replace rest (i - 1) b
    else (match b with Some b -> b :: rest | None -> rest)
  | [] -> []

let hit (o : office) (x : int) (y : int) : int option =
  let rec go i found = function
    | (b : obj) :: rest ->
      go (i + 1)
        (if b.page_no = o.where.shown && x >= b.x && x < b.x + b.w
            && y >= b.y && y < b.y + b.h then Some i
         else found) rest
    | [] -> found in
  go 0 None o.page

let selected (o : office) : int =
  match o.sel with
  | Some i -> i
  | None -> invalid_arg "Model.selected: no box selected"

let selected_box (o : office) : obj = List.nth o.page (selected o)

(* a change about to be made: the page as it is, kept for undo *)
let keep (o : office) = o.undo <- o.page :: o.undo


(* the selected box's data changed (a change, for undo, when it is
 * other data) *)
let change (o : office) (data : string) =
  let b = selected_box o in
  if data <> b.data then
    (keep o; o.page <- replace o.page (selected o) (Some { b with data }))
