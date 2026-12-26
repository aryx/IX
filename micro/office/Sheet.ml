(*s: micro/office/Sheet.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The spreadsheet: a grid of cells in a pane, each a number, a text or
 * a formula after an =, such as =b1*2+sum(a1:a3). Its cells, their
 * values and how a formula is computed are t-IX's: the Sheet.mli header
 * of tiny-office (TinyOffice/) tells them, with VisiCalc's history.
 *
 *     Sheet.view "budget.sheet"
 *
 * u-IX's own: a sheet is a file of its own, its cells a line each as
 * t-IX keeps them in a page ("b3 =b1+b2"), written again at each
 * Enter. So a page holds a sheet as the phrase that makes it,
 * {{Sheet.element "budget.sheet"}}, and the sheet's cells stay in its
 * file, which any pane also shows as text.
 *
 * A cell is chosen by a click or the arrows, and what it holds comes
 * to the line above the grid, where it is typed: Enter puts it back in
 * the cell and goes down a row.
 *
 * dropped:
 * Against t-IX's sheet (TinyOffice's Sheet): the ranges of cells
 * selected, copied, emptied and pasted; the sheet as a Markdown table
 * in a page's file; and its 26 columns and 99 rows, here the 6 and 12
 * of the pane. Its chart is a module of its own, Chart, which reads
 * the sheet's file.
 *)

(*****************************************************************************)
(* The cells *)
(*****************************************************************************)

(*s: functions [[Sheet]] files *)
let cols : int = 6
let rows : int = 12

(* [name c r] is a cell's name, its column and its row from 0: name 1 2
 * is "b3". *)
let name (c : int) (r : int) : string =
  String.make 1 (Char.chr (97 + c)) ^ string_of_int (r + 1)

