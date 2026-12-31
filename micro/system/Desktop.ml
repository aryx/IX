(*s: micro/system/Desktop.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The desktop, which is the system's loop, as Oberon's: the screen made
 * of the Launcher and the Log panes, then each event of the keys and
 * the mouse handled, and the screen drawn again, until the input ends.
 * The mouse's middle button is Oberon's, the left and the right are
 * today's:
 *
 *     left      the caret there, and the keys typed go there; held, a
 *               selection from there to where it is let go, which the
 *               keys typed replace
 *     middle    the phrase there run by the toplevel, its value in the
 *               log: the selection if the click is in it, else the
 *               text between the nearest '\n' or '|' (a toolbar's
 *               commands are set off by '|', and so are the Launcher's
 *               columns)
 *     right     a menu, held as rio's: on a text, Run, Cut, Copy,
 *               Paste and Undo, the caret moved there first when the
 *               click is not in the selection; elsewhere, the system's
 *               menu (the panes to open). Its first item is under the
 *               mouse, so a click let go at once runs it.
 *
 * Run is the middle button's, for a trackpad, where it is awkward.
 * Undo takes back the last edit of the text: the keys typed since the
 * last click, or one Cut, Paste or command.
 *
 * On a Mac's trackpad, tiny-machine-window makes an Option-click the
 * middle button and a Command-click the right one, as plan9port does.
 *
 * The arrows up and down (a step of the wheel, in tiny-machine-window)
 * scroll the pane with the caret. An application's pane
 * (Panes.app) is given the keys when it has the focus, the left
 * button's clicks and drags, and a tick every twentieth of a second while
 * it is open. After an event, only the panes it touched are drawn
 * again, all of them when one was opened or closed: a whole screen
 * takes most of a second of the machine's.
 *
 * Its initialization runs the loop: it is the last module the boot
 * loads (its file init), and calls Cap.boot() itself, being the
 * loaded system's boot. The log is said on the console too, for the
 * tests.
 *)

(*****************************************************************************)
(* The screen, the texts and the focus *)
(*****************************************************************************)

(*s: constants [[Desktop]] capabilities, font, and screen *)
let caps : Cap.t = Cap.boot ()
let font : Font.t = Font.load caps.read "micro/fonts/plan9.hex"

let screen : Graphics.bitmap =
  Graphics.create (Screen.width caps.screen) (Screen.height caps.screen)
(*e: constants [[Desktop]] capabilities, font, and screen *)

(*s: constants [[Desktop]] texts of the system *)
(* The text of the log. *)
let log : Texts.t = Texts.create ""

