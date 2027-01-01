(*s: micro/apps/Music.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The music player: a tune written as text, played on the speaker
 * (Speaker) by a synthesizer of square waves, and shown as a roll of
 * notes in a pane, the note playing lit.
 *
 *     Music.view "micro/system/tune.score"
 *
 * The system's tune is Korobeiniki, the Russian folk song that t-IX's
 * tetris plays too.
 *
 * A score is words, a beat each (a fifth of a second): a note is its
 * letter, a # for a sharp, and its octave, 2 to 6 (e5, c#4; a4 is
 * 440 Hz); - holds the note before one more beat; . is a rest.
 *
 *     e5 - b4 c5 d5 - c5 b4      e5 a quarter note, b4 an eighth
 *
 * A note is a square wave made with ints alone: a phase of 16 bits
 * goes up by the note's step at each sample, and the wave is high in
 * the phase's first half, low in its second. The step is the
 * frequency times 65,536 / 8,000; an octave up doubles it. A note ends
 * with a short silence, so that the same note twice is heard twice.
 *
 * At each tick (a twentieth of a second) the player gives the speaker
 * samples until it has some 0.3 s of them, never the whole tune: the
 * speaker says how many it has not played yet.
 *
 * twist:
 * t-IX's play (TinyPlay) reads WAV files, recorded sound, and m-IX's
 * player reads MOD, MIDI and MP3 too. u-IX reads no format of
 * another's: its tunes are texts it defines, synthesized as a
 * tracker's or an 8-bit console's.
 *)

(*****************************************************************************)
(* The score *)
(*****************************************************************************)

(*s: type [[Music.note]] *)
(* A note, or a rest when its step is 0; key, its height in
 * semitones from c2, is for the roll. *)
type note = { step : int; key : int; beats : int }
(*e: type [[Music.note]] *)

(*s: constant [[Music.steps]] *)
(* The steps of the octave 4, from c to b. *)
let steps : int list =
  [ 2143; 2271; 2406; 2549; 2700; 2861; 3031; 3211; 3402; 3604; 3819; 4046 ]
(*e: constant [[Music.steps]] *)

(*s: function [[Music.note_of]] *)
let note_of (word : string) : note =
  let n = String.length word in
  let semitone =
    match word.[0] with
    | 'c' -> 0 | 'd' -> 2 | 'e' -> 4 | 'f' -> 5 | 'g' -> 7 | 'a' -> 9
    | 'b' -> 11
    | _ -> failwith ("Music: not a note: " ^ word)
  in
  let semitone = if n = 3 && word.[1] = '#' then semitone + 1 else semitone in
  let octave = Char.code word.[n - 1] - 48 in
  if n < 2 || n > 3 || octave < 2 || octave > 6 then
    failwith ("Music: not a note: " ^ word);
  let s = List.nth steps semitone in
  { step = (if octave >= 4 then s lsl (octave - 4) else s asr (4 - octave));
    key = ((octave - 2) * 12) + semitone; beats = 1 }
(*e: function [[Music.note_of]] *)

