(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyWindows.mli *)

module D = TinyLibDraw

module TSys = TinyLibSystem

(* what we write to a window's shell, or draw, when it may be gone: its
 * end's error ignored, the window deleted when its pipes end *)
let put fd s = try TSys.write fd s with Failure _ -> ()

(*****************************************************************************)
(* Drawing: messages gathered, written at each turn of the loop *)
(*****************************************************************************)

(* our images: the screen (or our window), the colours; a window's and
 * its programs' are numbers from 16 *)
let screen = 0
let grey = 1
let white = 2
let black = 3
let blue = 4
let pale = 5
let red = 6

(* (a write a kilobyte: a message joined to n bytes copies them; only
 * flush draws, by Cap.draw, as TinyLibPlayground's; old: send wrote each
 * kilobyte as it was full) *)
let gathered = ref ""
let full : string list ref = ref []
let flush caps =
  let fd = TSys.fd_draw caps in
  List.iter (put fd) (List.rev !full);
  if !gathered <> "" then put fd !gathered;
  full := [];
  gathered := ""
let send m =
  gathered := !gathered ^ m;
  if String.length !gathered > 1024 then begin
    full := !gathered :: !full;
    gathered := ""
  end

(* the numbers in use; the lowest free one *)
let used = ref []
let fresh () =
  let rec from n = if List.mem n !used then from (n + 1) else n in
  let n = from 16 in
  used := n :: !used;
  n
let release n = used := List.filter (fun k -> k <> n) !used

(* a rectangle is its two corners; what two have in common; one of no pixel *)
let clip (ax0, ay0, ax1, ay1) (bx0, by0, bx1, by1) =
  max ax0 bx0, max ay0 by0, min ax1 bx1, min ay1 by1
let empty (x0, y0, x1, y1) = x1 <= x0 || y1 <= y0
let inside (x0, y0, x1, y1) x y = x >= x0 && x < x1 && y >= y0 && y < y1
let fill dst colour r =
  if not (empty r) then
    send (D.d_fill dst colour r)
let everything = 0, 0, D.screen_w, D.screen_h

(*****************************************************************************)
(* Windows *)
(*****************************************************************************)

(* What a window is. A plain one is a shell's, with a border, and the
 * right button's menu acts on it. The two others are the desktop's,
 * a program run without a shell (tiny-desktop, for one): a panel is a
 * strip along the bottom, in front of the plain windows; a popup is in
 * front of everything, and the mouse is all its own while it is there
 * (a menu sees the click that closes it). *)
type kind = Plain | Panel | Popup
let plain kind = match kind with Plain -> true | Panel | Popup -> false
let popup kind = match kind with Popup -> true | Plain | Panel -> false

(* A window. Our ends of what its shell was given: its keys, what it
 * prints, what it draws, its mouse. A desktop's window is also given
 * the windows' list, a box whose end we write (listing; -1 for a plain
 * one). The label is what the panel shows of the window: the last line
 * typed in it *)
type ends = {
  keys : int; mutable keys_open : bool; prints : int; draws : int; mouse : int;
  kind : kind; listing : int; mutable label : string
}

(* what is in it: the drawn bytes that are not a whole message yet; its
 * programs' numbers for their images, and ours; whether it is a
 * picture; where the next character goes, and the line typed so far *)
type page = {
  mutable pending : string; mutable ids : (int * int) list;
  mutable picture : bool;
  mutable col : int; mutable row : int; mutable line : string;
  mutable cursor : int;
    (* the mouse's look its program asked for (d_cursor) *)
  mutable queued : string;
    (* a line to type for the shell once it prints its prompt (new's) *)
}

(* its image (w by h pixels) and where its border's corner is on the
 * screen; its shell's pid. (Three records: tiny-ml makes one of
 * nine fields at most, an expression being 11 registers deep.) *)
type window = {
  mutable image : int; mutable w : int; mutable h : int;
  mutable x : int; mutable y : int; pid : int;
  ends : ends; page : page
}

(* the plain windows, the front one first: it has the keys; the
 * desktop's, in front of them, the front one first too (the popups,
 * then the panel) *)
let windows = ref []
let desks = ref []
let current w = match !windows with v :: _ -> v == w | [] -> false

(* The mouse's look on the screen: the front window's, as its program
 * asked for it (d_cursor), while the mouse is in that window; the arrow
 * anywhere else. Sent only when it changes. *)
let shown_cursor = ref 0
let show_cursor kind =
  if kind <> !shown_cursor then begin
    (* (the number its program's message carried: 1 a hand) *)
    shown_cursor := kind;
    send (D.d_cursor (if kind = 1 then D.Cursor_hand else D.Cursor_arrow))
  end

let border = 3
(* a desktop's window has no border: its program draws all of it *)
let edge w = if plain w.ends.kind then border else 0
let outer w = w.x, w.y, w.x + w.w + (2 * edge w), w.y + w.h + (2 * edge w)
let inner w = w.x + edge w, w.y + edge w, w.x + edge w + w.w, w.y + edge w + w.h

(* the panel's height, 0 while there is none; what is left of the
 * screen's height for the plain windows that are made *)
let panel_h = ref 0
let room () = D.screen_h - !panel_h

(* The windows' list, written to each desktop's window when it changes:
 * a line a plain window, the front one first: its shell's pid (which
 * the desktop names it by), its inside on the screen (its image's
 * size, which Exposé shrinks), its label *)
let announce () =
  let line w =
    let x0, y0, x1, y1 = inner w in
    String.concat " "
      (List.map string_of_int [ w.pid; x0; y0; x1; y1 ] @ [ w.ends.label ])
    ^ "\n" in
  let all = String.concat "" (List.map line !windows) in
  List.iter (fun d -> put d.ends.listing all) !desks

(* a rectangle's four sides, so many pixels thick, each given to f *)
let sides (x0, y0, x1, y1) t f =
  f (x0, y0, x1, y0 + t); f (x0, y1 - t, x1, y1);
  f (x0, y0, x0 + t, y1); f (x1 - t, y0, x1, y1)

(* a window's part in a rectangle of the screen: its border (the
 * current one's is blue), its image *)
let show r w =
  sides (outer w) (edge w) (fun side ->
    fill screen (if current w then blue else pale) (clip r side));
  let c = clip r (inner w) in
  if not (empty c) then begin
    let x0, y0, _, _ = c in
    send
      (D.d_draw screen w.image (-1) c (x0 - w.x - edge w, y0 - w.y - edge w))
  end

(* a rectangle of the screen again: the background, the windows back to
 * front, the desktop's last. With no window at all, the background says
 * where the window system is: it has no other way to say it *)
let refresh r =
  fill screen grey r;
  if !windows = [] && !desks = [] then
    send
      (D.d_text screen white (D.screen_w / 2 - 172, D.screen_h / 2 - 8)
         "the right button: New, Resize, Move, Delete, Exit");
  List.iter (show r) (List.rev !windows);
  List.iter (show r) (List.rev !desks)

(* a rectangle of a window's image changed: that part of the screen
 * again, from the window to the front. All of the window at each
 * change would copy 80,000 pixels for a ball of 16 moved, more than
 * the machine has time for between two moves. *)
let update w (x0, y0, x1, y1) =
  let r =
    clip (inner w)
      (x0 + w.x + edge w, y0 + w.y + edge w,
       x1 + w.x + edge w, y1 + w.y + edge w) in
  let rec upto l =
    match l with
    | [] -> []
    | v :: rest -> if v == w then [ v ] else v :: upto rest in
  (* (the desktop's windows are in front of every plain one) *)
  let over =
    if List.memq w !desks then List.rev (upto !desks)
    else List.rev (upto !windows) @ List.rev !desks in
  if not (empty r) then List.iter (show r) over

(* the smallest rectangle with both; one of no pixel is no part of it *)
let both a b =
  if empty a then b else if empty b then a
  else
    (let ax0, ay0, ax1, ay1 = a and bx0, by0, bx1, by1 = b in
     min ax0 bx0, min ay0 by0, max ax1 bx1, max ay1 by1)

(*****************************************************************************)
(* A window's text *)
(*****************************************************************************)

(* the cell where the next character goes: a bar under it, or none *)
let cursor w ink =
  fill w.image ink
    (w.page.col * 8, (w.page.row * 16) + 13,
     (w.page.col * 8) + 8, (w.page.row * 16) + 15)

(* the next line; at the bottom the image is drawn on itself a line up
 * (counted: what shows is then all of the window) *)
let scrolls = ref 0
let newline w =
  let last = ((w.h / 16) - 1) * 16 in
  w.page.col <- 0;
  if (w.page.row + 1) * 16 <= last then w.page.row <- w.page.row + 1
  else
    (incr scrolls;
     send (D.d_draw w.image w.image (-1) (0, 0, w.w, last) (0, 16));
     fill w.image white (0, last, w.w, w.h))

(* what a program printed: the characters that fit the line are one
 * text, on cells made white. An ENQ (5) is a question: the window's
 * size, posted in its mouse box as a mouse at (width, height) with the
 * buttons -1 *)
let print w s =
  let n = String.length s in
  let cells k =
    fill w.image white
      (w.page.col * 8, w.page.row * 16,
       (w.page.col + k) * 8, (w.page.row * 16) + 16) in
  let rec from i =
    if i < n then begin
      if s.[i] = '\n' then (newline w; from (i + 1))
      else if s.[i] = '\b' then
        (if w.page.col > 0 then (w.page.col <- w.page.col - 1; cells 1);
         from (i + 1))
      else if s.[i] = '\005' then
        (put w.ends.mouse
           (D.i16 w.w ^ D.i16 0 ^ D.i16 w.h ^ D.i16 0 ^ D.i16 (-1) ^ D.i16 (-1));
         from (i + 1))
      else begin
        if (w.page.col + 1) * 8 > w.w then newline w;
        let room = (w.w / 8) - w.page.col in
        let rec upto j =
          if j < n && j - i < room && s.[j] >= ' ' then upto (j + 1) else j in
        let j = max (i + 1) (upto i) in
        cells (j - i);
        send
          (D.d_text w.image black (w.page.col * 8, w.page.row * 16)
             (String.sub s i (j - i)));
        w.page.col <- w.page.col + j - i;
        from j
      end
    end
  in
  let row = w.page.row and before = !scrolls in
  cursor w white;
  from 0;
  cursor w black;
  w.page.picture <- false;
  (* the lines it went through; all of it if it scrolled *)
  if !scrolls <> before then update w (0, 0, w.w, w.h)
  else update w (0, row * 16, w.w, (w.page.row + 1) * 16)

(* a key for the window that has them: a picture's program gets it as
 * typed; a text's line is edited here and given whole (Control-D with
 * nothing typed is its input's end) *)
let key w c =
  let give s = if w.ends.keys_open then put w.ends.keys s in
  if w.page.picture then give (String.make 1 c)
  else if c = '\n' || c = '\r' then begin
    print w "\n"; give (w.page.line ^ "\n");
    if w.page.line <> "" then (w.ends.label <- w.page.line; announce ());
    w.page.line <- ""
  end
  else if c = '\b' || c = '\127' then begin
    if w.page.line <> "" then
      (w.page.line <- String.sub w.page.line 0 (String.length w.page.line - 1);
       print w "\b")
  end
  else if c = '\004' then begin
    if w.page.line = "" then
      (if w.ends.keys_open then
         (w.ends.keys_open <- false; TSys.close w.ends.keys))
    else (give w.page.line; w.page.line <- "")
  end
  else if c >= ' ' then
    (w.page.line <- w.page.line ^ String.make 1 c; print w (String.make 1 c))

(*****************************************************************************)
(* A window's picture: its programs' messages, renumbered *)
(*****************************************************************************)

(* our number for one of the window's programs': 0 is the window's
 * image, -1 no mask; one they did not make is none of ours either, and
 * the kernel says so *)
let ours w k =
  if k = 0 then w.image
  (* a desktop's window names a plain window's image by minus its pid,
   * which the windows' list gives: that is how tiny-desktop's Exposé
   * copies them, shrunk *)
  else if k < -1 && not (plain w.ends.kind) then
    (match List.find_opt (fun v -> v.pid + k = 0) !windows with
     | Some v -> v.image
     | None -> 32767)
  else if k < 0 then k
  else
    (let rec find l =
       match l with
       | [] -> 32767
       | (theirs, mine) :: rest -> if theirs = k then mine else find rest in
     find w.page.ids)

(* the bytes read from its pipe, after those that were not a whole
 * message: each message sent on with our numbers (an image made gets
 * one, an image freed gives it back; the window's image is not theirs
 * to make or free). The window is a picture when one drew in it, and
 * what they changed of it, one rectangle around it all, is shown *)
let forward w s =
  let p = w.page.pending ^ s in
  let n = String.length p in
  let nothing = 0, 0, 0, 0 in
  let rec next i drew =
    if i >= n then i, drew
    else begin
      let ({ ds_length = len; ds_images = images } : D.message_shape) =
        D.d_shape p i in
      if len < 0 then n, drew
      else if i + len > n then i, drew
      else begin
        let letter = p.[i] and first = D.int16 p (i + 1) in
        if letter = 'a' && first > 0 && ours w first = 32767 then
          w.page.ids <- (first, fresh ()) :: w.page.ids;
        if letter = 'c' then begin
          w.page.cursor <- first; if current w then show_cursor first
        end
        else if first <> 0 || (letter <> 'a' && letter <> 'f') then begin
          send (String.make 1 letter);
          for k = 0 to images - 1 do
            send (D.i16 (ours w (D.int16 p (i + 1 + (2 * k)))))
          done;
          send (String.sub p (i + 1 + (2 * images)) (len - 1 - (2 * images)))
        end;
        if letter = 'f' then
          (release (ours w first);
           w.page.ids <-
             List.filter (fun (theirs, _) -> theirs <> first) w.page.ids);
        (* what it changed of the window: a draw's rectangle, a line's two
         * ends, an ellipse's box, a polygon's corners' box, a text's
         * cells, a row of pixels *)
        let at k = D.int16 p (i + 1 + (2 * k)) in
        let changed =
          if first <> 0 then nothing
          else if letter = 'd' then at 3, at 4, at 5, at 6
          else if letter = 'z' then at 2, at 3, at 4, at 5
          else if letter = 'l' then
            min (at 2) (at 4), min (at 3) (at 5),
            max (at 2) (at 4) + 1, max (at 3) (at 5) + 1
          else if letter = 'e' || letter = 'E' then
            at 2 - at 4, at 3 - at 5, at 2 + at 4 + 1, at 3 + at 5 + 1
          else if letter = 'P' then
            (let rec box k (x0, y0, x1, y1) =
               if k >= at 2 then x0, y0, x1, y1
               else
                 let x = at (3 + (2 * k)) and y = at (4 + (2 * k)) in
                 box (k + 1) (min x0 x, min y0 y, max x1 x, max y1 y) in
             if at 2 = 0 then nothing else box 1 (at 3, at 4, at 3, at 4))
          else if letter = 's' then at 2, at 3, at 2 + (8 * at 4), at 3 + 16
          else if letter = 't' && at 5 land 16 <> 0 then
            at 2, at 3, at 2 + (4 * at 4), at 3 + 4
          else if letter = 't' then
            (let k = if at 5 land 8 <> 0 then 2 else 1 in
             at 2, at 3, at 2 + (8 * k * at 4) + (4 * k), at 3 + (16 * k))
          else if letter = 'p' then at 1, at 2, at 1 + at 3, at 2 + 1
          else nothing in
        next (i + len) (both drew changed)
      end
    end
  in
  let i, drew = next 0 nothing in
  w.page.pending <- String.sub p i (n - i);
  if not (empty drew) then (w.page.picture <- true; update w drew)

(*****************************************************************************)
(* Windows made, and ended *)
(*****************************************************************************)

(* where a window's corner goes: its inside at a multiple of 4 pixels
 * across, so that its rows and the screen's are at the same place in a
 * word, which the kernel then copies a word at a time *)
let snap x = x - ((x + border) land 3)

(* the inside of a rectangle swept: whole characters, 8 by 16 *)
let cells (x0, y0, x1, y1) =
  (x1 - x0 - (2 * border)) / 8 * 8, (y1 - y0 - (2 * border)) / 16 * 16

(* The desktop's control: a pipe that every desktop's window writes its
 * lines to (order, below), its descriptor 5. Made by main before any
 * window, so that its ends are 5 and 6 here, which the children's dup2
 * relies on (see create) *)
let control = ref None

(* a window of that rectangle of the screen, a program in it: three
 * pipes and a box, the program given an end of each as its 0, its 1
 * and 2, its 3 and its 4. A plain window's program is a shell, and its
 * inside is whole characters, 8 by 16; queued is a line to type for it.
 * A desktop's window runs the program of argv without a shell, and is
 * also given the control's writing end as its 5 and the windows' list,
 * a box, as its 6. No window when the kernel has no pipe or no process
 * left *)
let create (caps : < Cap.draw; Cap.mouse; Cap.pipe; Cap.fork; Cap.exec; .. >)
    r kind argv queued =
  let x0, y0, x1, y1 = r in
  let made make = try Some (make caps) with Failure _ -> None in
  let k = made TSys.pipe and p = made TSys.pipe and d = made TSys.pipe
  and m = made TSys.box
  and l = if plain kind then None else made TSys.box in
  let closed e = match e with Some (r, w) -> TSys.close r; TSys.close w
    | None -> () in
  match k, p, d, m with
  | Some (kr, kw), Some (pr, pw), Some (dr, dw), Some (mr, mw)
    when plain kind || l <> None -> (
      match (try Some (TSys.fork caps) with Failure _ -> None) with
      | None -> List.iter closed [ k; p; d; m; l ]
      | Some None ->
          (* the program: the window's ends its 0 to 4, the others
           * (ours, the other windows') TinyLibSystem's, closed by exec.
           * The control's ends are 5 and 6 (main), so its writing end
           * is copied to 5 before 6 is the list's, which no 5 can be *)
          TSys.dup2 kr (TSys.fd_stdin caps);
          TSys.dup2 pw (TSys.fd_stdout caps);
          TSys.dup2 pw (TSys.fd_stderr caps);
          TSys.dup2 dw (TSys.fd_draw caps);
          TSys.dup2 mr (TSys.fd_mouse caps);
          (match !control, l with
           | Some (_, cw), Some (lr, _) -> TSys.dup2 cw 5; TSys.dup2 lr 6
           | _ -> ());
          let argv = if plain kind then [ "/bin/sh" ] else argv in
          (match argv with
           | prog :: _ -> ignore (TSys.exec caps (Fpath.v prog) argv [])
           | [] -> ());
          (* the child's end, out of our code: its status by
           * TinyLibSystem.main *)
          raise (Exit.ExitCode 1)
      | Some (Some pid) ->
          (* the program's ends are not ours *)
          List.iter TSys.close [ kr; pw; dw; mr ];
          let listing =
            match l with Some (lr, lw) -> TSys.close lr; lw | None -> -1 in
          let ends =
            { keys = kw; keys_open = true; prints = pr; draws = dr;
              mouse = mw; kind = kind; listing = listing;
              label = (if queued = "" then "sh" else queued) } in
          let page =
            { pending = ""; ids = []; picture = not (plain kind); col = 0;
              row = 0; line = ""; cursor = 0; queued = queued } in
          let wide, high =
            if plain kind then cells r else x1 - x0, y1 - y0 in
          let w =
            { image = fresh (); w = wide; h = high;
              x = (if plain kind then snap x0 else x0); y = y0;
              pid = pid; ends = ends; page = page } in
          send (D.d_image w.image (0, 0, w.w, w.h) 255);
          if plain kind then windows := w :: !windows
          else if popup kind then desks := w :: !desks
          else desks := !desks @ [ w ];
          refresh everything;
          announce ())
  | _ -> List.iter closed [ k; p; d; m; l ]

(* its ends closed, its shell ended, its images freed *)
let delete (caps : < Cap.kill; Cap.wait; .. >) w =
  List.iter TSys.close [ w.ends.prints; w.ends.draws; w.ends.mouse ];
  if w.ends.keys_open then TSys.close w.ends.keys;
  if w.ends.listing >= 0 then TSys.close w.ends.listing;
  ignore (TSys.kill caps w.pid);
  ignore (TSys.wait caps w.pid);
  List.iter (fun (_, mine) -> send (D.d_free mine); release mine) w.page.ids;
  send (D.d_free w.image);
  release w.image;
  windows := List.filter (fun v -> v != w) !windows;
  desks := List.filter (fun v -> v != w) !desks;
  refresh everything;
  announce ()

(* a plain window brought to the front, where it has the keys *)
let to_front w =
  windows := w :: List.filter (fun v -> v != w) !windows;
  refresh everything;
  announce ()

(* a window given another rectangle of the screen: a new image, the old
 * one drawn in it and freed. A text that no longer fits keeps its last
 * lines; a picture keeps its top left, and its program draws the rest *)
let resize w r =
  let x0, y0, _, _ = r and wide, high = cells r and old = w.image in
  let up =
    if w.page.picture then 0 else max 0 (((w.page.row + 1) * 16) - high) in
  w.image <- fresh ();
  send (D.d_image w.image (0, 0, wide, high) 255);
  send (D.d_draw w.image old (-1) (0, 0, wide, high) (0, up));
  send (D.d_free old);
  release old;
  w.w <- wide; w.h <- high; w.x <- snap x0; w.y <- y0;
  w.page.row <- w.page.row - (up / 16);
  refresh everything;
  announce ()

(* A desktop's line on the control (create), the screen's rectangles
 * given by their corners:
 *     new x0 y0 x1 y1 [line]     a plain window, its shell then typing
 *                                line, as if a person had
 *     popup x0 y0 x1 y1 prog [arg ...]   a popup, prog run in it
 *     front pid                  that plain window to the front
 *     delete pid                 that plain window deleted
 * A line that is none of these is ignored. A plain window keeps out of
 * the panel's strip. *)
let order caps line =
  let words = List.filter (fun s -> s <> "") (String.split_on_char ' ' line) in
  let num s = try int_of_string s with Failure _ -> -1 in
  let by s = List.find_opt (fun w -> w.pid = num s) !windows in
  match words with
  | "new" :: x0 :: y0 :: x1 :: y1 :: typed ->
      let r = num x0, num y0, num x1, min (num y1) (room ()) in
      let wide, high = cells r in
      if wide >= 64 && high >= 32 then
        create caps r Plain [] (String.concat " " typed)
  | "popup" :: x0 :: y0 :: x1 :: y1 :: prog :: args ->
      let r = num x0, num y0, num x1, num y1 in
      if not (empty r) then create caps r Popup (prog :: args) ""
  | [ "front"; n ] -> (match by n with Some w -> to_front w | None -> ())
  | [ "delete"; n ] -> (match by n with Some w -> delete caps w | None -> ())
  | _ -> ()

(* the lines the control gave, the last one not whole yet kept *)
let ordered = ref ""
let orders caps s =
  let lines = String.split_on_char '\n' (!ordered ^ s) in
  let rec each l =
    match l with
    | [] -> ()
    | [ last ] -> ordered := last
    | line :: rest -> order caps line; each rest in
  each lines

(* a shell's queued line, typed once the shell has printed (its prompt) *)
let type_queued w =
  if w.page.queued <> "" then begin
    let line = w.page.queued in
    w.page.queued <- "";
    String.iter (key w) line;
    key w '\n'
  end

(*****************************************************************************)
(* The mouse *)
(*****************************************************************************)

(* the menu's items, from the top *)
type item =
  | Item_new
  | Item_resize
  | Item_move
  | Item_delete
  | Item_exit

(* what the mouse is doing: nothing; in the menu (its corner, the item
 * under the mouse, if any); an item chosen, the left button awaited; a
 * window pointed at to resize, the left button awaited again (rio's
 * Resize: point, then sweep); a rectangle swept, a new window's or
 * that window's (from the mouse to the corner that follows it; its
 * first corner, the last one drawn); a window dragged (the mouse in it,
 * its last place drawn) *)
type doing =
  | Idle
  | Menu of int * int * item option
  | Chosen of item
  | Pointed of window
  | Sweep of window option * (int * int) * int * int * int * int
  | Drag of window * int * int * int * int
  (* the menu's Exit chosen, the windows deleted: the loop's end *)
  | Ended

let doing = ref Idle
let buttons = ref 0

let items =
  [ Item_new, "New"; Item_resize, "Resize"; Item_move, "Move";
    Item_delete, "Delete"; Item_exit, "Exit" ]
let menu_box mx my = mx - 1, my - 1, mx + 65, my + 81

(* the menu at (mx, my), the item chosen lit *)
let menu mx my (chosen : item option) =
  fill screen black (menu_box mx my);
  List.iteri (fun i (item, name) ->
    let lit = chosen = Some item in
    fill screen (if lit then blue else white)
      (mx, my + (16 * i), mx + 64, my + (16 * i) + 16);
    send
      (D.d_text screen (if lit then white else black)
         (mx + 4, my + (16 * i)) name)) items

(* a rectangle's four sides, two pixels thick: drawn in red, or what is
 * under them again *)
let outline r = sides r 2 (fill screen red)
let erase r = sides r 2 refresh

let corners xa ya xb yb = min xa xb, min ya yb, max xa xb, max ya yb
let rec over x y l =
  match l with
  | [] -> None
  | w :: rest -> if inside (outer w) x y then Some w else over x y rest
let word v = D.i16 v ^ D.i16 (v asr 16)

(* a window's mouse, the screen's at (x, y) with the buttons b: where it
 * is in the window, and after it the window's size, which each one
 * says: its box keeps the last one only, and a program that reads any
 * knows the size it has now *)
let tell w x y b =
  put w.ends.mouse
    (word (x - w.x - edge w) ^ word (y - w.y - edge w) ^ word b
     ^ D.i16 w.w ^ D.i16 w.h)

let finish caps =
  List.iter (delete caps) (!desks @ !windows); flush caps; doing := Ended

(* the mouse at (x, y), its buttons b (1 left, 4 right) *)
let mouse caps x y b =
  (match !doing, over x y !windows with
   | Idle, Some w when current w && inside (inner w) x y ->
       show_cursor w.page.cursor
   | _ -> show_cursor 0);
  let left = b land 1 <> 0 && !buttons land 1 = 0
  and right = b land 4 <> 0 && !buttons land 4 = 0 in
  buttons := b;
  match !doing with
  | Idle -> (
      (* a popup has the mouse wherever it is; the panel where it is *)
      match !desks, over x y !desks with
      | p :: _, _ when popup p.ends.kind -> tell p x y b
      | _, Some d -> tell d x y b
      | _ ->
      match over x y !windows with
      | Some w when current w && w.page.picture && inside (inner w) x y ->
          tell w x y b
      (* a window's border is a handle, as rio's: the right button
       * moves the window, the left one its nearest corner, the opposite
       * one staying where it is *)
      | Some w when right && not (inside (inner w) x y) ->
          doing := Drag (w, x - w.x, y - w.y, w.x, w.y)
      | Some w when left && not (inside (inner w) x y) ->
          let x0, y0, x1, y1 = outer w in
          let cx, ax = if 2 * x < x0 + x1 then x0, x1 else x1, x0
          and cy, ay = if 2 * y < y0 + y1 then y0, y1 else y1, y0 in
          doing := Sweep (Some w, (cx - x, cy - y), ax, ay, cx, cy)
      | _ when right -> doing := Menu (x, y, None); menu x y None
      | Some w when left && not (current w) -> to_front w
      | _ -> ())
  | Menu (mx, my, was) ->
      let item =
        if inside (mx, my, mx + 64, my + 80) x y then
          Option.map fst (List.nth_opt items ((y - my) / 16))
        else None in
      if b land 4 <> 0 then
        (if item <> was then (doing := Menu (mx, my, item); menu mx my item))
      else begin
        refresh (menu_box mx my);
        match item with
        | Some Item_exit -> finish caps
        | Some item -> doing := Chosen item
        | None -> doing := Idle
      end
  | Chosen item ->
      if right then doing := Idle
      else if left then begin
        match item, over x y !windows with
        | Item_new, _ -> doing := Sweep (None, (0, 0), x, y, x, y)
        | Item_resize, Some w -> doing := Pointed w
        | Item_move, Some w -> doing := Drag (w, x - w.x, y - w.y, w.x, w.y)
        | Item_delete, Some w -> doing := Idle; delete caps w
        | _ -> doing := Idle
      end
  | Pointed w ->
      if right then doing := Idle
      else if left then doing := Sweep (Some w, (0, 0), x, y, x, y)
  | Sweep (of_w, grip, sx, sy, lx, ly) ->
      let x = x + fst grip and y = y + snd grip in
      erase (corners sx sy lx ly);
      if b land 1 <> 0 then
        (doing := Sweep (of_w, grip, sx, sy, x, y);
         outline (corners sx sy x y))
      else begin
        doing := Idle;
        let x0, y0, x1, y1 = corners sx sy x y in
        if x1 - x0 >= 64 && y1 - y0 >= 48 then
          match of_w with
          | None -> create caps (x0, y0, x1, min y1 (room ())) Plain [] ""
          | Some w ->
              (* (its shell may have ended meanwhile; a picture's program
               * is told at once, by a mouse with no button) *)
              if List.memq w !windows then begin
                resize w (x0, y0, x1, y1);
                if w.page.picture then tell w x y 0
              end
      end
  | Drag (w, gx, gy, lx, ly) ->
      let size = w.w + (2 * border), w.h + (2 * border) in
      erase (lx, ly, lx + fst size, ly + snd size);
      if b <> 0 then
        (doing := Drag (w, gx, gy, x - gx, y - gy);
         outline (x - gx, y - gy, x - gx + fst size, y - gy + snd size))
      else
        (doing := Idle; w.x <- snap (x - gx); w.y <- y - gy;
         refresh everything; announce ())
  | Ended -> ()

(*****************************************************************************)
(* The loop *)
(*****************************************************************************)

(* whatever can be read first: the mouse (a word each: x, y, the
 * buttons), the keys, what a window's programs draw or print (the
 * kernel gives the first ready of those asked about: what a program
 * drew before it ended is drawn before the shell's prompt after it,
 * which would be drawn over and the window left a picture). The end
 * of the keys is ours, as the mouse's and the menu's Exit; the end of a
 * window's pipes (its shell and its programs gone) is the window's. Our
 * end is the loop's return. The kernel asked about 31 descriptors at
 * most: the windows past the 14th not read until one in front of them
 * ends *)
let rec loop caps =
  flush caps;
  let rec theirs n ws =
    match ws with
    | w :: rest when n < 31 -> w.ends.draws :: w.ends.prints :: theirs (n + 2) rest
    | _ -> [] in
  let mouse_fd = TSys.fd_mouse caps in
  let keys_fd = TSys.fd_stdin caps in
  let control_fd = match !control with Some (r, _) -> r | None -> -1 in
  let fds =
    mouse_fd :: keys_fd
    :: (if control_fd >= 0 then [ control_fd ] else [])
    @ theirs 3 (!desks @ !windows) in
  let more =
    match TSys.ready fds None with
    | None -> true
    | Some fd when fd = mouse_fd ->
      let s = TSys.read fd 12 in
      if String.length s < 12 then false
      else begin
        mouse caps (D.int16 s 0) (D.int16 s 4) (D.int16 s 8);
        match !doing with Ended -> false | _ -> true
      end
    | Some fd when fd = keys_fd ->
      let s = TSys.read fd 256 in
      if s = "" then false
      else begin
        for i = 0 to String.length s - 1 do
          match !windows with w :: _ -> key w s.[i] | [] -> ()
        done;
        true
      end
    | Some fd when fd = control_fd -> orders caps (TSys.read fd 512); true
    | Some fd ->
      List.iter (fun w ->
        if fd = w.ends.prints || fd = w.ends.draws then begin
          let s = TSys.read fd 512 in
          if s = "" then delete caps w
          else if fd = w.ends.prints then (print w s; type_queued w)
          else forward w s
        end) (!desks @ !windows);
      true in
  if more then loop caps

(*****************************************************************************)
(* The main *)
(*****************************************************************************)

let main (caps : < Cap.pipe; Cap.forkew; Cap.kill; .. >) (argv : string array) =
  send
    (D.d_colour grey 0xaa ^ D.d_colour white 255 ^ D.d_colour black 0
     ^ D.d_colour blue 0x36 ^ D.d_colour pale 0x99 ^ D.d_colour red 0xf0);
  control := (try Some (TSys.pipe caps) with Failure _ -> None);
  (* windows -panel prog [arg ...]: prog in a panel along the bottom *)
  (match Array.to_list argv with
   | _ :: "-panel" :: prog :: args ->
       panel_h := 24;
       create caps (0, room (), D.screen_w, D.screen_h) Panel (prog :: args) ""
   | _ -> ());
  refresh everything;
  loop caps;
  Exit.OK
