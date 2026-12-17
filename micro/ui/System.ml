(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The system's loop, Oberon's: the screen made of the Tool and the
 * Log viewers, then each event of the keys and the mouse handled, and
 * the screen drawn again, until the input ends. The mouse's buttons
 * are Oberon's:
 *
 *     left      the caret there, and the keys typed go there
 *     middle    the phrase there run by the toplevel, its value in the
 *               log: the selection if the click is in it, else the
 *               text between the nearest '\n' or '|' (a menu's
 *               commands are set off by '|')
 *     right     a selection, from where it is pressed to where it is
 *               let go
 *
 * On a Mac's trackpad, tiny-machine-window makes an Option-click the
 * middle button and a Command-click the right one, as plan9port does.
 *
 * The arrows up and down (a step of the wheel, in tiny-machine-window)
 * scroll the viewer with the caret. An application's viewer
 * (Viewers.handler) is given the keys when it has the focus, the left
 * button's clicks, and a tick every tenth of a second while it is
 * open. After an event, only the viewers it
 * touched are drawn again, all of them when one was opened or closed:
 * a whole screen takes most of a second of the machine's.
 *
 * Its initialization runs the loop: it is the last module the boot
 * loads (its file init), and calls Cap.boot() itself, being the
 * loaded system's boot. The log is said on the console too, for the
 * tests.
 *)

let caps : Cap.t = Cap.boot ()
let font : Font.t = Font.load caps.disk "micro/fonts/plan9.hex"

let screen : Graphics.bitmap =
  Graphics.create (Screen.width caps.screen) (Screen.height caps.screen)

(* The text of the log. *)
let log : Texts.t = Texts.create ""
let tool : Texts.t =
  Texts.create (try Files.read caps.disk "micro/ui/Tool.txt" with Not_found -> "")

(* The frame the keys go to, and its viewer; where the right button
 * was pressed. *)
let focus_ : (Viewers.viewer * Frames.t) option ref = ref None
let anchor_ : int ref = ref 0