(*s: function [[Music.parse]] *)
(* The score's notes, in order. *)
let parse (score : string) : note list =
  let words =
    String.split_on_char ' '
      (String.map (fun (c : char) -> if c = '\n' then ' ' else c) score)
  in
  List.rev
    (List.fold_left
       (fun (acc : note list) (w : string) ->
         match (w, acc) with
         | "", _ -> acc
         | "-", last :: rest -> { last with beats = last.beats + 1 } :: rest
         | ".", _ -> { step = 0; key = 0; beats = 1 } :: acc
         | _ -> note_of w :: acc)
       [] words)
(*e: function [[Music.parse]] *)

(*****************************************************************************)
(* The synthesizer *)
(*****************************************************************************)

(*s: constants [[Music]] synthesizer *)
let beat : int = Speaker.rate / 5  (* a beat's samples *)
let gap : int = beat / 8  (* the silence that ends a note *)
let loud : int = 32  (* the wave's height, of 127 *)
(*e: constants [[Music]] synthesizer *)

(*s: type [[Music.t]] *)
type t = {
  audio : Cap.audio;
  notes : note array;
  mutable at : int;  (* the note being made *)
  mutable made : int;  (* its samples made *)
  mutable phase : int;
  mutable playing : bool;
}
(*e: type [[Music.t]] *)

(*s: function [[Music.make]] *)
(* [make t n]: the next n samples, fewer at the tune's end. *)
let make (t : t) (n : int) : string =
  let b = Bytes.make n '\000' in
  let k = ref 0 in
  while !k < n && t.at < Array.length t.notes do
    let note = t.notes.(t.at) in
    let length = note.beats * beat in
    if note.step > 0 && t.made < length - gap then begin
      let v = if t.phase < 32768 then loud else - loud in
      Bytes.set b !k (Char.chr (v land 255));
      t.phase <- (t.phase + note.step) land 0xffff
    end;
    k := !k + 1;
    t.made <- t.made + 1;
    if t.made = length then begin t.at <- t.at + 1; t.made <- 0 end
  done;
  Bytes.sub_string b 0 !k
(*e: function [[Music.make]] *)

(*s: function [[Music.feed]] *)
(* The speaker fed up to 0.3 s ahead; whether the note changed. *)
let feed (t : t) : bool =
  let before = t.at in
  let waiting = ref (Speaker.play t.audio "") in
  while t.playing && !waiting < 3 * Speaker.rate / 10 do
    let samples = make t (Speaker.rate / 10) in
    if samples = "" then t.playing <- false
    else waiting := Speaker.play t.audio samples
  done;
  t.at <> before
(*e: function [[Music.feed]] *)

(*****************************************************************************)
(* Its pane *)
(*****************************************************************************)

(*s: constants [[Music]] interface *)
let width : int = 512  (* the roll's: 64 beats of 8 pixels *)
let per_beat : int = 8
let per_key : int = 4
let top : int = 28  (* the roll's, under the line of text *)

let night : int = Graphics.rgb 32 32 64
let lit : int = Graphics.yellow
let unlit : int = Graphics.rgb 96 224 96
(*e: constants [[Music]] interface *)

(*s: function [[Music.range]] *)
(* The lowest and highest keys of the score's notes. *)
let range (t : t) : int * int =
  Array.to_list t.notes
  |> List.filter (fun (n : note) -> n.step > 0)
  |> List.fold_left
       (fun ((lo, hi) : int * int) (n : note) -> (min lo n.key, max hi n.key))
       (100, 0)
(*e: function [[Music.range]] *)

(*s: function [[Music.height]] *)
let height (t : t) : int =
  let lo, hi = range t in
  top + (max 24 (hi - lo + 1) * per_key) + 8
(*e: function [[Music.height]] *)

(*s: function [[Music.draw]] *)
(* The roll shows the 64 beats where the note being made is, each note
 * a bar at its height. *)
let draw (t : t) (b : Graphics.bitmap) (font : Font.t) (r : Graphics.rect)
    : unit =
  Graphics.draw b r (Color night) (Box r);
  let says = if t.playing then "space: stop" else "space: play" in
  Graphics.draw b r (Color Graphics.white)
    (Text (font, (r.left + 8, r.top + 6), says ^ ", r: from the start"));
  let _, hi = range t in
  let page = width / per_beat in
  let start = ref 0 and first = ref 0 in
  (* the beat where the page of the note being made starts *)
  for i = 0 to min t.at (Array.length t.notes - 1) - 1 do
    first := !first + t.notes.(i).beats
  done;
  first := !first / page * page;
  for i = 0 to Array.length t.notes - 1 do
    let n = t.notes.(i) in
    if n.step > 0 && !start >= !first && !start < !first + page then begin
      let x = r.left + 8 + ((!start - !first) * per_beat) in
      let y = r.top + top + ((hi - n.key) * per_key) in
      let c = if i = t.at then lit else unlit in
      Graphics.draw b r (Color c)
        (Box { left = x; top = y; right = x + (n.beats * per_beat) - 1;
               bottom = y + per_key })
    end;
    start := !start + n.beats
  done
(*e: function [[Music.draw]] *)

(*s: function [[Music.update]] *)
(* The space plays or stops, r plays from the start; at each tick the
 * speaker is fed. *)
let update (t : t) (e : UI.event) : bool =
  match e with
  | UI.Key ' ' ->
      if t.at >= Array.length t.notes then begin t.at <- 0; t.made <- 0 end;
      t.playing <- not t.playing;
      true
  | UI.Key 'r' -> t.at <- 0; t.made <- 0; t.playing <- true; true
  | UI.Tick -> feed t
  | UI.Key _ | UI.Release _ | UI.Press _ | UI.Drag _ -> false
(*e: function [[Music.update]] *)

(*s: functions [[Music]] element and view *)
(* A tune in a page: Edit.insert "Music.element \"e5 - b4 c5\"". *)
let element (a : Cap.audio) (score : string) : UI.element =
  let t =
    { audio = a; notes = Array.of_list (parse score); at = 0; made = 0;
      phase = 0; playing = false }
  in
  { size = (width + 16, height t); paint = draw t; update = update t }

(* [view env file] opens the tune of the file in a pane. *)
let view (env : Cap.t) (file : string) : unit =
  let score = Files.read env.read file in
  ignore (Panes.open_app file (element env.audio score) Panes.Left)
(*e: functions [[Music]] element and view *)
(*e: micro/apps/Music.ml *)
