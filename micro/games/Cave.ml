(*s: micro/games/Cave.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A text adventure, after Colossal Cave Adventure (William Crowther,
 * 1976, https://en.wikipedia.org/wiki/Colossal_Cave_Adventure). Its cave
 * is the machine that it runs on: the player is a block of the heap
 * that nothing points to, and must be reached from the stack before the
 * collector comes (Heap).
 *
 *     Cave.view
 *
 * What the player does is a phrase, as everything in u-IX: Cave.north,
 * Cave.take "lamp". The story shows the phrases that are of use where
 * the player is, to click with the middle button, and a new command is
 * a new function here. The same can be typed as in 1976, north or take
 * lamp, then Return: the line is made the phrase (enter). So the game
 * has no parser and no drawing of its own but its map's: the toplevel
 * runs its commands and the pane of a shell shows its text.
 *
 * dropped:
 * t-IX has no such game. Against the original: the score, the dwarves
 * and the pirate, and its 140 rooms: here are 6.
 *)

(*****************************************************************************)
(* The cave *)
(*****************************************************************************)

(*s: type [[Cave.room]] *)
type room = {
  name : string;
  short : string;  (* on the map *)
  color : int;
  at : int * int;  (* its column and row on the map *)
  text : string;
  exits : (string * int) list;  (* a direction, and the room there *)
}
(*e: type [[Cave.room]] *)

(*s: constants [[Cave]] special rooms *)
let hall : int = 1
let disk : int = 4
let stack : int = 5
(*e: constants [[Cave]] special rooms *)

(*s: constant [[Cave.rooms]] *)
let rooms : room array =
  [
    { name = "The free plain"; short = "plain"; at = (1, 2);
      color = Graphics.rgb 160 224 128;
      text =
        "A flat plain, empty to the horizon: the free half of the heap. "
        ^ "Nothing was ever allocated here, but you. You are a block of "
        ^ "one field, and nobody points to you.";
      exits = [ ("north", 1); ("east", 2) ] };
    { name = "The hall of the devices"; short = "hall"; at = (1, 1);
      color = Graphics.rgb 224 192 128;
      text =
        "Cables as thick as trees come out of the ground. A light shines "
        ^ "in the east. In the west is a heavy door, on which is written "
        ^ "Disk_. A shaft goes down, and no light comes out of it.";
      exits = [ ("south", 0); ("east", 3); ("west", 4); ("down", 5) ] };
    { name = "The field of the dead"; short = "dead"; at = (2, 2);
      color = Graphics.rgb 192 192 192;
      text =
        "Blocks lie here in rows, as they were allocated. Pointers led "
        ^ "to them once. They still have their words, but nobody will "
        ^ "read them again.";
      exits = [ ("west", 0) ] };
    { name = "Behind the screen"; short = "screen"; at = (2, 1);
      color = Graphics.rgb 160 224 255;
      text =
        "You stand behind a wall of lights, 1024 across and 768 up. "
        ^ "Through it you see a face, very large. It is reading this.";
      exits = [ ("west", 1) ] };
    { name = "The disk"; short = "disk"; at = (0, 1);
      color = Graphics.rgb 255 192 192;
      text =
        "Shelves go up into the dark, with a name on each file. It is "
        ^ "quiet: what is here stays when the machine is turned off. But "
        ^ "you are no file, and cannot stay.";
      exits = [ ("east", 1) ] };
    { name = "The foot of the stack"; short = "stack"; at = (0, 2);
      color = Graphics.rgb 224 160 255;
      text =
        "A tower of words, pushed on its top and popped from it so fast "
        ^ "that it seems to breathe. The collector starts from here: "
        ^ "what the stack points to will live.";
      exits = [ ("up", 1) ] };
  ] |> Array.of_list
(*e: constant [[Cave.rooms]] *)

(*s: constant [[Cave.things]] *)
(* The things: where each lies at the start, and what it is. *)
let things : (string * int * string) list =
  [ ("lamp", 3, "a lamp, made of a few lit pixels");
    ("key", 2, "a key, a capability that a dead block still held");
    ("pointer", 4, "a pointer, a long thread with a hook at its end") ]
(*e: constant [[Cave.things]] *)

(*****************************************************************************)
(* The game *)
(*****************************************************************************)

(*s: type [[Cave.t]] *)
type t = {
  pane : Panes.pane;
  mutable room : int;
  mutable been : int list;  (* the rooms seen, which the map shows *)
  mutable bag : string list;
  mutable moves : int;  (* those left before the collector; 0: it came *)
}
(*e: type [[Cave.t]] *)

(*s: constant [[Cave.game_]] *)
(* The game last opened, which the phrases play. *)
let game_ : t option ref = ref None
(*e: constant [[Cave.game_]] *)

(*s: constant [[Cave.prompt]] *)
let prompt : string = "> "
(*e: constant [[Cave.prompt]] *)

(*s: function [[Cave.say]] *)
(* [say t s]: s, with Markdown's marks for its styles, at the story's
 * end, then a new prompt. The marks give the colours: a heading is
 * blue, a phrase green, a warning red (TextView.ink). *)
let say (t : t) (s : string) : unit =
  let text = t.pane.body.text and more = Markdown.read ("\n" ^ s ^ "\n\n") in
  let n = Texts.length text in
  Texts.splice text n n
    (Texts.sub more 0 (Texts.length more))
    (Texts.sub_styles more 0 (Texts.length more));
  (* the prompt apart, for what is typed after it to be plain *)
  let n = Texts.length text in
  Texts.splice text n n prompt "pp";
  t.pane.body.caret <- Texts.length text;
  TextView.reveal t.pane.body (Texts.length text);
  Panes.repaint ()
(*e: function [[Cave.say]] *)

(*s: function [[Cave.phrase]] *)
let phrase (s : string) : string = "`Cave." ^ s ^ "`"
(*e: function [[Cave.phrase]] *)

(*s: function [[Cave.ways]] *)
let ways (t : t) : string =
  let exits = rooms.(t.room).exits in
  "\nYou can go "
  ^ String.concat " "
      (List.map (fun ((way, _) : string * int) -> phrase way) exits)
(*e: function [[Cave.ways]] *)

(*s: function [[Cave.describe]] *)
(* The room, with a phrase for each thing and each way. *)
let describe (t : t) : string =
  let r = rooms.(t.room) in
  let lies ((thing, at, what) : string * int * string) : string =
    if at <> t.room || List.mem thing t.bag then ""
    else
      "\nHere is " ^ what ^ ": " ^ phrase ("take \"" ^ thing ^ "\"")
  in
  "# " ^ r.name ^ "\n" ^ r.text
  ^ String.concat "" (List.map lies things)
  ^ (if t.room = stack && List.mem "pointer" t.bag then
       "\nYou hold the pointer: " ^ phrase "hook"
     else "")
  ^ ways t
(*e: function [[Cave.describe]] *)

(*s: function [[Cave.moved]] *)
(* A move made, and what happened said, unless the collector comes. *)
let moved (t : t) (audio : Cap.audio) (s : string) : unit =
  t.moves <- t.moves - 1;
  if t.moves = 0 then begin
    Speaker.tone audio 55 400;
    say t
      (s ^ "\n\n**The ground shakes: the collector is here.** It goes from "
      ^ "the stack to each block that a pointer leads to, and takes it to "
      ^ "the other half. No pointer leads to you. It passes, and the plain "
      ^ "is free again.\n\n*You were garbage.* " ^ phrase "start")
  end
  else if t.moves mod 5 = 0 && t.moves <= 15 then begin
    Speaker.tone audio 65 150;
    say t
      (s ^ "\n\n*The ground trembles. The heap is nearly full: "
      ^ string_of_int t.moves ^ " moves before the collector.*")
  end
  else say t s
(*e: function [[Cave.moved]] *)

(*s: function [[Cave.playing]] *)
(* The game, for a phrase that plays: none does once it is over. *)
let playing () : t =
  match !game_ with
  | None -> failwith "Cave: no game, Cave.view opens one"
  | Some t ->
      if t.moves <= 0 then failwith "Cave: the game is over, Cave.start";
      t
(*e: function [[Cave.playing]] *)

(*****************************************************************************)
(* The phrases *)
(*****************************************************************************)

(*s: function [[Cave.go]] *)
(* They take env as the views do, so that the toplevel gives it, and the
 * phrase is only the name: Cave.north. *)
let go (env : Cap.t) (way : string) : unit =
  let t = playing () in
  match List.assoc_opt way rooms.(t.room).exits with
  | None -> say t "There is no way there."
  | Some r when r = disk && not (List.mem "key" t.bag) ->
      moved t env.audio
        "The door does not move. It opens for who holds its capability."
  | Some r when r = stack && not (List.mem "lamp" t.bag) ->
      moved t env.audio
        "It is too dark in the shaft: you would fall. You climb back."
  | Some r ->
      t.room <- r;
      if not (List.mem r t.been) then t.been <- r :: t.been;
      moved t env.audio (describe t)
(*e: function [[Cave.go]] *)

(*s: functions [[Cave]] directions *)
let north (env : Cap.t) : unit = go env "north"
let south (env : Cap.t) : unit = go env "south"
let east (env : Cap.t) : unit = go env "east"
let west (env : Cap.t) : unit = go env "west"
let up (env : Cap.t) : unit = go env "up"
let down (env : Cap.t) : unit = go env "down"
(*e: functions [[Cave]] directions *)

(*s: function [[Cave.look]] *)
let look (_ : Cap.t) : unit = let t = playing () in say t (describe t)
(*e: function [[Cave.look]] *)

(*s: function [[Cave.take]] *)
let take (env : Cap.t) (thing : string) : unit =
  let t = playing () in
  let here ((name, at, _) : string * int * string) : bool =
    name = thing && at = t.room && not (List.mem name t.bag)
  in
  if List.exists here things then begin
    t.bag <- thing :: t.bag;
    Speaker.tone env.audio 880 60;
    moved t env.audio ("You take the **" ^ thing ^ "**." ^ ways t)
  end
  else say t "There is no such thing here."
(*e: function [[Cave.take]] *)

(*s: function [[Cave.bag]] *)
let bag (_ : Cap.t) : unit =
  let t = playing () in
  say t
    (if t.bag = [] then "You have nothing."
     else "You have: **" ^ String.concat "**, **" t.bag ^ "**.")
(*e: function [[Cave.bag]] *)

(*s: function [[Cave.hook]] *)
(* The end that one wants. *)
let hook (env : Cap.t) : unit =
  let t = playing () in
  if t.room <> stack || not (List.mem "pointer" t.bag) then
    say t "You have nothing to hook here."
  else begin
    t.moves <- 0;
    [ 523; 659; 784; 1047 ]
    |> List.iter (fun (hz : int) -> Speaker.tone env.audio hz 80);
    say t
      ("You hook the pointer on the stack, and hold its other end.\n\n"
      ^ "**The ground shakes: the collector is here.** It looks at each "
      ^ "word of the stack, finds your pointer, and follows it to you. It "
      ^ "copies you to the other half, and writes your new address on the "
      ^ "hook.\n\n**You are alive!** " ^ phrase "start" ^ " to play again")
  end
(*e: function [[Cave.hook]] *)

(*****************************************************************************)
(* The map *)
(*****************************************************************************)

(*s: constants [[Cave]] map *)
let cell_w : int = 88
let cell_h : int = 44
(*e: constants [[Cave]] map *)

(*s: function [[Cave.draw_map]] *)
(* The rooms seen, each in its colour, the player's framed in red, and
 * the ways that leave them. *)
let draw_map (t : t) (b : Graphics.bitmap) (font : Font.t)
    (r : Graphics.rect) : unit =
  let corner (room : room) : Graphics.point =
    let (col, row) = room.at in
    (r.left + 8 + (col * cell_w), r.top + 8 + ((row - 1) * cell_h))
  in
  let fill (c : int) (s : Graphics.shape) : unit =
    Graphics.draw b r (Color c) s
  in
  let w = cell_w - 24 and h = cell_h - 16 in
  fill Graphics.dark_blue (Box r);
  let lines (i : int) : unit =
    let (x, y) = corner rooms.(i) in
    rooms.(i).exits |> List.iter (fun ((_, there) : string * int) ->
        let (x1, y1) = corner rooms.(there) in
        fill Graphics.white
          (Graphics.Line
             ((x + (w / 2), y + (h / 2)), (x1 + (w / 2), y1 + (h / 2)))))
  in
  List.iter lines t.been;
  t.been |> List.iter (fun (i : int) ->
      let room = rooms.(i) in
      let (x, y) = corner room in
      let box : Graphics.rect =
        { left = x; top = y; right = x + w; bottom = y + h }
      in
      if i = t.room then
        fill Graphics.red
          (Box { left = x - 3; top = y - 3; right = x + w + 3;
                 bottom = y + h + 3 });
      fill room.color (Box box);
      fill Graphics.black
        (Text (font, (x + ((w - Graphics.text_width room.short) / 2),
               y + ((h - Font.height) / 2)), room.short)))
(*e: function [[Cave.draw_map]] *)

(*s: function [[Cave.map]] *)
(* The map is an element in the story, and always shows the game as it
 * is now, even when it is far up in the text. *)
let map (_ : Cap.t) : unit =
  let t = playing () in
  let element : UI.element =
    { size = (3 * cell_w, 2 * cell_h); paint = draw_map t;
      update = (fun (_ : UI.event) -> false) }
  in
  let text = t.pane.body.text in
  Texts.insert text (Texts.length text) "\n";
  Texts.insert_element text (Texts.length text) "Cave.map" element;
  say t ""
(*e: function [[Cave.map]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: function [[Cave.start]] *)
let start (_ : Cap.t) : unit =
  match !game_ with
  | None -> failwith "Cave: no game, Cave.view opens one"
  | Some t ->
      t.room <- 0;
      t.been <- [ 0 ];
      t.bag <- [];
      t.moves <- 25;
      Texts.replace t.pane.body.text (Texts.create "");
      t.pane.body.org <- 0;
      say t
        ("*You wake up. Far away, something large is coming.*\n"
        ^ "Click a green phrase with the middle button, or type it: north, "
        ^ "take lamp.\nAnywhere: " ^ phrase "look" ^ " " ^ phrase "bag" ^ " "
        ^ phrase "map" ^ "\n\n" ^ describe t)
(*e: function [[Cave.start]] *)

(*s: function [[Cave.enter]] *)
(* A line typed: its first word the phrase's function, the others its
 * argument. The phrase writes the story itself, so there is no answer
 * for the pane to add, but for a line that is no phrase. *)
let enter (line : string) : string =
  let n = String.length prompt in
  let line =
    if String.starts_with prompt line then
      String.sub line n (String.length line - n)
    else line
  in
  let words =
    List.filter (fun (w : string) -> w <> "") (String.split_on_char ' ' line)
  in
  let commands =
    [ "north"; "south"; "east"; "west"; "up"; "down"; "look"; "take"; "bag";
      "hook"; "map"; "start" ]
  in
  match words with
  | [] -> "\n" ^ prompt
  | verb :: rest ->
      if not (List.mem verb commands) || (verb = "take") <> (rest <> []) then
        "\nI know: " ^ String.concat " " commands ^ "\n" ^ prompt
      else begin
        let thing = String.concat " " rest in
        let quoted = if rest = [] then "" else " \"" ^ thing ^ "\"" in
        let result = Command.run ("Cave." ^ verb ^ quoted) in
        if String.starts_with "- :" result then ""
        else "\n" ^ result ^ "\n" ^ prompt
      end
(*e: function [[Cave.enter]] *)

(*s: function [[Cave.view]] *)
let view (env : Cap.t) : unit =
  let pane = Panes.open_shell "Cave" (Texts.create "") enter in
  game_ := Some { pane; room = 0; been = []; bag = []; moves = 0 };
  start env
(*e: function [[Cave.view]] *)
(*e: micro/games/Cave.ml *)