(* The file's lines: each cell typed in, its name and what was typed. *)
let parse (text : string) : (string * string) list =
  String.split_on_char '\n' text
  |> List.filter (fun (l : string) -> String.contains l ' ')
  |> List.map (fun (l : string) ->
         let i = String.index l ' ' in
         (String.sub l 0 i, String.sub l (i + 1) (String.length l - i - 1)))

let unparse (cells : (string * string) list) : string =
  String.concat ""
    (List.map (fun ((n, s) : string * string) -> n ^ " " ^ s ^ "\n") cells)
(*e: functions [[Sheet]] files *)

(*s: type [[Sheet.value]] *)
(* A cell's value. An empty cell is the text "", 0 in a sum. An error
 * is shown in the cell: #SYNTAX, #REF, #TEXT (text in a sum), #DIV0, or
 * #CYCLE, a cell that needs itself. *)
type value = Num of int | Str of string | Err of string
(*e: type [[Sheet.value]] *)

(*s: exception [[Sheet.Bad]] *)
exception Bad of string
(*e: exception [[Sheet.Bad]] *)

(*****************************************************************************)
(* The formulas *)
(*****************************************************************************)

(*s: type [[Sheet.reader]] *)
(* A formula is read and computed in one pass, by recursive descent: an
 * expression is terms added, a term factors multiplied, a factor a
 * number, a cell, sum(cell:cell), a minus, or an expression in
 * parentheses. The reader: the formula, where it is, a cell's value. *)
type reader = { src : string; mutable pos : int; fetch : string -> value }
(*e: type [[Sheet.reader]] *)

(*s: functions [[Sheet]] characters *)
let peek (p : reader) : char =
  if p.pos < String.length p.src then p.src.[p.pos] else '\000'

let rec blanks (p : reader) : unit =
  if peek p = ' ' then begin p.pos <- p.pos + 1; blanks p end

let digit (c : char) : bool = c >= '0' && c <= '9'

let expect (p : reader) (c : char) : unit =
  blanks p;
  if peek p = c then p.pos <- p.pos + 1 else raise (Bad "SYNTAX")

let rec number (p : reader) (k : int) : int =
  if digit (peek p) then begin
    let d = Char.code (peek p) - 48 in
    p.pos <- p.pos + 1;
    number p ((k * 10) + d)
  end
  else k
(*e: functions [[Sheet]] characters *)

(*s: function [[Sheet.cell]] *)
(* A cell's name read: its column and its row, from 0. *)
let cell (p : reader) : int * int =
  blanks p;
  let c = peek p in
  if c < 'a' || c > 'z' then raise (Bad "SYNTAX");
  p.pos <- p.pos + 1;
  let r = number p 0 in
  if r < 1 || Char.code c - 97 >= cols || r > rows then raise (Bad "REF");
  (Char.code c - 97, r - 1)
(*e: function [[Sheet.cell]] *)

(*s: function [[Sheet.range]] *)
(* [range p] reads cell:cell, the names of the cells from one corner
 * to the other, column by column. *)
let range (p : reader) : string list =
  let c0, r0 = cell p in
  expect p ':';
  let c1, r1 = cell p in
  let names = ref [] in
  for c = min c0 c1 to max c0 c1 do
    for r = min r0 r1 to max r0 r1 do names := name c r :: !names done
  done;
  List.rev !names
(*e: function [[Sheet.range]] *)

(*s: function [[Sheet.int_of]] *)
let int_of (v : value) : int =
  match v with
  | Num k -> k
  | Str "" -> 0
  | Str _ -> raise (Bad "TEXT")
  | Err e -> raise (Bad e)
(*e: function [[Sheet.int_of]] *)

(*s: function [[Sheet.expr]] *)
let rec expr (p : reader) : int = sum p (term p)
(*e: function [[Sheet.expr]] *)

(*s: functions [[Sheet]] sums and products *)
and sum (p : reader) (v : int) : int =
  blanks p;
  match peek p with
  | '+' -> p.pos <- p.pos + 1; sum p (v + term p)
  | '-' -> p.pos <- p.pos + 1; sum p (v - term p)
  | _ -> v

and term (p : reader) : int = product p (factor p)

and product (p : reader) (v : int) : int =
  blanks p;
  match peek p with
  | '*' -> p.pos <- p.pos + 1; product p (v * factor p)
  | '/' ->
      p.pos <- p.pos + 1;
      let d = factor p in
      if d = 0 then raise (Bad "DIV0") else product p (v / d)
  | _ -> v
(*e: functions [[Sheet]] sums and products *)

(*s: function [[Sheet.factor]] *)
and factor (p : reader) : int =
  blanks p;
  match peek p with
  | c when digit c -> number p 0
  | '-' -> p.pos <- p.pos + 1; - (factor p)
  | '(' ->
      p.pos <- p.pos + 1;
      let v = expr p in
      expect p ')';
      v
  | 's' when p.pos + 4 <= String.length p.src
             && String.sub p.src p.pos 4 = "sum(" ->
      p.pos <- p.pos + 4;
      let names = range p in
      expect p ')';
      List.fold_left (fun (t : int) (n : string) -> t + int_of (p.fetch n))
        0 names
  | _ ->
      let c, r = cell p in
      int_of (p.fetch (name c r))
(*e: function [[Sheet.factor]] *)

(*s: function [[Sheet.formula]] *)
let formula (s : string) (fetch : string -> value) : value =
  let p = { src = s; pos = 0; fetch } in
  try
    let v = expr p in
    blanks p;
    if p.pos < String.length s then Err "SYNTAX" else Num v
  with Bad e -> Err e
(*e: function [[Sheet.formula]] *)

(*s: function [[Sheet.cells]] *)
(* [cells s]: the names of the range s, "b1:b3" (Chart's); "" none. *)
let cells (s : string) : string list =
  if s = "" then []
  else
    let p = { src = s; pos = 0; fetch = (fun (_ : string) -> Str "") } in
    let names = range p in
    if p.pos < String.length s then raise (Bad "SYNTAX") else names
(*e: function [[Sheet.cells]] *)

(*s: function [[Sheet.values]] *)
(* The values of the cells, by name, each computed once, the first time
 * it is asked for; a cell being computed is #CYCLE meanwhile, which is
 * what a cell that needs itself gets. The values are computed again
 * at each drawing: a sheet is small. *)
let values (cells : (string * string) list) : string -> value =
  let memo = Hashtbl.create 16 in
  let rec value (n : string) : value =
    match Hashtbl.find_opt memo n with
    | Some v -> v
    | None ->
        Hashtbl.replace memo n (Err "CYCLE");
        let typed =
          match List.assoc_opt n cells with Some s -> s | None -> ""
        in
        let v =
          if String.starts_with "=" typed then
            formula (String.sub typed 1 (String.length typed - 1)) value
          else
            try Num (int_of_string typed) with Failure _ -> Str typed
        in
        Hashtbl.replace memo n v;
        v
  in
  value
(*e: function [[Sheet.values]] *)

(*****************************************************************************)
(* Editing *)
(*****************************************************************************)

(*s: type [[Sheet.t]] *)
type t = {
  disk : Cap.disk;
  file : string;
  mutable cells : (string * string) list;  (* in the file's order *)
  mutable col : int;  (* the chosen cell *)
  mutable row : int;
  mutable typing : string;  (* the line above the grid *)
}
(*e: type [[Sheet.t]] *)

(*s: function [[Sheet.typed_in]] *)
let typed_in (s : t) (n : string) : string =
  match List.assoc_opt n s.cells with Some x -> x | None -> ""
(*e: function [[Sheet.typed_in]] *)

(*s: function [[Sheet.choose]] *)
(* [choose s c r] makes the cell c r the chosen one, what it holds
 * typed. *)
let choose (s : t) (c : int) (r : int) : unit =
  s.col <- max 0 (min (cols - 1) c);
  s.row <- max 0 (min (rows - 1) r);
  s.typing <- typed_in s (name s.col s.row)
(*e: function [[Sheet.choose]] *)

(*s: function [[Sheet.enter]] *)
(* What was typed put in the chosen cell ("": emptied), the file
 * written, the cell below chosen. *)
let enter (s : t) : unit =
  let n = name s.col s.row in
  let others =
    List.filter (fun ((m, _) : string * string) -> m <> n) s.cells
  in
  s.cells <- (if s.typing = "" then others else others @ [ (n, s.typing) ]);
  Files.write s.disk s.file (unparse s.cells);
  choose s s.col (s.row + 1)
(*e: function [[Sheet.enter]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: constants [[Sheet]] interface *)
let cell_w : int = 72
let cell_h : int = 20
let head_w : int = 32  (* the rows' numbers *)
let bar : int = 28  (* the line typed in, above the grid *)
(*e: constants [[Sheet]] interface *)

(*s: function [[Sheet.cell_rect]] *)
let cell_rect (r : Graphics.rect) (c : int) (row : int) : Graphics.rect =
  let x = r.left + head_w + (c * cell_w) in
  let y = r.top + bar + cell_h + (row * cell_h) in
  { left = x; top = y; right = x + cell_w; bottom = y + cell_h }
(*e: function [[Sheet.cell_rect]] *)

(*s: function [[Sheet.shown]] *)
(* A value as shown: a number on the right of its cell, a text or an
 * error on the left, cut to the cell. *)
let shown (v : value) : string * bool =
  match v with
  | Num k -> (string_of_int k, true)
  | Str x -> (x, false)
  | Err e -> ("#" ^ e, false)
(*e: function [[Sheet.shown]] *)

(*s: function [[Sheet.draw]] *)
let draw (s : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color Graphics.paper) (Box r);
  let line = name s.col s.row ^ ": " ^ s.typing ^ "_" in
  Graphics.draw b r (Color Graphics.black)
    (Text (font, r.left + 8, r.top + 6, line));
  let value = values s.cells in
  let fit = (cell_w - 8) / Font.width in
  for c = 0 to cols - 1 do
    let k = cell_rect r c (-1) in
    let letter = String.make 1 (Char.chr (97 + c)) in
    Graphics.draw b r (Color Graphics.black)
      (Text (font, k.left + (cell_w / 2) - 4, k.top + 2, letter))
  done;
  for row = 0 to rows - 1 do
    let k = cell_rect r 0 row in
    Graphics.draw b r (Color Graphics.black)
      (Text (font, r.left + 6, k.top + 2, string_of_int (row + 1)));
    for c = 0 to cols - 1 do
      let k = cell_rect r c row in
      if c = s.col && row = s.row then
        Graphics.draw b r (Color Graphics.pale_blue) (Box k);
      Graphics.draw b r (Color Graphics.grey) (Frame k);
      let text, right = shown (value (name c row)) in
      let text =
        if String.length text > fit then String.sub text 0 fit else text
      in
      let x =
        if right then k.right - 4 - Graphics.text_width text
        else k.left + 4
      in
      Graphics.draw b r (Color Graphics.black)
        (Text (font, x, k.top + 2, text))
    done
  done
(*e: function [[Sheet.draw]] *)

(*s: function [[Sheet.update]] *)
(* A click chooses a cell, the arrows move to the next one; a key typed
 * goes to the line, Enter to the cell, Backspace takes the last
 * character back. *)
let update (s : t) (e : UI.event) : bool =
  match e with
  | UI.Press (r, x, y) ->
      let c = (x - r.left - head_w) / cell_w in
      let row = (y - r.top - bar - cell_h) / cell_h in
      if x < r.left + head_w || y < r.top + bar + cell_h || c >= cols
         || row >= rows
      then false
      else begin choose s c row; true end
  | UI.Key k -> (
      match Input.arrow k with
      | Some Input.Up -> choose s s.col (s.row - 1); true
      | Some Input.Down -> choose s s.col (s.row + 1); true
      | Some Input.Left -> choose s (s.col - 1) s.row; true
      | Some Input.Right -> choose s (s.col + 1) s.row; true
      | None when k = '\n' -> enter s; true
      | None when k = '\008' || k = '\127' ->
          let n = String.length s.typing in
          if n > 0 then s.typing <- String.sub s.typing 0 (n - 1);
          true
      | None when Char.code k >= 32 && Char.code k < 127 ->
          s.typing <- s.typing ^ String.make 1 k;
          true
      | None -> false)
  | UI.Release _ | UI.Drag _ | UI.Tick -> false
(*e: function [[Sheet.update]] *)

(*s: functions [[Sheet]] element and view *)
(* A sheet in a page: Edit.insert "Sheet.element \"budget.sheet\"". The
 * file is made at the first Enter when there is none. *)
let element (d : Cap.disk) (file : string) : UI.element =
  let cells =
    if Files.exists (Cap.read d) file then parse (Files.read (Cap.read d) file)
    else []
  in
  let s = { disk = d; file; cells; col = 0; row = 0; typing = "" } in
  choose s 0 0;
  { size = (head_w + (cols * cell_w) + 8,
            bar + ((rows + 1) * cell_h) + 8);
    paint = draw s; update = update s }

(* [view d file] opens the sheet of file in a pane. *)
let view (d : Cap.disk) (file : string) : unit =
  ignore (Panes.open_app file (element d file) Panes.Left)
(*e: functions [[Sheet]] element and view *)
(*e: micro/office/Sheet.ml *)
