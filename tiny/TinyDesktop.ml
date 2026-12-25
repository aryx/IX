(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyDesktop.mli *)

module D = TinyLibDraw

module TSys = TinyLibSystem

(*****************************************************************************)
(* What tiny-windows gives a desktop's window *)
(*****************************************************************************)

(* the two descriptors it has beside the five of every window
 * (TinyWindows.create): the control, where our lines go, and the
 * windows' list, a box. A program of a plain window has neither, and
 * the writes and reads fail, as they would on any closed descriptor *)
let fd_control = 5
let fd_listing = 6

(* a line for tiny-windows (TinyWindows.order says which) *)
let ask line =
  try TSys.write fd_control (line ^ "\n") with Failure _ -> ()
let words (l : int list) = String.concat " " (List.map string_of_int l)

(* A plain window, as the list says it: its shell's pid, its inside on
 * the screen, its label. The front one is the list's first. *)
type shown = {
  pid : int; x0 : int; y0 : int; x1 : int; y1 : int; label : string
}

let shown_of (s : string) : shown list =
  List.filter_map (fun line ->
    match String.split_on_char ' ' line with
    | pid :: x0 :: y0 :: x1 :: y1 :: label -> (
        try
          Some { pid = int_of_string pid; x0 = int_of_string x0;
                 y0 = int_of_string y0; x1 = int_of_string x1;
                 y1 = int_of_string y1; label = String.concat " " label }
        with Failure _ -> None)
    | _ -> None)
    (String.split_on_char '\n' s)

(* the panel's height (tiny-windows makes its strip so), and what is
 * left of the screen above it *)
let panel_h = 24
let room = D.screen_h - panel_h

(*****************************************************************************)
(* The programs' table *)
(*****************************************************************************)

(* A line of /lib/apps: the menu's group, the program's name, its
 * window's inside, the command typed in its shell ("" for a shell
 * alone). *)
type app = {
  group : string; name : string; wide : int; high : int; command : string
}

let apps_of (text : string) : app list =
  List.filter_map (fun line ->
    match List.map String.trim (String.split_on_char '|' line) with
    | [ group; name; size; command ] when group <> "" && group.[0] <> '#' -> (
        match String.split_on_char 'x' size with
        | [ w; h ] -> (
            try
              Some { group = group; name = name; wide = int_of_string w;
                     high = int_of_string h; command = command }
            with Failure _ -> None)
        | _ -> None)
    | _ -> None)
    (String.split_on_char '\n' text)

let apps caps =
  try apps_of (TSys.read_file caps (Fpath.v "/lib/apps")) with Failure _ -> []

(* the menu's lines: a group's name, then its programs *)
type row = Heading of string | Program of app

let rows (l : app list) : row list =
  let rec go group acc l =
    match l with
    | [] -> List.rev acc
    | a :: rest ->
        if a.group = group then go group (Program a :: acc) rest
        else go a.group (Program a :: Heading a.group :: acc) rest in
  go "" [] l

(* the menu's size: a line is 16 pixels, with 4 above and below *)
let menu_w = 200
let menu_h (l : row list) = (16 * List.length l) + 8

(*****************************************************************************)
(* Drawing *)
(*****************************************************************************)

(* our images: 0 is our window; the colours, tiny-windows' and a dark
 * one for the panel *)
let grey = 1
let white = 2
let black = 3
let blue = 4
let pale = 5
let dark = 6
let colours =
  D.d_colour grey 0xaa ^ D.d_colour white 255 ^ D.d_colour black 0
  ^ D.d_colour blue 0x36 ^ D.d_colour pale 0x99 ^ D.d_colour dark 0x33

let draw caps s = try TSys.write (TSys.fd_draw caps) s with Failure _ -> ()

(* a text cut to n characters *)
let cut n s = if String.length s <= n then s else String.sub s 0 n

(* a button: its box filled, its text at its left, 4 pixels down *)
let button (x0, y0, x1, y1) fill ink text =
  D.d_fill 0 fill (x0, y0, x1, y1)
  ^ D.d_text 0 ink (x0 + 8, y0 + 4) (cut ((x1 - x0 - 16) / 8) text)

(* whether (x, y) is in a rectangle *)
let inside (x0, y0, x1, y1) x y = x >= x0 && x < x1 && y >= y0 && y < y1

(* The loop of each of the three: whatever is ready first, the mouse or
 * the list, given to f with what it keeps, until f says it is done; a
 * tick every so many milliseconds when given. A list whose box ended
 * (tiny-windows gone) ends it too. *)
type event = Mouse of int * int * int | Listing of shown list | Tick

let rec events caps (every : int option) (f : event -> 'a -> 'a option)
    (state : 'a) : Exit.t =
  let mouse = TSys.fd_mouse caps and listing = fd_listing in
  let until =
    match every with Some ms -> Some (TSys.millis caps + ms) | None -> None in
  let next =
    match TSys.ready [ mouse; listing ] until with
    | None -> Some Tick
    | Some fd when fd = listing ->
        let s = TSys.read fd 4096 in
        if s = "" then None else Some (Listing (shown_of s))
    | Some fd -> (
        let s = TSys.read fd 16 in
        if s = "" then None
        else
          match D.mouse_event s with
          | Some m -> Some (Mouse (m.mo_x, m.mo_y, m.mo_buttons))
          | None -> Some Tick)
  in
  match next with
  | None -> Exit.OK
  | Some e -> (
      match f e state with
      | Some state -> events caps every f state
      | None -> Exit.OK)

(*****************************************************************************)
(* The panel *)
(*****************************************************************************)

(* its buttons: Start, Exposé, and one a window from x = 144 on, as many
 * as fit *)
let start_box = 0, 0, 64, panel_h
let expose_box = 64, 0, 136, panel_h
let window_box i = 144 + (140 * i), 2, 144 + (140 * i) + 136, panel_h - 2
let fits i = 144 + (140 * i) + 136 <= D.screen_w

let panel_picture (l : shown list) =
  D.d_fill 0 dark (0, 0, D.screen_w, panel_h)
  ^ button start_box blue white "Start"
  ^ button (64 + 4, 2, 136 - 4, panel_h - 2) pale black "Expose"
  ^ String.concat ""
      (List.mapi (fun i w ->
         if not (fits i) then ""
         else if i = 0 then button (window_box i) blue white w.label
         else button (window_box i) pale black w.label) l)

(* What the panel keeps: the windows, the mouse's buttons last seen. A
 * popup asked for takes the mouse, and the release with it: the
 * buttons are then kept as none, or the next press would not be one *)
let panel_event caps (menu : int) e ((l : shown list), buttons) =
  match e with
  | Listing l -> draw caps (panel_picture l); Some (l, buttons)
  | Tick -> Some (l, buttons)
  | Mouse (x, y, b) ->
      if b land 1 <> 0 && buttons land 1 = 0 then begin
        if inside start_box x y then
          (ask
             ("popup " ^ words [ 0; room - menu; menu_w; room ]
              ^ " /bin/desktop menu");
           Some (l, 0))
        else if inside expose_box x y then
          (ask
             ("popup " ^ words [ 0; 0; D.screen_w; room ]
              ^ " /bin/desktop expose");
           Some (l, 0))
        else begin
          List.iteri (fun i w ->
            if fits i && inside (window_box i) x y then
              ask ("front " ^ string_of_int w.pid)) l;
          Some (l, b)
        end
      end
      else Some (l, b)

let panel caps =
  let menu = menu_h (rows (apps caps)) in
  draw caps (colours ^ panel_picture []);
  (* a first shell, so that there is something to type in *)
  ask "new 32 32 678 438";
  events caps None (panel_event caps menu) ([], 0)

(*****************************************************************************)
(* The start menu *)
(*****************************************************************************)

(* the line under the mouse (its rectangle, 4 pixels below the top), lit *)
let menu_picture (l : row list) (lit : int) =
  let h = menu_h l in
  D.d_fill 0 black (0, 0, menu_w, h)
  ^ D.d_fill 0 white (1, 1, menu_w - 1, h - 1)
  ^ String.concat ""
      (List.mapi (fun i r ->
         let y = 4 + (16 * i) in
         match r with
         | Heading g -> D.d_text 0 grey (8, y) g
         | Program a ->
             if i = lit then
               D.d_fill 0 blue (2, y, menu_w - 2, y + 16)
               ^ D.d_text 0 white (16, y) a.name
             else D.d_text 0 black (16, y) a.name) l)

(* where a program's window goes: a step lower and to the right for each
 * window already there, kept on the screen *)
let place n (a : app) =
  let x0 = 48 + (32 * (n mod 6)) and y0 = 32 + (32 * (n mod 6)) in
  let w = a.wide + 6 and h = a.high + 6 in
  let x0 = max 0 (min x0 (D.screen_w - w)) and y0 = max 0 (min y0 (room - h)) in
  [ x0; y0; x0 + w; y0 + h ]

(* What the menu keeps: the windows' number, the line lit, and whether a
 * press is ours yet. The press that opened the menu is the panel's: one
 * is ours only after the mouse was seen with no button. A press on a
 * program opens it; anywhere else but a heading, the menu goes. *)
let menu_event caps (l : row list) e (n, lit, armed) =
  match e with
  | Listing w -> Some (List.length w, lit, armed)
  | Tick -> Some (n, lit, armed)
  | Mouse (x, y, b) ->
      let i = if x >= 0 && x < menu_w && y >= 4 then (y - 4) / 16 else -1 in
      let row = if i >= 0 then List.nth_opt l i else None in
      let i = match row with Some (Program _) -> i | _ -> -1 in
      if i <> lit then draw caps (menu_picture l i);
      if b land 1 = 0 then Some (n, i, true)
      else if not armed then Some (n, i, false)
      else (
        match row with
        | Some (Program a) ->
            ask ("new " ^ words (place n a) ^ " " ^ a.command); None
        | Some (Heading _) -> Some (n, i, armed)
        | None -> None)

let menu caps =
  let l = rows (apps caps) in
  draw caps (colours ^ menu_picture l (-1));
  events caps None (menu_event caps l) (0, -1, false)

(*****************************************************************************)
(* Exposé *)
(*****************************************************************************)

(* The windows side by side, in a grid of about as many columns as
 * rows, each window shrunk k times to fit its cell with its label
 * under it. A window's picture is a z of its image, which tiny-windows
 * lets a desktop's window name by minus its pid. Its rectangle on our
 * window is given with it, for the click. *)
let layout (l : shown list) : (shown * (int * int * int * int) * int) list =
  let n = List.length l in
  let rec side c = if c * c >= n then c else side (c + 1) in
  let cols = max 1 (side 1) in
  let lines = max 1 ((n + cols - 1) / cols) in
  let cw = D.screen_w / cols and ch = room / lines in
  List.mapi (fun i w ->
    let iw = w.x1 - w.x0 and ih = w.y1 - w.y0 in
    let over a b = (a + b - 1) / b in
    let k = max 1 (max (over iw (max 1 (cw - 32))) (over ih (max 1 (ch - 48)))) in
    let tw = iw / k and th = ih / k in
    let x = ((i mod cols) * cw) + ((cw - tw) / 2)
    and y = ((i / cols) * ch) + ((ch - th - 20) / 2) in
    (w, (x, y, x + tw, y + th), k)) l

(* the windows' pictures alone, which a tick makes again: the rest does
 * not change between two lists, and the less there is to draw, the
 * sooner tiny-windows reads the mouse again (a press it does not read
 * before the release is lost, since the kernel's mouse is a box) *)
let pictures (l : shown list) =
  String.concat ""
    (List.map (fun (w, r, k) -> D.d_shrink 0 (0 - w.pid) r (0, 0) k)
       (layout l))

let expose_picture (l : shown list) =
  let frame i (x0, y0, x1, y1) =
    D.d_fill 0 (if i = 0 then blue else pale) (x0 - 3, y0 - 3, x1 + 3, y1 + 3) in
  D.d_fill 0 dark (0, 0, D.screen_w, room)
  ^ (if l = [] then
       D.d_text 0 white (D.screen_w / 2 - 152, room / 2 - 8)
         "no window: Start opens a program"
     else "")
  ^ String.concat ""
      (List.mapi (fun i (w, r, k) ->
         let x0, _, x1, y1 = r in
         let text = cut ((x1 - x0) / 8) w.label in
         frame i r
         ^ D.d_shrink 0 (0 - w.pid) r (0, 0) k
         ^ D.d_text 0 white
             (((x0 + x1) / 2) - (4 * String.length text), y1 + 6) text)
         (layout l))

(* What Exposé keeps: the windows, whether a press is ours yet (as the
 * menu's). The pictures are made again each second, so they are live. A
 * press on a window brings it to the front; anywhere else, Exposé
 * goes. *)
let expose_event caps e (l, armed) =
  match e with
  | Listing l -> draw caps (expose_picture l); Some (l, armed)
  | Tick -> draw caps (pictures l); Some (l, armed)
  | Mouse (x, y, b) ->
      if b land 1 = 0 then Some (l, true)
      else if not armed then Some (l, false)
      else begin
        List.iter (fun ((w : shown), (x0, y0, x1, y1), _) ->
          if inside (x0 - 3, y0 - 3, x1 + 3, y1 + 3) x y then
            ask ("front " ^ string_of_int w.pid))
          (layout l);
        None
      end

let expose caps =
  draw caps colours;
  events caps (Some 1000) (expose_event caps) ([], false)

(*****************************************************************************)
(* The main *)
(*****************************************************************************)

let main
    (caps :
      < Cap.draw; Cap.mouse; Cap.open_in; Cap.exec; Cap.clock; Cap.stderr; .. >)
    (argv : string array) : Exit.t =
  match Array.to_list argv with
  | [ _ ] ->
      let why =
        TSys.exec caps (Fpath.v "/bin/windows")
          [ "/bin/windows"; "-panel"; "/bin/desktop"; "panel" ] [] in
      TSys.eprint caps ("desktop: no /bin/windows: " ^ why ^ "\n");
      Exit.Code 1
  | [ _; "panel" ] -> panel caps
  | [ _; "menu" ] -> menu caps
  | [ _; "expose" ] -> expose caps
  | _ ->
      TSys.eprint caps "usage: desktop [panel | menu | expose]\n";
      Exit.Code 1
