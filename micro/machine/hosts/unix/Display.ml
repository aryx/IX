(*s: micro/machine/hosts/unix/Display.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The machine's screen and input on the host (micro/docs/machine.md's
 * devices 3 and 4), in one of two ways:
 * - a window: t-IX's tiny-machine-window, a program of its own that
 *   links SDL, run on two pipes, so that micro-machine links no C. It
 *   reads a PPM each time the screen is shown and writes the user's
 *   events, a line each;
 * - a file of such lines, for a test, which reads them one after the
 *   other and ends with them, never waiting.
 * The lines are tiny-machine-window's:
 *
 *     m x y buttons    the mouse at x y, its buttons (1 left, 2 middle,
 *                      4 right; the wheel 8 up, 16 down, run with -wheel)
 *     k text           keys typed: text's bytes, \n, \\ and \ddd
 *                      escaped (the window types one key a line)
 *     u text           keys let go, written as k's (the window run with
 *                      -release)
 *     t n              a file's only: n waits that time out, time
 *                      passing for a game, the same at each run
 *
 * In both, the last screen shown can be written to a PPM at the end.
 * The speaker (device 7) is here too: its samples go to the window,
 * which plays them, on the clock of the wall; with a file, its clock is
 * the time waited, the same at each run.
 *)

(*****************************************************************************)
(* Screens and lines *)
(*****************************************************************************)