(* The phrases to click at the start: Oberon's System.Tool. *)
let launcher : Texts.t =
  Texts.create
    (try Files.read caps.read "micro/system/Launcher.txt" with Not_found -> "")
(*e: constants [[Desktop]] texts of the system *)

(*s: variables [[Desktop]] focus *)
(* The view the keys go to, and its pane; the view where the left
 * button was pressed on the text, and where, the selection's start;
 * the text the keys typed in since the last click, which a mark of it
 * (Texts.mark) came before, so that an undo takes them back together. *)
let focus_ : (Panes.pane * TextView.t) option ref = ref None
let selecting_ : TextView.t option ref = ref None
let anchor_ : int ref = ref 0
let typing_ : Texts.t option ref = ref None

(* The element clicked last, in the focus's view: it takes the keys. *)
let keyed_ : UI.element option ref = ref None
(*e: variables [[Desktop]] focus *)

(*****************************************************************************)
(* The phrase under the mouse *)
(*****************************************************************************)

(*s: function [[Desktop.reference]] *)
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
  if not (z > a && a > 0 && Texts.get t (a - 1) = '['
          && z < n && Texts.get t z = ']')
  then None
  else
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
(*e: function [[Desktop.reference]] *)

(*s: function [[Desktop.phrase]] *)
(* The phrase at: the selection around it; the phrase of a reference,
 * [3]; the code around it, when it is code in a document, so that a
 * line of prose runs only its code; else what is between the
 * separators. *)
let phrase (v : TextView.t) (at : int) : string =
  let a, z = v.sel in
  if a < z && at >= a && at < z then Texts.sub v.text a z
  else
    match reference v.text at with
    | Some p -> p
    | None ->
        let t = v.text in
        let code = at < Texts.length t && Texts.style t at = Texts.Code in
        let stop (i : int) : bool =
          Texts.get t i = '\n' || (code && Texts.style t i <> Texts.Code)
          || ((not code) && Texts.get t i = '|')
        in
        let a, z = Texts.span t at stop in
        Texts.sub t a z
(*e: function [[Desktop.phrase]] *)

(*****************************************************************************)
(* The Launcher, the Log and the background's menu *)
(*****************************************************************************)

(*s: functions [[Desktop]] Launcher and Log *)
let log_pane_ : Panes.pane option ref = ref None
let open_launcher () : unit =
  ignore (Panes.open_text "Launcher" launcher Panes.Right)
let open_log () : unit =
  log_pane_ := Some (Panes.open_text "Log" log Panes.Right)
(*e: functions [[Desktop]] Launcher and Log *)

(*s: variables [[Desktop]] menu *)
(* The menus, as rio's: shown while the right button is held, the item
 * under the mouse selected, run when the button is let go. The system's
 * is where no pane is, so that closing every pane leaves a way back,
 * and its last item switches the look (Panes.dark); menu_ is the one
 * shown. *)
let system () : (string * (unit -> unit)) list =
  [ ("Launcher", open_launcher); ("Log", open_log);
    ("Shell", (fun () -> Shell.view caps.read));
    ("Help", (fun () -> Edit.view caps.read "micro/system/Help.md"));
    ("Notes", (fun () -> Edit.view caps.read "notes"));
    (if UI.look.dark then ("Light", (fun () -> Panes.dark false))
     else ("Dark", (fun () -> Panes.dark true))) ]

let popup : TextView.t = TextView.create (Texts.create "") TextView.Paper
let menu_ : (string * (unit -> unit)) list ref = ref []
let shown_ : bool ref = ref false
(*e: variables [[Desktop]] menu *)

(*s: function [[Desktop.show_menu]] *)
let show_menu (items : (string * (unit -> unit)) list) (x : int) (y : int)
    : unit =
  menu_ := items;
  Texts.replace popup.text
    (Texts.create (String.concat "\n" (List.map fst items)));
  (* the longest name, and its '\n', which has a cell too *)
  let wider (n : int) ((s, _) : string * (unit -> unit)) : int =
    max n (String.length s) in
  let longest = List.fold_left wider 0 items in
  let w = ((longest + 1) * Font.width) + 8
  and h = (List.length items * Font.height) + 8 in
  (* its first item under the mouse, as rio's: a click let go at once
   * runs it *)
  let x = min x (screen.width - w)
  and y = max 0 (min (y - 4 - (Font.height / 2)) (screen.height - h)) in
  popup.rect <- { left = x; top = y; right = x + w; bottom = y + h };
  popup.sel <- (0, 0);
  shown_ := true
(*e: function [[Desktop.show_menu]] *)

(*s: function [[Desktop.menu_moved]] *)
(* The item under the mouse selected; when the button is up, run. *)
let menu_moved (x : int) (y : int) (buttons : int) : unit =
  let r = popup.rect in
  popup.sel <-
    (if Graphics.inside r x y then
       Texts.line popup.text (TextView.locate popup x y)
     else (0, 0));
  if buttons land Input.right = 0 then begin
    shown_ := false;
    Panes.repaint ();
    let a, z = popup.sel in
    if a < z then List.assoc (Texts.sub popup.text a z) !menu_ ()
  end
(*e: function [[Desktop.menu_moved]] *)

(*****************************************************************************)
(* What to draw again *)
(*****************************************************************************)

(*s: functions [[Desktop]] touched panes *)
(* The panes to draw again after the event. *)
let touched_ : Panes.pane list ref = ref []
let touch (p : Panes.pane) : unit = touched_ := p :: !touched_

(* The event ev to e, an application or an element of p: p drawn again
 * when e asks. *)
let tell (p : Panes.pane) (e : UI.element) (ev : UI.event) : unit =
  if e.update ev then touch p
(*e: functions [[Desktop]] touched panes *)

(*s: constant [[Desktop.flipped_]] *)
(* Whether a caret was moved on the screen, with no pane to draw. *)
let flipped_ : bool ref = ref false
(*e: constant [[Desktop.flipped_]] *)

(*s: function [[Desktop.move_caret]] *)
(* [move_caret v i]: v's caret moved to i, -1 for none. opti: its bar
 * alone is drawn, not its pane, which makes an arrow or a click 20
 * times faster. A closed pane's view is no longer on the screen:
 * nothing to draw. A caret at i is also an empty selection there, and
 * the pane is drawn again when its view had a selection to take away. *)
let move_caret (v : TextView.t) (i : int) : unit =
  let shown = fst v.sel < snd v.sel in
  v.caret <- i;
  if i >= 0 then v.sel <- (i, i);
  match Panes.of_view v with
  | Some p when shown && i >= 0 -> touch p
  | Some _ ->
      TextView.hide_caret screen v;
      TextView.show_caret screen v;
      flipped_ := true
  | None -> ()
(*e: function [[Desktop.move_caret]] *)

(*****************************************************************************)
(* A phrase run *)
(*****************************************************************************)

(*s: function [[Desktop.give_keys]] *)
(* The keys to the view v of w, and to its element e if any. *)
let give_keys (w : Panes.pane) (v : TextView.t) (e : UI.element option)
    : unit =
  (match !focus_ with Some (_, g) -> move_caret g (-1) | None -> ());
  focus_ := Some (w, v);
  keyed_ := e
(*e: function [[Desktop.give_keys]] *)

(*s: function [[Desktop.opened]] *)
(* What a phrase or the menu opened takes the keys: an application's
 * pane, or a shell's, its caret at its end. *)
let opened (before : Panes.pane option) : bool =
  match Panes.current () with
  | Some w when (match before with Some b -> w != b | None -> true) -> (
      match (w.app, w.enter) with
      | None, None -> false
      | _ ->
          give_keys w w.body None;
          touch w;
          w.body.caret <- Texts.length w.body.text;
          w.body.sel <- (w.body.caret, w.body.caret);
          true)
  | _ -> false
(*e: function [[Desktop.opened]] *)

(*s: function [[Desktop.say]] *)
(* [logged s]: s at the end of the Log. *)
let logged (s : string) : unit =
  Texts.insert log (Texts.length log) (s ^ "\n");
  match !log_pane_ with
  | Some l -> TextView.reveal l.body (Texts.length log); touch l
  | None -> ()

(* [heard ()]: the lines the modules said (Command.say), in the Log. *)
let heard () : unit =
  let lines = List.rev !Command.said in
  Command.said := [];
  List.iter logged lines

(* [say s]: s at the end of the Log, after what was said before it, and
 * on the console. *)
let say (s : string) : unit =
  heard ();
  print_endline s;
  logged s
(*e: function [[Desktop.say]] *)

(*s: function [[Desktop.show]] *)
(* [show file v i]: the caret at i, in the pane of file, opened when no
 * pane shows it; in v when file is None. *)
let show (file : string option) (v : TextView.t) (i : int) : unit =
  let w =
    match file with
    | None -> v
    | Some f -> (
        match Panes.named f with
        | Some q -> q.body
        | None -> (Edit.opened caps.read f).body)
  in
  match Panes.of_view w with
  | Some p ->
      let i = min i (Texts.length w.text) in
      give_keys p w None;
      move_caret w i;
      if i < w.org then w.org <- fst (Texts.line w.text i);
      TextView.reveal w i;
      touch p
  | None -> ()
(*e: function [[Desktop.show]] *)

(*s: function [[Desktop.place_at]] *)
(* The place, a file and a line, of the word at in v, if it is one
 * (Ide.place): micro/ui/Panes.ml:42 in an error of the Log. *)
let place_at (v : TextView.t) (at : int) : (string * int) option =
  let a, z = v.sel in
  if a < z && at >= a && at < z then None
  else
    let stop (i : int) : bool =
      String.contains " \n\t|()\"," (Texts.get v.text i) in
    let a, z = Texts.span v.text at stop in
    if a < z then Ide.place (Texts.sub v.text a z) else None
(*e: function [[Desktop.place_at]] *)

(*s: function [[Desktop.run_phrase]] *)
(* [run_phrase p v at]: the phrase at in the view v of p run, in the
 * log. *)
let run_phrase (p : Panes.pane) (v : TextView.t) (at : int) : unit =
  let s = String.trim (phrase v at) in
  if s <> "" then begin
    Panes.set_current p;
    let sel = !TextView.selection in
    let count (g : TextView.t) : int = List.length (Texts.elements g.text) in
    let n = match sel with Some g -> count g | None -> 0 in
    (* the phrase, then what it says as it runs (Trace), then its value *)
    heard ();
    Texts.insert log (Texts.length log) (s ^ "\n");
    let result = Command.run s in
    (* what the phrase opened or put in a page takes the keys: a
     * pane, an element *)
    (if not (opened (Some p)) then
       match sel with
       | Some g when count g > n -> (
           match (Panes.of_view g, Texts.element g.text (fst g.sel)) with
           | Some w, Some e -> give_keys w g (Some e)
           | _ -> ())
       | _ -> ());
    heard ();
    print_endline result;
    Texts.insert log (Texts.length log) ("  " ^ result ^ "\n");
    match !log_pane_ with
    | Some l -> TextView.reveal l.body (Texts.length log)
    | None -> ()
  end
(*e: function [[Desktop.run_phrase]] *)

(*s: function [[Desktop.run]] *)
(* [run p v at]: what a click of the middle button does at at: the file
 * shown at its line when the word there is a place of a file on the
 * disk, else the phrase run. *)
let run (p : Panes.pane) (v : TextView.t) (at : int) : unit =
  match place_at v at with
  | Some (file, line) when Files.exists caps.read file ->
      let text =
        match Panes.named file with
        | Some q -> q.body.text.s
        | None -> Files.read caps.read file
      in
      show (Some file) v (Ide.line_start text line 0)
  | _ -> run_phrase p v at
(*e: function [[Desktop.run]] *)

(*****************************************************************************)
(* The keys *)
(*****************************************************************************)

(*s: function [[Desktop.arrow]] *)
(* Where the arrow a moves the caret at i: up and down to the same
 * column of the line before or after, or its end when shorter. *)
let arrow (t : Texts.t) (i : int) (a : Input.arrow) : int =
  let s, e = Texts.line t i in
  let column (l : int * int) : int = min (fst l + i - s) (snd l) in
  match a with
  | Input.Up -> if s > 0 then column (Texts.line t (s - 1)) else i
  | Input.Down ->
      if e < Texts.length t then column (Texts.line t (e + 1)) else i
  | Input.Left -> max 0 (i - 1)
  | Input.Right -> min (Texts.length t) (i + 1)
(*e: function [[Desktop.arrow]] *)

(*s: function [[Desktop.at_end]] *)
(* Whether the caret is at the end of a shell's text. *)
let at_end (p : Panes.pane) (v : TextView.t) : bool =
  v == p.body && v.caret = Texts.length v.text
  && p.enter <> None
(*e: function [[Desktop.at_end]] *)

(*s: function [[Desktop.enter]] *)
(* Return there: the last line given to the shell, its answer appended. *)
let enter (p : Panes.pane) (v : TextView.t) : unit =
  match p.enter with
  | Some answer ->
      let s, e = Texts.line v.text v.caret in
      Texts.insert v.text e (answer (Texts.sub v.text s e));
      v.caret <- Texts.length v.text;
      v.sel <- (v.caret, v.caret);
      TextView.reveal v v.caret
  | None -> ()
(*e: function [[Desktop.enter]] *)

(*s: function [[Desktop.typed]] *)
(* The key c to the focus: to its application or element, which take
 * every key, else to its text, where the arrows move the caret, or
 * scroll when there is none, and the other keys replace the selection
 * if any. *)
let typed (c : char) : unit =
  match !focus_ with
  | None -> ()
  (* a ^C that came too late, its command ended (Trap) *)
  | _ when c = '\003' -> ()
  | Some (p, v) -> (
      match (p.app, !keyed_, Input.arrow c) with
      | Some app, _, _ -> tell p app (UI.Key c)
      | None, Some e, _ -> tell p e (UI.Key c)
      | None, None, Some Input.Up when v.caret < 0 ->
          touch p; TextView.scroll v (-1)
      | None, None, Some Input.Down when v.caret < 0 ->
          touch p; TextView.scroll v 1
      | None, None, _ when v.caret < 0 -> touch p
      | None, None, Some a ->
          (* the pane drawn again only when it scrolled (move_caret) *)
          let org = v.org in
          typing_ := None;
          move_caret v (arrow v.text v.caret a);
          if v.caret < v.org then TextView.scroll v (-1)
          else TextView.reveal v v.caret;
          if v.org <> org then touch p
      | None, None, None when c = '\n' && at_end p v -> touch p; enter p v
      | None, None, None ->
          touch p;
          let back = c = '\008' || c = '\127' in
          if back || Char.code c < 128 then begin
            let begun =
              match !typing_ with Some t -> t == v.text | None -> false in
            if not begun then begin
              Texts.mark v.text;
              typing_ := Some v.text
            end;
            (* the selection, else the character before, rubbed out *)
            let a, z = v.sel in
            if a < z then begin
              Texts.delete v.text a z;
              v.caret <- a
            end
            else if back && v.caret > 0 then begin
              Texts.delete v.text (v.caret - 1) v.caret;
              v.caret <- v.caret - 1
            end;
            if not back then begin
              Texts.insert v.text v.caret (String.make 1 c);
              v.caret <- v.caret + 1
            end;
            v.sel <- (v.caret, v.caret)
          end)
(*e: function [[Desktop.typed]] *)

(*s: function [[Desktop.released]] *)
(* The key c let go, which only an application or an element wants. *)
let released (c : char) : unit =
  match !focus_ with
  | None -> ()
  | Some (p, _) -> (
      match (p.app, !keyed_) with
      | Some app, _ -> tell p app (UI.Release c)
      | None, Some e -> tell p e (UI.Release c)
      | None, None -> ())
(*e: function [[Desktop.released]] *)

(*****************************************************************************)
(* The mouse *)
(*****************************************************************************)

(*s: function [[Desktop.go_to]] *)
(* [go_to v at]: the caret where the name at at in v is defined
 * (Ide.definition). *)
let go_to (v : TextView.t) (at : int) : unit =
  match Ide.definition caps.read v at with
  | None -> say "no definition known"
  | Some (file, i) -> show (if file = "" then None else Some file) v i
(*e: function [[Desktop.go_to]] *)

(*s: function [[Desktop.inspect]] *)
(* [inspect v at]: the value of the global at at in v, now, as the
 * toplevel prints it, in the Log (Ide.global). *)
let inspect (v : TextView.t) (at : int) : unit =
  match Ide.global v at with
  | Some x -> say (x ^ "\n  " ^ Command.run x)
  | None -> say "no global there"
(*e: function [[Desktop.inspect]] *)

(*s: function [[Desktop.trace]] *)
(* [trace v at]: the calls of the function at at in v said in the Log,
 * or no longer (Trace.toggle). *)
let trace (v : TextView.t) (at : int) : unit =
  match Ide.global v at with
  | None -> say "no global there"
  | Some x -> (
      match (try Some (Trace.toggle x) with Not_found -> None) with
      | Some true -> say (x ^ " traced: its calls in the Log")
      | Some false -> say (x ^ " no longer traced")
      | None -> say (x ^ ": not a function"))
(*e: function [[Desktop.trace]] *)

(*s: function [[Desktop.uses]] *)
(* [uses v at]: the lines where the name at at in v is used, in the
 * Log, each a place that the middle button opens (Ide.uses). *)
let uses (v : TextView.t) (at : int) : unit =
  match Ide.uses v at with
  | [] -> say "no name there"
  | l -> say (String.concat "\n" l)
(*e: function [[Desktop.uses]] *)

(*s: function [[Desktop.word_at]] *)
(* The word to look for at at in v, and where it ends: the selection
 * when at is in it, else the name there. *)
let word_at (v : TextView.t) (at : int) : string * int =
  let a, z = v.sel in
  if a < z && at >= a && at <= z then (Texts.sub v.text a z, z)
  else
    let name (i : int) : bool =
      let c = Texts.get v.text i in
      c = '_' || c = '.' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
      || (c >= '0' && c <= '9') in
    let a, z = Texts.span v.text at (fun (i : int) -> not (name i)) in
    (Texts.sub v.text a z, z)
(*e: function [[Desktop.word_at]] *)

(*s: functions [[Desktop]] look and grep *)
(* [look v at]: the word at at selected where it is next in v, after
 * it (Edit.find), as acme's Look; again for the one after. *)
let look (v : TextView.t) (at : int) : unit =
  let w, z = word_at v at in
  match Edit.find v.text w z with
  | Some i when w <> "" ->
      show None v i;
      v.sel <- (i, i + String.length w);
      TextView.selection := Some v
  | _ -> say (w ^ ": not found")

(* [grep v at]: the lines of the disk's files where the word at at is,
 * in the Log as places (Edit.grep), as acme's or Emacs's grep. *)
let grep (v : TextView.t) (at : int) : unit =
  let w, _ = word_at v at in
  match if w = "" then [] else Edit.grep caps.read w with
  | [] -> say (w ^ ": in no file")
  | l -> say (String.concat "\n" l)
(*e: functions [[Desktop]] look and grep *)

(*s: function [[Desktop.edit_menu]] *)
(* The right button's menu on the text of v, in p, at at. Run is first,
 * under the mouse, so that a right click runs the phrase as the middle
 * button does, for a mouse that has none. A module has five more items,
 * the type, the value, the definition and the uses of the name clicked
 * (Ide), and the trace of its calls (Trace). Last, the word looked for,
 * next in the text or on the whole disk. *)
let edit_menu (p : Panes.pane) (v : TextView.t) (at : int)
    : (string * (unit -> unit)) list =
  let edit (f : TextView.t -> unit) () : unit = typing_ := None; f v in
  [ ("Run", (fun () -> run p v at)); ("Cut", edit Edit.cut);
    ("Copy", edit Edit.copy); ("Paste", edit Edit.paste);
    ("Undo", edit Edit.undo) ]
  @ (match v.syntax with
     | Some _ ->
         [ ("Type", (fun () -> say (Ide.type_of v at)));
           ("Value", (fun () -> inspect v at));
           ("Definition", (fun () -> go_to v at));
           ("Uses", (fun () -> uses v at));
           ("Trace", (fun () -> trace v at)) ]
     | None -> [])
  @ [ ("Look", (fun () -> look v at)); ("Grep", (fun () -> grep v at)) ]
(*e: function [[Desktop.edit_menu]] *)

(*s: function [[Desktop.clicked]] *)
(* The mouse at x y with its buttons, before the ones of the event
 * before. opti: TextView.locate, a layout of the view, is called only by
 * the cases that want it, not at each move of the mouse. *)
let clicked (x : int) (y : int) (buttons : int) (before : int) : unit =
  let pressed (k : int) : bool = buttons land k <> 0 && before land k = 0 in
  match Panes.at x y with
  (*s: [[Desktop.clicked()]] cases, menu and wheel *)
  | _ when !shown_ ->
      let before = Panes.current () in
      menu_moved x y buttons;
      ignore (opened before)
  | None -> if pressed Input.right then show_menu (system ()) x y
  | Some (p, v) when pressed Input.wheel_up || pressed Input.wheel_down ->
      (* as Plan 9's buttons 8 and 16, by as many lines as the event has
       * steps *)
      let n = 1 + (buttons lsr 5) in
      TextView.scroll v (if pressed Input.wheel_up then -n else n);
      touch p
  (*e: [[Desktop.clicked()]] cases, menu and wheel *)
  (*s: [[Desktop.clicked()]] cases, left button *)
  | Some (p, v) when pressed Input.left -> (
      Panes.set_current p;
      typing_ := None;
      selecting_ := None;
      match p.app with
      | Some app when v == p.body ->
          give_keys p v None; tell p app (UI.Press (v.rect, x, y))
      | _ -> (
          match TextView.hit v x y with
          | Some (e, r) ->
              give_keys p v (Some e); tell p e (UI.Press (r, x, y))
          | None ->
              let i = TextView.locate v x y in
              give_keys p v None;
              move_caret v i;
              TextView.selection := Some v;
              selecting_ := Some v;
              anchor_ := i))
  (*e: [[Desktop.clicked()]] cases, left button *)
  (*s: [[Desktop.clicked()]] cases, middle button *)
  | Some (p, v) when pressed Input.middle -> (
      run p v (TextView.locate v x y);
      touch p;
      (* the command may have changed the last selection's text *)
      (match !TextView.selection with
       | Some g -> (
           match Panes.of_view g with Some w -> touch w | None -> ())
       | None -> ());
      match !log_pane_ with Some l -> touch l | None -> ())
  (*e: [[Desktop.clicked()]] cases, middle button *)
  (*s: [[Desktop.clicked()]] cases, menu of the right button *)
  | Some (p, v) when pressed Input.right -> (
      typing_ := None;
      match p.app with
      | Some _ when v == p.body -> show_menu (system ()) x y
      | _ ->
          (* the menu acts where the click is, unless it is in the
           * selection *)
          let i = TextView.locate v x y in
          let a, z = v.sel in
          if not (a < z && i >= a && i < z) then begin
            give_keys p v None;
            move_caret v i
          end;
          TextView.selection := Some v;
          show_menu (edit_menu p v i) x y)
  (*e: [[Desktop.clicked()]] cases, menu of the right button *)
  (*s: [[Desktop.clicked()]] cases, selection and drag *)
  | Some (p, v) when buttons land Input.left <> 0 -> (
      match (!selecting_, p.app) with
      | Some w, _ ->
          (* a selection, in the view where the left button was pressed *)
          if w == v then begin
            let i = TextView.locate v x y in
            let sel = (min !anchor_ i, max !anchor_ i) in
            if sel <> v.sel then touch p;
            v.sel <- sel;
            v.caret <- i
          end
      | None, Some app when v == p.body ->
          tell p app (UI.Drag (v.rect, x, y))
      | None, _ -> (
          match TextView.hit v x y with
          | Some (e, r) -> tell p e (UI.Drag (r, x, y))
          | None -> ()))
  | Some _ -> ()
  (*e: [[Desktop.clicked()]] cases, selection and drag *)
(*e: function [[Desktop.clicked]] *)

(*****************************************************************************)
(* The loop *)
(*****************************************************************************)

(*s: function [[Desktop.redraw]] *)
(* The screen drawn again and shown, when the event changed it. *)
let redraw () : unit =
  let t = !touched_ in
  touched_ := [];
  if !flipped_ || t <> [] || Panes.moved () || !shown_ then begin
    flipped_ := false;
    Panes.draw screen font t;
    if !shown_ then begin
      TextView.forget popup;
      TextView.draw screen font popup;
      Graphics.draw screen (Graphics.whole screen) (Color Graphics.black)
        (Frame popup.rect)
    end;
    Screen.show caps.screen screen.pixels
  end
(*e: function [[Desktop.redraw]] *)

(*s: function [[Desktop.ticked]] *)
(* A period passed: the applications and the elements told, and the
 * modules that stayed the same analysed (Ide). *)
let ticked () : unit =
  Panes.live () |> List.iter (fun (p : Panes.pane) ->
    (match p.app with Some app -> tell p app UI.Tick | None -> ());
    Texts.elements p.body.text |> List.iter (fun e -> tell p e UI.Tick)
  );
  Ide.tick () |> List.iter (fun (v : TextView.t) ->
    match Panes.of_view v with Some p -> touch p | None -> ()
  )
(*e: function [[Desktop.ticked]] *)

(*s: constant [[Desktop.period]] *)
(* The time between two ticks, in ms: 20 frames a second for a game. *)
let period : int = 50
(*e: constant [[Desktop.period]] *)

(*s: constant [[Desktop.rest]] *)
(* The time that a machine too slow for the ticks keeps for the events
 * between two of them, in ms (next). *)
let rest : int = 10
(*e: constant [[Desktop.rest]] *)

(*s: function [[Desktop.loop]] *)
(* [loop before due]: the events handled from now on, before the
 * mouse's buttons, and the next tick wanted when Clock.millis() is due.
 * The wait ends at due when a pane wants the time, or when another
 * thread may open one (Web.www); else it lasts as long as it takes.
 *
 * The ticks follow the clock, not the waits: a key held or the mouse
 * moved gives an event more often than a tick comes, so a wait of a
 * whole period after each event would never end, and the games would
 * stop meanwhile. The wait is a millisecond at least, so that a machine
 * too slow for the ticks still takes the events, and a period at most,
 * since a machine resumed from a file has a clock that starts again. *)
let rec loop (before : int) (due : int) : unit =
  let wait =
    match Panes.live () with
    | [] when Thread.count () = 1 && not (Ide.due ()) -> 0
    | _ -> max 1 (min period (due - Clock.millis caps.clock))
  in
  match Input.wait caps.input wait with
  | Input.End -> ()
  | Input.Timeout -> next before (min due (Clock.millis caps.clock))
  | Input.Key c -> typed c; next before due
  | Input.Release c -> released c; next before due
  | Input.Mouse (x, y, buttons) ->
      clicked x y buttons before;
      next buttons due
(*e: function [[Desktop.loop]] *)

(*s: function [[Desktop.next]] *)
(* After an event: a tick if it is due, and the screen drawn once for
 * both. The next tick is counted from when this one was due, so that
 * the games are not slowed by the drawing, by a tick late behind a key,
 * nor by a wait that ends late (in a page, at a frame's start only); a
 * tick missed by more than a period is not made up for.
 * When a tick and its drawing take more than a period, the next tick
 * comes after a rest, so that the events that came meanwhile are taken
 * before it. *)
and next (before : int) (due : int) : unit =
  let now = Clock.millis caps.clock in
  let late = now >= due in
  if late then ticked ();
  heard ();
  redraw ();
  let rested = Clock.millis caps.clock + rest in
  loop before (if late then max rested (due + period) else due)
(*e: function [[Desktop.next]] *)

(*s: toplevel [[Desktop._1]] *)
let () =
  Trap.start ();
  Panes.init screen.width screen.height;
  open_launcher ();
  open_log ();
  redraw ();
  loop 0 (Clock.millis caps.clock + period)
(*e: toplevel [[Desktop._1]] *)
(*e: micro/system/Desktop.ml *)