(* The element clicked last, in the focus's frame: it takes the keys. *)
let keyed_ : Texts.element option ref = ref None

(* The reference at, [3], as a footnote's: the rest of the line that
 * starts with it, "[3] ", if the text has one. A web page's links are
 * such footnotes (Html), whose lines give the phrase that follows each.
 * Markdown's references, [3]: url, are the same idea. *)
let reference (t : Texts.t) (at : int) : string option =
  let n = Texts.length t in
  let digit (i : int) : bool =
    i >= 0 && i < n && Texts.get t i >= '0' && Texts.get t i <= '9' in
  let rec back (i : int) : int = if digit (i - 1) then back (i - 1) else i in
  let rec forth (i : int) : int = if digit i then forth (i + 1) else i in
  let a = back (if at < n && Texts.get t at = '[' then at + 1 else at) in
  let z = forth a in
  if z > a && a > 0 && Texts.get t (a - 1) = '[' && z < n && Texts.get t z = ']'
  then begin
    let s = Texts.sub t 0 n in
    let mark = String.sub s (a - 1) (z - a + 2) ^ " " in
    let m = String.length mark in
    let rec starts (i : int) (k : int) : bool =
      k = m || (i + k < n && s.[i + k] = mark.[k] && starts i (k + 1)) in
    let line_end (i : int) : int =
      try String.index_from s i '\n' with Not_found -> n in
    (* the lines from the one at i, until one starts with mark *)
    let rec find (i : int) : string option =
      if i >= n then None
      else if starts i 0 then Some (String.sub s (i + m) (line_end i - i - m))
      else find (line_end i + 1)
    in
    find 0
  end
  else None

(* The phrase at: the selection around it; the phrase of a reference,
 * [3]; the code around it, when it is code in a document, so that a
 * line of prose runs only its code; else what is between the
 * separators. *)
let phrase (f : Frames.t) (at : int) : string =
  let a, z = f.sel in
  if a < z && at >= a && at < z then Texts.sub f.text a z
  else
    match reference f.text at with
    | Some p -> p
    | None ->
        let t = f.text in
        let code = at < Texts.length t && Texts.look t at = Texts.Code in
        let stop (i : int) : bool =
          Texts.get t i = '\n' || (code && Texts.look t i <> Texts.Code)
          || ((not code) && Texts.get t i = '|')
        in
        let rec back (i : int) : int =
          if i > 0 && not (stop (i - 1)) then back (i - 1) else i
        in
        let rec forth (i : int) : int =
          if i < Texts.length t && not (stop i) then forth (i + 1) else i
        in
        Texts.sub t (back at) (forth at)

let log_viewer_ : Viewers.viewer option ref = ref None
let open_tool () : unit = ignore (Viewers.open_text "Tool" tool 1)
let open_log () : unit = log_viewer_ := Some (Viewers.open_text "Log" log 1)

(* The background's menu, as rio's: shown while the right button is held
 * where no viewer is, the item under the mouse selected, run when the
 * button is let go. So that closing every viewer leaves a way back. *)
let items : (string * (unit -> unit)) list =
  [ ("Tool", open_tool); ("Log", open_log);
    ("Shell", (fun () -> Shell.view caps));
    ("Help", (fun () -> Edit.view caps "micro/ui/Help.md"));
    ("Notes", (fun () -> Edit.view caps "notes")) ]

let popup : Frames.t =
  Frames.create (Texts.create (String.concat "\n" (List.map fst items)))
    (Graphics.rgb 255 255 234)

let shown_ : bool ref = ref false

let show_menu (x : int) (y : int) : unit =
  let w = (6 * Font.width) + 8 and h = (List.length items * Font.height) + 8 in
  let x = min x (screen.width - w) and y = min y (screen.height - h) in
  popup.rect <- { left = x; top = y; right = x + w; bottom = y + h };
  popup.sel <- (0, 0);
  shown_ := true

(* the item under the mouse selected; when the button is up, run *)
let menu_moved (x : int) (y : int) (buttons : int) : unit =
  let r = popup.rect in
  popup.sel <-
    (if Graphics.inside r x y then
       Texts.line popup.text (Frames.locate popup x y)
     else (0, 0));
  if buttons land 4 = 0 then begin
    shown_ := false;
    Viewers.repaint ();
    let a, z = popup.sel in
    if a < z then List.assoc (Texts.sub popup.text a z) items ()
  end

(* The viewers to draw again after the event. *)
let touched_ : Viewers.viewer list ref = ref []
let touch (v : Viewers.viewer) : unit = touched_ := v :: !touched_

(* Whether a caret was moved on the screen, with no viewer to draw. *)
let flipped_ : bool ref = ref false

(* f's caret moved to i, -1 for none. opti: its bar alone is drawn, not
 * its viewer, which makes an arrow or a click 20 times faster. A closed
 * viewer's frame is no longer on the screen: nothing to draw. *)
let move_caret (f : Frames.t) (i : int) : unit =
  f.caret <- i;
  match Viewers.of_frame f with
  | Some _ ->
      Frames.hide_caret screen f;
      Frames.show_caret screen f;
      flipped_ := true
  | None -> ()

(* The keys to the frame f of w, and to its element e if any. *)
let give_keys (w : Viewers.viewer) (f : Frames.t) (e : Texts.element option)
    : unit =
  (match !focus_ with Some (_, g) -> move_caret g (-1) | None -> ());
  focus_ := Some (w, f);
  keyed_ := e;
  touch w

(* What a phrase or the menu opened takes the keys: an application's
 * viewer, or a shell's, its caret at its end. *)
let opened (before : Viewers.viewer option) : bool =
  match Viewers.current () with
  | Some w when (match before with Some b -> w != b | None -> true) -> (
      match (w.handler, w.enter) with
      | None, None -> false
      | _ ->
          give_keys w w.body None;
          w.body.caret <- Texts.length w.body.text;
          true)
  | _ -> false

(* run v f at: the phrase at in the frame f of v run, in the log. *)
let run (v : Viewers.viewer) (f : Frames.t) (at : int) : unit =
  let p = String.trim (phrase f at) in
  if p <> "" then begin
    Viewers.set_current v;
    let sel = !Frames.selection in
    let count (g : Frames.t) : int = List.length (Texts.elements g.text) in
    let n = match sel with Some g -> count g | None -> 0 in
    let result = Command.run p in
    (* what the phrase opened or put in a page takes the keys: a
     * viewer, an element *)
    (if not (opened (Some v)) then
       match sel with
       | Some g when count g > n -> (
           match (Viewers.of_frame g, Texts.element g.text (fst g.sel)) with
           | Some w, Some e -> give_keys w g (Some e)
           | _ -> ())
       | _ -> ());
    print_endline result;
    Texts.insert log (Texts.length log) (p ^ "\n  " ^ result ^ "\n");
    match !log_viewer_ with
    | Some l -> Frames.reveal l.body (Texts.length log)
    | None -> ()
  end

(* Where the arrow k (128 to 131: up, down, left, right) moves the
 * caret at i: up and down to the same column of the line before or
 * after, or its end when shorter. *)
let arrow (t : Texts.t) (i : int) (k : int) : int =
  let s, e = Texts.line t i in
  let column (l : int * int) : int = min (fst l + i - s) (snd l) in
  if k = 128 then (if s > 0 then column (Texts.line t (s - 1)) else i)
  else if k = 129 then
    (if e < Texts.length t then column (Texts.line t (e + 1)) else i)
  else max 0 (min (Texts.length t) (i + (if k = 130 then -1 else 1)))

(* Whether the caret is at the end of a shell's text. *)
let at_end (v : Viewers.viewer) (f : Frames.t) : bool =
  f == v.body && f.caret = Texts.length f.text
  && (match v.enter with Some _ -> true | None -> false)

(* Return there: the last line given to the shell, its answer appended. *)
let enter (v : Viewers.viewer) (f : Frames.t) : unit =
  match v.enter with
  | Some answer ->
      let s, e = Texts.line f.text f.caret in
      Texts.insert f.text e (answer (Texts.sub f.text s e));
      f.caret <- Texts.length f.text;
      Frames.reveal f f.caret
  | None -> ()

let typed (c : char) : unit =
  match !focus_ with
  | None -> ()
  | Some (v, f) -> (
      let k = Char.code c in
      match (v.handler, !keyed_) with
      | None, None when k >= 128 && k <= 131 && f.caret >= 0 ->
          let org = f.org in
          move_caret f (arrow f.text f.caret k);
          if f.caret < f.org then Frames.scroll f (-1)
          else Frames.reveal f f.caret;
          if f.org <> org then touch v
      | Some h, _ -> touch v; h.on_key c
      | None, Some e -> touch v; e.on_key c
      | None, None when k = 10 && at_end v f -> touch v; enter v f
      | None, None ->
          touch v;
          (* up and down scroll where there is no caret *)
          if f.caret < 0 then begin
            if k = 128 || k = 129 then
              Frames.scroll f (if k = 128 then -1 else 1)
          end
          else
            if k = 8 || k = 127 then begin
              if f.caret > 0 then begin
                Texts.delete f.text (f.caret - 1) f.caret;
                f.caret <- f.caret - 1
              end
            end
            else if k < 128 then begin
              Texts.insert f.text f.caret (String.make 1 c);
              f.caret <- f.caret + 1
            end)

let clicked (x : int) (y : int) (buttons : int) (before : int) : unit =
  match Viewers.at x y with
  | _ when !shown_ ->
      let before = Viewers.current () in
      menu_moved x y buttons;
      ignore (opened before)
  | None -> if buttons land 4 <> 0 && before land 4 = 0 then show_menu x y
  | Some (v, f) ->
      (* opti: looked for only when a button wants it: a layout of the
       * frame, at each move of the mouse *)
      let here () : int = Frames.locate f x y in
      let pressed (k : int) : bool =
        buttons land k <> 0 && before land k = 0
      in
      (* the wheel (as Plan 9's buttons 8 and 16), by as many lines as
       * the event has steps (Input.event) *)
      if pressed 8 || pressed 16 then begin
        let n = 1 + (buttons lsr 5) in
        Frames.scroll f (if pressed 8 then -n else n);
        touch v
      end
      else if pressed 1 then begin
        (match !focus_ with
         | Some (_, g) -> move_caret g (-1)
         | None -> ());
        focus_ := Some (v, f);
        Viewers.set_current v;
        match v.handler with
        | Some h when f == v.body -> h.press f.rect x y; touch v
        | _ -> (
            keyed_ := None;
            match Frames.hit f x y with
            | Some (e, r) ->
                keyed_ := Some e;
                e.press r x y;
                touch v
            | None ->
                if fst f.sel < snd f.sel then touch v;
                f.sel <- (0, 0);
                move_caret f (here ()))
      end
      else if pressed 2 then begin
        run v f (here ());
        touch v;
        (* the command may have changed the last selection's text *)
        (match !Frames.selection with
         | Some g -> (
             match Viewers.of_frame g with Some w -> touch w | None -> ())
         | None -> ());
        match !log_viewer_ with Some l -> touch l | None -> ()
      end
      else if pressed 4 then begin
        let i = here () in
        anchor_ := i;
        Frames.selection := Some f;
        f.sel <- (i, i);
        touch v
      end
      else if buttons land 4 <> 0 then begin
        let i = here () in
        f.sel <- (min !anchor_ i, max !anchor_ i);
        touch v
      end

(* The screen drawn again and shown, when the event changed it. *)
let redraw () : unit =
  let t = !touched_ in
  touched_ := [];
  if !flipped_ || (match t with [] -> false | _ -> true) || Viewers.moved ()
     || !shown_
  then begin
    flipped_ := false;
    Viewers.draw screen font t;
    if !shown_ then begin
      Frames.forget popup;
      Frames.draw screen font popup;
      Graphics.draw screen (Graphics.whole screen) (Color Graphics.black)
        (Frame popup.rect)
    end;
    Screen.show caps.screen screen.pixels
  end

(* A tenth of a second passed: the applications and the elements told. *)
let ticked () : unit =
  List.iter
    (fun (v : Viewers.viewer) ->
      (match v.handler with Some h -> if h.on_tick () then touch v | None -> ());
      List.iter
        (fun (e : Texts.element) -> if e.on_tick () then touch v)
        (Texts.elements v.body.text))
    (Viewers.live ())

(* A tenth of a second at most when a viewer wants the time, or when
 * another thread may open one (Web.www); else as long as it takes. *)
let rec loop (before : int) : unit =
  let wait =
    match Viewers.live () with [] when Thread.count () = 1 -> 0 | _ -> 100
  in
  match Input.wait caps.input wait with
  | Input.End -> ()
  | Input.Timeout ->
      ticked ();
      redraw ();
      loop before
  | Input.Key c ->
      typed c;
      redraw ();
      loop before
  | Input.Mouse (x, y, buttons) ->
      clicked x y buttons before;
      redraw ();
      loop buttons

let () =
  Viewers.init screen.width screen.height;
  open_tool ();
  open_log ();
  redraw ();
  loop 0