(*s: type [[Display.t]] *)
type t = {
  m : Machine.t;
  mutable shown : string;
  queue : Machine.event Queue.t;
  mutable waited : int;  (* the ms of the waits timed out, -events' clock *)
}
(*e: type [[Display.t]] *)

(*s: function [[Display.level]] *)
(* [level v bits]: a channel of bits bits, v, as a byte from 0 to 255. *)
let level (v : int) (bits : int) : char =
  Char.chr (v * 255 / ((1 lsl bits) - 1))
(*e: function [[Display.level]] *)

(*s: constant [[Display.rgb_of]] *)
(* A 3-3-2 pixel's red, green and blue bytes, at 3 times its value. *)
let rgb_of : string =
  String.init (256 * 3) (fun i ->
      let p = i / 3 in
      match i mod 3 with
      | 0 -> level (p lsr 5) 3
      | 1 -> level ((p lsr 2) land 7) 3
      | _ -> level (p land 3) 2)
(*e: constant [[Display.rgb_of]] *)

(*s: function [[Display.ppm]] *)
(* opti: a table and a loop, not String.init's closure for each of the
 * 2.4 M bytes, then a copy by ^: a window's frame each event *)
let ppm (d : t) (pixels : string) : string =
  let w = d.m.width and h = d.m.height in
  let head = Printf.sprintf "P6\n%d %d\n255\n" w h in
  let n = String.length head in
  let b = Bytes.create (n + (w * h * 3)) in
  Bytes.blit_string head 0 b 0 n;
  for i = 0 to (w * h) - 1 do
    let p = 3 * Char.code pixels.[i] and o = n + (3 * i) in
    Bytes.set b o rgb_of.[p];
    Bytes.set b (o + 1) rgb_of.[p + 1];
    Bytes.set b (o + 2) rgb_of.[p + 2]
  done;
  Bytes.to_string b
(*e: function [[Display.ppm]] *)

(*s: function [[Display.keys]] *)
(* The bytes of a "k" line's text. *)
let rec keys (s : string) (i : int) : int list =
  let n = String.length s in
  match () with
  | _ when i >= n -> []
  | _ when s.[i] <> '\\' || i + 1 = n -> Char.code s.[i] :: keys s (i + 1)
  | _ when s.[i + 1] = 'n' -> 10 :: keys s (i + 2)
  | _ when i + 3 < n && s.[i + 1] >= '0' && s.[i + 1] <= '9' ->
      int_of_string (String.sub s (i + 1) 3) :: keys s (i + 4)
  | _ -> Char.code s.[i + 1] :: keys s (i + 2)
(*e: function [[Display.keys]] *)

(*s: function [[Display.parse]] *)
(* The events of a line, for the tests too. *)
let parse (line : string) : Machine.event list =
  match String.split_on_char ' ' line with
  | [ "m"; x; y; b ] ->
      [ Machine.Mouse (int_of_string x, int_of_string y, int_of_string b) ]
  | [ "t"; n ] -> List.init (int_of_string n) (fun _ -> Machine.Timeout)
  | (("k" | "u") as what) :: _ ->
      keys (String.sub line 2 (String.length line - 2)) 0
      |> List.map (fun k ->
             if what = "k" then Machine.Key k else Machine.Release k)
  | _ -> []
(*e: function [[Display.parse]] *)

(*s: function [[Display.last]] *)
(* The last screen shown, a PPM (P6); "" if none was. *)
let last (d : t) : string = if d.shown = "" then "" else ppm d d.shown
(*e: function [[Display.last]] *)

(*s: functions [[Display]] lines *)
let push (d : t) (lines : string list) : unit =
  lines |> List.iter (fun l ->
      List.iter (fun e -> Queue.add e d.queue) (parse l))

(* [push_lines d partial l]: the whole lines of l pushed, the last, not
 * ended yet, kept in partial. *)
let rec push_lines (d : t) (partial : string ref) (l : string list) : unit =
  match l with
  | [ x ] -> partial := x
  | x :: rest -> push d [ x ]; push_lines d partial rest
  | [] -> ()
(*e: functions [[Display]] lines *)

(*s: function [[Display.interrupted]] *)
(* Whether ^C waits in the queue: every one is taken from it, since the
 * key held is typed again and again. *)
let interrupted (d : t) : bool =
  let found = ref false in
  for _i = 1 to Queue.length d.queue do
    match Queue.pop d.queue with
    | Machine.Key 3 -> found := true
    | e -> Queue.add e d.queue
  done;
  !found
(*e: function [[Display.interrupted]] *)

(*****************************************************************************)
(* A file of events, or the window *)
(*****************************************************************************)

(*s: function [[Display.events]] *)
(* [events m text save]: m's events from the lines of text, no window;
 * at their end, the machine paused if save (Machine.Pause), else the
 * input's end. *)
let events (m : Machine.t) (text : string) (save : bool) : t =
  let d = { m; shown = ""; queue = Queue.create (); waited = 0 } in
  push d (String.split_on_char '\n' text);
  m.show <- (fun a -> d.shown <- Machine.pixels m a);
  m.wait <-
    (fun ms ->
      match Queue.pop d.queue with
      | Machine.Timeout -> d.waited <- d.waited + ms; Machine.Timeout
      | e -> e
      | exception Queue.Empty ->
          if save then raise Machine.Pause else Machine.End);
  (* ^C while a command runs: the file's next event, which is typed once
   * the ones before it are taken *)
  m.stopped <-
    (fun () ->
      let now =
        not (Queue.is_empty d.queue) && Queue.peek d.queue = Machine.Key 3 in
      if now then ignore (Queue.pop d.queue);
      now);
  (* the speaker's clock: the time waited, the same at each run *)
  m.millis <- (fun () -> d.waited);
  d
(*e: function [[Display.events]] *)

(*s: function [[Display.latest]] *)
(* [latest d e]: the moves of the mouse that wait after e, its buttons
 * the same and no wheel turned, given as their last: while u-IX draws
 * after one, the mouse goes on, and each move drawn in turn would lag
 * further behind it (a stroke of Paint's, a selection held). A click or
 * a release is never skipped. *)
let rec latest (d : t) (e : Machine.event) : Machine.event =
  match e with
  | Machine.Mouse (_, _, b) when b < 8 && not (Queue.is_empty d.queue) -> (
      match Queue.peek d.queue with
      | Machine.Mouse (_, _, b') when b' = b -> latest d (Queue.pop d.queue)
      | _ -> e)
  | _ -> e
(*e: function [[Display.latest]] *)

(*s: function [[Display.window_program]] *)
(* tiny-machine-window, beside this program: by dune's name in its
 * build directory, else installed. *)
let window_program () : string =
  let dir = Filename.dirname Sys.executable_name in
  if Filename.check_suffix Sys.executable_name ".exe" then
    Filename.concat dir "../../../../tiny/TinyMachine/hosts/sdl/TinyMachineWindow.exe"
  else Filename.concat dir "tiny-machine-window"
(*e: function [[Display.window_program]] *)

(*s: function [[Display.window]] *)
(* [window m]: m's screen in a window, its events from there. *)
let window (m : Machine.t) : t =
  let d = { m; shown = ""; queue = Queue.create (); waited = 0 } in
  let screen_r, to_w = Unix.pipe ~cloexec:true () in
  let from_w, events_w = Unix.pipe ~cloexec:true () in
  let prog = window_program () in
  (* -wheel: the wheel as the buttons 8 and 16, not the arrows;
   * -release: the keys let go too *)
  ignore
    (Unix.create_process prog [| prog; "-wheel"; "-release" |] screen_r events_w
       Unix.stderr);
  Unix.close screen_r;
  Unix.close events_w;
  let out = Unix.out_channel_of_descr to_w in
  let partial = ref "" in
  (* A screen is sent when no event waits, so that a turn of the wheel
   * or a key held is a frame of the window's, not one for each step:
   * else it is kept, and the last one sent before the next wait. *)
  let unsent = ref false in
  let ended = ref false in  (* the window closed *)
  let send () : unit =
    if not !ended then (output_string out (ppm d d.shown); flush out);
    unsent := false
  in
  m.show <-
    (fun a ->
      d.shown <- Machine.pixels m a;
      if Queue.is_empty d.queue then send () else unsent := true);
  (* the speaker's samples, which the window plays (tiny-machine's
   * message A n and n bytes), on the clock of the wall *)
  m.hear <-
    (fun samples ->
      if not !ended then begin
        output_string out
          ("A " ^ string_of_int (String.length samples) ^ "\n" ^ samples);
        flush out
      end);
  let start = Unix.gettimeofday () in
  m.millis <-
    (fun () -> int_of_float ((Unix.gettimeofday () -. start) *. 1000.));
  (* [receive t]: whether the window wrote something, waited for t
   * seconds at most (negative: forever), which is queued; or it was
   * closed. *)
  let receive (t : float) : bool =
    let came, _, _ = Unix.select [ from_w ] [] [] t in
    if came <> [] then begin
      let b = Bytes.create 4096 in
      let n = Unix.read from_w b 0 4096 in
      ended := n = 0;
      push_lines d partial
        (String.split_on_char '\n' (!partial ^ Bytes.sub_string b 0 n))
    end;
    came <> []
  in
  (* The next event; the window's end, when it is closed, is the
   * input's. *)
  let rec wait (ms : int) : Machine.event =
    if not (Queue.is_empty d.queue) then latest d (Queue.pop d.queue)
    else
      let () = if !unsent then send () in
      let t = if ms = 0 then -1.0 else float_of_int ms /. 1000. in
      match () with
      | _ when not (receive t) -> Machine.Timeout
      | _ when !ended -> Machine.End
      | _ -> wait ms
  in
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  m.wait <- wait;
  (* the window closed stops the command too: u-IX then waits, and is
   * told of the end *)
  let rec stopped () : bool =
    if receive 0. && not !ended then stopped () else !ended || interrupted d
  in
  m.stopped <- stopped;
  d
(*e: function [[Display.window]] *)
(*e: micro/machine/hosts/unix/Display.ml *)
