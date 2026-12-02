(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyLibPlayground.mli *)

module D = TinyLibDraw
module TSys = TinyLibSystem

type key =
  | Char of char | Ctrl of char | Enter | Backspace | Escape
  | Up | Down | Left | Right

(* Enter, Backspace and Escape are C-j or C-m, C-h and C-[ on the
 * console, and Tab C-i: their own keys, and Tab a character typed *)
let key_of_byte (c : char) : key =
  match c with
  | '\n' | '\r' -> Enter
  | '\b' | '\127' -> Backspace
  | '\027' -> Escape
  | '\t' -> Char c
  | _ when c >= '\001' && c <= '\026' -> Ctrl (Char.chr (Char.code c + 96))
  | _ when c >= '\028' && c <= '\031' -> Ctrl (Char.chr (Char.code c + 64))
  | '\128' -> Up
  | '\129' -> Down
  | '\130' -> Left
  | '\131' -> Right
  | _ -> Char c

(* a colour: a byte of the palette; for words, their style's bits above
 * it (bold and the others, below) *)
type colour = int

(* a rectangle of a colour (its width, its height), a polygon (its
 * corners, from its place), the ellipse in a box (its outline, or
 * filled), words of a colour, shapes together, a shape moved (to the
 * right, down) *)
type shape =
  | Rect of colour * int * int
  | Polygon of colour * (int * int) list
  | Ellipse of colour * int * int
  | Disc of colour * int * int
  | Words of colour * string
  | Group of shape list
  | Move of int * int * shape
let bold = 256
let italic = 512
let underlined = 1024
let large = 2048
let fat_pixels = 4096

let char_width c =
  if c land fat_pixels <> 0 then 4 else if c land large <> 0 then 16 else 8
let char_height c =
  if c land fat_pixels <> 0 then 4 else if c land large <> 0 then 32 else 16
let overhang c = if c land italic <> 0 then char_width c / 2 else 0

(* their bytes in Plan 9's table (TinyMachineDevices.colour), whose
 * byte 17 k is the grey of 17 k in each of red, green and blue *)
let white = 255
let black = 0
let red = 0xf0
let green = 0x2a
let blue = 0x36
let yellow = 0xfc
let orange = 0xe7
let purple = 0x81
let brown = 0x82
let grey k = 17 * k

(* a fat pixel's colour by its letter *)
let pixel_letters = ".krgbyopna"
let pixel_colours =
  Array.of_list [ white; black; red; green; blue; yellow; orange; purple;
                  brown; grey 8 ]

(* a row of fat pixels' letters as the kernel's bytes, joined two by
 * two (an unknown letter white) *)
let fat_bytes s =
  let rec byte c k =
    if k >= String.length pixel_letters then '\255'
    else if pixel_letters.[k] = c then Char.chr pixel_colours.(k)
    else byte c (k + 1) in
  let rec pieces i =
    if i >= String.length s then []
    else String.make 1 (byte s.[i] 0) :: pieces (i + 1) in
  let rec pairs l = match l with a :: b :: rest -> (a ^ b) :: pairs rest | l -> l in
  let rec join l = match l with [] -> "" | [ x ] -> x | l -> join (pairs l) in
  join (pieces 0)

(* a sound: a wave, a pitch from hz to to_hz, so many milliseconds, a
 * volume falling to nothing (KAudio.mli) *)
type wave = Square | Triangle | Sawtooth | Noise
type sound = { wave : wave; hz : int; to_hz : int; ms : int; volume : int }

(* a tune: its pace (the milliseconds of a unit), its parts, each a
 * wave, a volume and notes (a pitch in Hz, 0 a rest; a length in
 * units) *)
type part = { timbre : wave; level : int; notes : (int * int) list }
type tune = { pace : int; parts : part list }

(* what happens to a game: a key, a thirtieth of a second, the mouse *)
type event = Key of key | Frame | Mouse of int * int * int

(* a game: its picture's size; its first model, from a seed; the model
 * as shapes (the first ones under the next; the first of all is the
 * ground, below); the model after an event; the sounds of a change,
 * from a model to the next; the tune the model wants playing, if any *)
type 'm game = {
  width : int; height : int; init : int -> 'm; view : 'm -> shape list;
  update : event -> 'm -> 'm;
  sound : 'm -> 'm -> sound list; music : 'm -> tune option;
}

let game width height init view update =
  { width = width; height = height; init = init; view = view;
    update = update; sound = (fun _ _ -> []); music = (fun _ -> None) }

(*****************************************************************************)
(* Angles, with integers *)
(*****************************************************************************)

(* sin x for a quarter turn in 64 steps, times 1024 *)
let quarter = Array.of_list [
  0; 25; 50; 75; 100; 125; 150; 175; 200; 224; 249; 273; 297; 321; 345;
  369; 392; 415; 438; 460; 483; 505; 526; 548; 569; 590; 610; 630; 650;
  669; 688; 706; 724; 742; 759; 775; 792; 807; 822; 837; 851; 865; 878;
  891; 903; 915; 926; 936; 946; 955; 964; 972; 980; 987; 993; 999; 1004;
  1009; 1013; 1016; 1019; 1021; 1023; 1024; 1024 ]

(* The sine of an angle in 4096ths of a turn, times 1024: the table's
 * two nearest steps, and the line between them. Within a quarter, r
 * goes from 0 to 1024 included (the second and fourth quarters count
 * down from 1024), so a step that falls on the table is read alone:
 * the last one, 64, has no next one. *)
let sin a =
  let a = a land 4095 in
  let within r =
    let i = r / 16 and f = r mod 16 in
    if f = 0 then quarter.(i)
    else quarter.(i) + ((quarter.(i + 1) - quarter.(i)) * f / 16) in
  let r = a mod 1024 in
  match a / 1024 with
  | 0 -> within r
  | 1 -> within (1024 - r)
  | 2 -> - (within r)
  | _ -> - (within (1024 - r))

let cos a = sin (a + 1024)

(* Elm's ngon: the first corner at the top, the others every n-th of a
 * turn clockwise (y goes down), around (r, r) so that the polygon's box
 * is at its place, as a disc's *)
let regular n c r =
  Polygon (c, List.init n (fun i ->
    let a = 4096 * i / n in
    r + (r * sin a / 1024), r - (r * cos a / 1024)))

(* Random numbers for a game's model, which keeps the state: the state
 * after s, a number from 1 to m - 1 (use it modulo what is wanted).
 * Lehmer's generator, 16807 s modulo m, by Schrage's division so that
 * no product passes the machine's 31 bits; m is the largest prime
 * under 2^30 (that 16807 gives every number before coming back was
 * not checked) *)
let random s =
  let m = 1073741789 in
  let n = (16807 * (s mod 63886)) - (9787 * (s / 63886)) in
  if n > 0 then n else n + m

(*****************************************************************************)
(* The picture *)
(*****************************************************************************)

(* messages gathered, a write each kilobyte, all written at a picture's
 * end: only flush draws, by Cap.draw (old: put wrote each kilobyte as
 * it was full, and drawing needed the descriptor everywhere) *)
let gathered = ref ""
let full : string list ref = ref []
(* (a message refused said by the system, not a reason to end: TSys.write's
 * Failure caught, as u_write's -1 was ignored) *)
let send fd m = try TSys.write fd m with Failure _ -> ()
let flush caps =
  let fd = TSys.fd_draw caps in
  List.iter (send fd) (List.rev !full);
  if !gathered <> "" then send fd !gathered;
  full := [];
  gathered := ""
let put m =
  gathered := !gathered ^ m;
  if String.length !gathered > 1024 then begin
    full := !gathered :: !full;
    gathered := ""
  end

(* our images: 0 is the window, 1 the picture off it, 2 the ground, a
 * colour's byte c 3 + c *)
let picture = 1
let ground = 2
let made = Array.make 256 false
let ink c =
  let c = c land 255 in
  if not made.(c) then (made.(c) <- true; put (D.d_colour (3 + c) c));
  3 + c

let rec draw dst x y shape =
  match shape with
  | Rect (c, w, h) -> put (D.d_fill dst (ink c) (x, y, x + w, y + h))
  | Polygon (c, points) ->
      put (D.d_fill_polygon dst (ink c)
             (List.map (fun (px, py) -> x + px, y + py) points))
  (* (an even width or height has no middle pixel: the last column or
   * row of the box is left out) *)
  | Ellipse (c, w, h) when w > 0 && h > 0 ->
      put (D.d_ellipse dst (ink c) (x + ((w - 1) / 2), y + ((h - 1) / 2))
             ((w - 1) / 2) ((h - 1) / 2))
  | Disc (c, w, h) when w > 0 && h > 0 ->
      put (D.d_fill_ellipse dst (ink c) (x + ((w - 1) / 2), y + ((h - 1) / 2))
             ((w - 1) / 2) ((h - 1) / 2))
  | Ellipse _ | Disc _ -> ()
  | Words (c, s) ->
      put (if c < 256 then D.d_text dst (ink c) (x, y) s
           else if c land fat_pixels <> 0 then
             D.d_styled dst (ink c) (x, y) (fat_pixels lsr 8) (fat_bytes s)
           else D.d_styled dst (ink c) (x, y) (c lsr 8) s)
  | Group l -> List.iter (draw dst x y) l
  | Move (dx, dy, s) -> draw dst (x + dx) (y + dy) s

(* A model's shapes, after those shown: the first one is the ground,
 * what is under the others and changes less (a game's field, where a
 * piece moves over it). It has an image of its own, drawn again only
 * when it is another ground; the picture is that image, a copy the
 * kernel makes, and the other shapes on it; then the picture goes on
 * the window. Every shape drawn at each picture would be, for a
 * Tetris piece's move, a hundred messages through two pipes. *)
let show caps g shown shapes =
  (match shapes with
   | first :: rest ->
       if (match shown with
           | was :: _ -> was != first && was <> first
           | [] -> true)
       then draw ground 0 0 first;
       put (D.d_draw picture ground (-1) (0, 0, g.width, g.height) (0, 0));
       List.iter (draw picture 0 0) rest
   | [] -> ());
  put (D.d_draw 0 picture (-1) (0, 0, g.width, g.height) (0, 0));
  flush caps

(* whether these are other shapes than those shown: the ground the same
 * value, or equal, and the rest equal *)
let same shown shapes =
  match shown, shapes with
  | was :: others, first :: rest -> (was == first || was = first) && others = rest
  | _ -> shown = shapes

(*****************************************************************************)
(* The sound *)
(*****************************************************************************)

(* a sound as tiny-kernel's /dev/audio takes it, a message
 * (KAudio.mli): s, the wave, the pitch from and to, the
 * milliseconds, the volume *)
let sound_message snd =
  D.msg 's'
    [ (match snd.wave with
       | Square -> 0 | Triangle -> 1 | Sawtooth -> 2 | Noise -> 3);
      snd.hz; snd.to_hz; snd.ms; snd.volume ]

(* samples, a byte each, signed, 8,000 a second, as /dev/audio takes them:
 * p, how many, then them *)
let samples_message s = D.msg 'p' [ String.length s ] ^ s

(* [play speaker sounds]: played on tiny-kernel's speaker, if there is
 * one *)
let play (speaker : TSys.fd option) sounds =
  match speaker with
  | Some fd when sounds <> [] ->
      send fd
        (List.fold_left (fun acc snd -> acc ^ sound_message snd) "" sounds)
  | _ -> ()

(* The music: a voice of /dev/audio a part (the kernel mixes them, and
 * the sounds), its next note, and the time its notes so far end at, in
 * ms of the kernel's clock. At each turn of the loop each part is given
 * its notes up to half a second ahead, a sound each (a rest a sound at
 * volume 0), and its voice plays them one after the other: so a tune is
 * a few messages a second, made into samples by the kernel. A part that
 * fell behind (the program busy) goes on from now. Another tune (a
 * level's faster pace) goes on from the same notes, as m-ix's
 * change_loop; none closes the voices, and the next tune starts at its
 * beginning. The voices are the loop's, given to play_music and given
 * back. *)
type voice = { vfd : TSys.fd option; mutable vnext : int; mutable vuntil : int }

(* a voice of /dev/audio, None when there is no speaker (the tests'
 * stub, its open a Failure; old: -1) *)
let speaker caps = try Some (TSys.open_audio caps) with Failure _ -> None
let ahead = 500

let feed pace p v now =
  let n = List.length p.notes in
  if v.vuntil < now then v.vuntil <- now;
  let rec gather acc =
    if n = 0 || v.vuntil >= now + ahead then acc
    else begin
      let (hz, len) = List.nth p.notes (v.vnext mod n) in
      let ms = len * pace in
      v.vnext <- (v.vnext + 1) mod n;
      v.vuntil <- v.vuntil + ms;
      gather (acc ^ sound_message { wave = p.timbre; hz; to_hz = hz; ms;
                                    volume = if hz = 0 then 0 else p.level })
    end in
  let m = gather "" in
  match v.vfd with Some fd when m <> "" -> send fd m | _ -> ()

(* [play_music caps voices tune]: the voices after the tune is fed to them *)
let play_music caps (voices : voice list) tune : voice list =
  match tune, voices with
  | None, [] -> []
  | None, vs ->
      List.iter (fun v -> Option.iter TSys.close v.vfd) vs;
      []
  | Some t, vs ->
      let now = TSys.millis caps in
      let vs =
        match vs with
        | [] ->
            List.map (fun _ ->
              { vfd = speaker caps; vnext = 0; vuntil = now }) t.parts
        | vs -> vs in
      let rec each parts vs =
        match parts, vs with
        | p :: ps, v :: rest -> feed t.pace p v now; each ps rest
        | _ -> () in
      each t.parts vs;
      vs

(*****************************************************************************)
(* The loop *)
(*****************************************************************************)

(* A frame, in milliseconds of the machine's time whatever its speed:
 * about a thirtieth of a second *)
let period = 33

(* The game, until a q or the keys' end: the model's shapes when it is
 * another model than the last looked at, shown when they are other
 * shapes than those shown (a game's model changes at each frame if it
 * counts them; its picture when a piece moved); then a key, the mouse
 * or the next frame's time waited for, whichever is first (a frame's
 * time is a period after the last one's, so that thirty are a second
 * whatever they cost; from now when a frame is more than one late: a
 * game does not run to catch up). A game that ignores the mouse gives
 * back the same model, so moving it costs no drawing. *)
let run caps g =
  let sounds = speaker caps in
  let keys = TSys.fd_stdin caps in
  let mouse = TSys.fd_mouse caps in
  (* the model after an event, its sounds played: after each key, so
   * that two keys of one read give two sounds *)
  let step e m =
    let m' = g.update e m in
    if m' != m then play sounds (g.sound m m');
    m' in
  let rec loop model seen shown next voices =
    let voices = play_music caps voices (g.music model) in
    let shapes = if model != seen then g.view model else shown in
    if not (same shown shapes) then show caps g shown shapes;
    match TSys.ready [ keys; mouse ] (Some next) with
    | Some fd when fd = keys ->
        let s = TSys.read keys 16 in
        (* the model after the keys, None at a q *)
        let rec typed i m =
          if i >= String.length s then Some m
          else if s.[i] = 'q' then None
          else typed (i + 1) (step (Key (key_of_byte s.[i])) m) in
        (match if s = "" then None else typed 0 model with
         | None -> Exit.OK
         | Some m -> loop m model shapes next voices)
    | Some _ ->
        (match D.mouse_event (TSys.read mouse 12) with
         | None -> Exit.OK
         | Some e ->
             loop (step (Mouse (e.mo_x, e.mo_y, e.mo_buttons)) model)
               model shapes next voices)
    | None ->
        let now = TSys.millis caps in
        loop (step Frame model) model shapes
          (if now > next + period then now + period else next + period)
          voices
  in
  put (D.d_image picture (0, 0, g.width, g.height) 0
       ^ D.d_image ground (0, 0, g.width, g.height) 0);
  let first = g.init (TSys.seed caps) in
  let shapes = g.view first in
  show caps g [] shapes;
  loop first first shapes (TSys.millis caps + period) []
