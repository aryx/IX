(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See System.mli
 *)

let caps : Cap.t = Cap.boot ()
let font : Font.t = Font.load caps.disk "micro/fonts/plan9.hex"

let screen : Graphics.bitmap =
  Graphics.create (Screen.width caps.screen) (Screen.height caps.screen)

let log : Texts.t = Texts.create ""

(* The frame the keys go to, and where the right button was pressed. *)
let focus : Frames.t option ref = ref None
let anchor : int ref = ref 0

let rec trim_left (s : string) : string =
  if s <> "" && (s.[0] = ' ' || s.[0] = '\n') then
    trim_left (String.sub s 1 (String.length s - 1))
  else s

let rec trim (s : string) : string =
  let n = String.length s in
  if n > 0 && (s.[n - 1] = ' ' || s.[n - 1] = '\n') then
    trim (String.sub s 0 (n - 1))
  else trim_left s

(* The phrase at: the selection around it, or between the separators. *)
let phrase (f : Frames.t) (at : int) : string =
  let a, z = f.sel in
  if a < z && at >= a && at < z then Texts.sub f.text a z
  else begin
    let t = f.text in
    let stop (i : int) : bool =
      Texts.get t i = '\n' || Texts.get t i = '|'
    in
    let rec back (i : int) : int =
      if i > 0 && not (stop (i - 1)) then back (i - 1) else i
    in
    let rec forth (i : int) : int =
      if i < Texts.length t && not (stop i) then forth (i + 1) else i
    in
    Texts.sub t (back at) (forth at)
  end

let log_viewer : Viewers.viewer option ref = ref None

let run (v : Viewers.viewer) (f : Frames.t) (at : int) : unit =
  let p = trim (phrase f at) in
  if p <> "" then begin
    Viewers.set_current v;
    let result = Command.run p in
    print_endline result;
    Texts.insert log (Texts.length log) (p ^ "\n  " ^ result ^ "\n");
    match !log_viewer with
    | Some l -> Frames.reveal l.body (Texts.length log)
    | None -> ()
  end

let typed (c : char) : unit =
  match !focus with
  | None -> ()
  | Some f ->
      if f.caret >= 0 then
        if Char.code c = 8 || Char.code c = 127 then begin
          if f.caret > 0 then begin
            Texts.delete f.text (f.caret - 1) f.caret;
            f.caret <- f.caret - 1
          end
        end
        else begin
          Texts.insert f.text f.caret (String.make 1 c);
          f.caret <- f.caret + 1
        end

let clicked (x : int) (y : int) (buttons : int) (before : int) : unit =
  match Viewers.at x y with
  | None -> ()
  | Some (v, f) ->
      let i = Frames.locate f x y in
      let pressed (k : int) : bool =
        buttons land k <> 0 && before land k = 0
      in
      if pressed 1 then begin
        (match !focus with Some g -> g.caret <- -1 | None -> ());
        focus := Some f;
        Viewers.set_current v;
        f.caret <- i;
        f.sel <- (0, 0)
      end
      else if pressed 2 then run v f i
      else if pressed 4 then begin
        anchor := i;
        f.sel <- (i, i)
      end
      else if buttons land 4 <> 0 then f.sel <- (min !anchor i, max !anchor i)

let rec loop (before : int) : unit =
  let redraw () : unit =
    Viewers.draw screen font;
    Screen.show caps.screen screen.pixels
  in
  match Input.wait caps.input 0 with
  | Input.End -> ()
  | Input.Timeout -> loop before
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
  let tool =
    try Files.read caps.disk "micro/ui/Tool.txt" with Not_found -> ""
  in
  ignore (Viewers.open_ "Tool" (Texts.create tool) 1);
  log_viewer := Some (Viewers.open_ "Log" log 1);
  Viewers.draw screen font;
  Screen.show caps.screen screen.pixels;
  loop 0
