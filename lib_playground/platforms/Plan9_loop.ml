(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Plan9_loop.mli *)

type input = Mouse of Mouse.state | Keys of string list | Held of string | Tick

(* a character of Plan 9's keyboard, as the playground names its key (a
 * browser's names; a letter is its own) *)
let key_name (k : string) : string =
  if k = Keyboard.up then "ArrowUp"
  else if k = Keyboard.down then "ArrowDown"
  else if k = Keyboard.left then "ArrowLeft"
  else if k = Keyboard.right then "ArrowRight"
  else if k = Keyboard.page_up then "PageUp"
  else if k = Keyboard.page_down then "PageDown"
  else if k = Keyboard.home then "Home"
  else if k = Keyboard.end_ then "End"
  else if k = Keyboard.shift then "Shift"
  else if k = Keyboard.ctrl then "Control"
  else if k = Keyboard.alt then "Alt"
  else match k with " " -> "space" | "\n" -> "Enter" | "\b" -> "Backspace" | "\t" -> "Tab" | "\027" -> "Escape" | "\127" -> "Delete" | k -> k

(* what ends the program: Ctrl-Q, the playground's platforms' key, and
 * Delete, Plan 9's own for it *)
let quits (keys : string list) : bool = List.mem "\017" keys || List.mem "\127" keys

(* The keys that edit a text, which the console gives as characters
 * too. With a /dev/kbd they are taken from the console all the same,
 * a key down from its character to the next tick: the console's
 * characters and the kbd's messages are two files, read by two
 * processes, and nothing says which of two things came first when one
 * is in each. A line typed at mini-drscheme's prompt in a window of
 * mini-rio's under mini-qemu, a frame there some seconds: the kbd's
 * messages of the whole line were here, its Enter with them, before the
 * line's last nine characters, which rio gives one a read; the line was
 * broken where Enter found it, and not run. In the console's
 * characters, Enter is after the line. (A letter is not a matter: what
 * is typed is the console's already. The arrows stay the kbd's: a game
 * holds them.) *)
let edits = [ "Enter"; "Backspace"; "Tab"; "Escape" ]

type 'w window = {
  make : Display.t -> 'w;
  at : 'w -> Rectangle.t;
  units : 'w -> int * int;
  show : Display.t -> 'w -> Playground.shape list -> int -> bool;
  free : 'w -> unit;
}

let square =
  (int_of_float Playground.default_width, int_of_float Playground.default_height)

let flags (caps : < Cap.argv ; Cap.stdout ; Cap.stderr ; .. >) : Playground.flags = Playground.flags_of_strings (Session.parse caps).args

(* the ticks given at once, at most: a program stopped a while (its
 * window hidden, the machine busy) does not run them all when it is back.
 * A machine too slow for the program is late at every frame: the ticks
 * owed are then most of a frame's time, and the more are given the
 * later the next frame is. With 30, cameltry under mini-qemu gave 28
 * ticks a frame and drew one frame a second (its tick is 180,000
 * instructions, plan_web.md); with fewer it draws more often and the
 * game goes slower than the clock, which a hand can follow. 8: a frame
 * of more than 133 ms, under 8 a second; the Pi 1's drops to 17 frames
 * a second owe 4. The flag late=N says another (late=30: as before).
 * old: let most = 30 *)
let most = 8

(* What says so on the picture: a thin red frame around it, on the
 * frames whose ticks were cut (the author: "maybe we should draw a
 * thin red rectangle when we are in this degenerated cap mode? so we
 * know the game is not operating at normal speed?"). Around the
 * program's screen, its middle (0, 0): the playground's 1000 by 1000,
 * or the window's pixels (old: always 1000 by 1000, two red columns
 * across a window of 1024 by 768) *)
let late_frame ((w, h) : int * int) : Playground.shape list =
  let t = 3. and w = float w and h = float h in
  [ Playground.rectangle Playground.red w t |> Playground.move 0. ((h -. t) /. 2.);
    Playground.rectangle Playground.red w t |> Playground.move 0. (-.(h -. t) /. 2.);
    Playground.rectangle Playground.red t h |> Playground.move ((w -. t) /. 2.) 0.;
    Playground.rectangle Playground.red t h |> Playground.move (-.(w -. t) /. 2.) 0. ]

(* The cursor a program asks for (Playground.cursor), written to
 * /dev/cursor (Cursor; in a window, mini-rio's, which keeps one a
 * window). Plan 9 has its arrow and no other: the hand, the I-beam and
 * the cross are drawn here, 16 by 16, a row a string: '#' black, '.'
 * white, ' ' the screen, rio's way (its Cursors). *)
let cursor ((x, y) : int * int) (rows : string list) : Cursor.t =
  let bits (c : char) : string =
    String.concat ""
      (List.map
         (fun (row : string) ->
           let half (from : int) = String.make 1 (Char.chr (List.fold_left (fun b i -> if row.[from + i] = c || row.[from + i] = '#' then b lor (0x80 lsr i) else b) 0 [ 0; 1; 2; 3; 4; 5; 6; 7 ])) in
           half 0 ^ half 8)
         rows) in
  { offset = Point.v x y; clr = bits '.'; set = bits '#' }

(* (its point the finger's tip) *)
let hand = cursor (-5, 0)
  [ "     ##         ";
    "    #..#        ";
    "    #..#        ";
    "    #..#        ";
    "    #..###      ";
    "    #..#..###   ";
    "    #..#..#..## ";
    " ## #..#..#..#.#";
    "#..##........#.#";
    "#...#..........#";
    " #.............#";
    "  #............#";
    "  #...........# ";
    "   #..........# ";
    "    #........#  ";
    "    ##########  " ]

let ibeam = cursor (-4, -7)
  ([ ".###.###.       "; " ...#...        " ] @ List.init 12 (fun _ -> "   .#.          ") @ [ " ...#...        "; ".###.###.       " ])

let cross = cursor (-7, -7)
  (List.init 6 (fun _ -> "      .#.       ")
   @ [ " ......#....... "; ".##############."; " ......#....... " ]
   @ List.init 6 (fun _ -> "      .#.       ") @ [ "                " ])

(* (no bit: nothing of it is seen) *)
let hidden : Cursor.t = { offset = Point.zero; clr = String.make 32 '\000'; set = String.make 32 '\000' }

(* (what writes the cursor: run_app's, which has the capability) *)
let setter : (Cursor.t option -> unit) ref = ref (fun (_ : Cursor.t option) -> ())

let set_cursor (c : Playground.cursor) : unit =
  !setter (match c with Playground.Arrow -> None | Playground.Hand -> Some hand | Playground.Text -> Some ibeam | Playground.Crosshair -> Some cross | Playground.Hidden -> Some hidden)

(* the window system's snarf (Snarf), the same way; before run_app, the
 * program's own text *)
let kept = ref ""
let reader : (unit -> string) ref = ref (fun () -> !kept)
let writer : (string -> unit) ref = ref (fun (s : string) -> kept := s)
let clipboard () : string = !reader ()
let set_clipboard (s : string) : unit = !writer s

let run_app (w : 'w window)
    (caps : < Cap.argv ; Cap.stdout ; Cap.stderr ; Cap.draw ; Cap.mouse ;
             Cap.keyboard ; Cap.fork ; Cap.open_out ; Cap.audio ; Cap.clock ;
             .. >)
    (flags : Playground.flags) (app : ('model, 'msg) Playground.app) : unit =
  let cli = Session.parse caps in
  (* A game makes much at each frame and keeps little (a float is a
   * block for mini-ml): the heap is let to be eight times what is
   * alive, where twice is mini-ml's runtime's rule, and its collector,
   * which copies all that is alive each time, runs a quarter as often.
   * It was a fifth of TinyWolfenstein's instructions
   * (docs/plans/plan_playground_speed.md). OCaml's own name for it. *)
  (* Not for a program that says heap=modest among its flags (or is
   * told so on its command line): one that keeps much, a document's
   * page drawn, a file read. Eight times megabytes alive is the
   * collector's two halves at their largest at once, 128 MB of a
   * board of 512 for one program (mini-page on a file of 12 KB:
   * docs/plans/bugs/ix.md, 2026-10-10). old: set for every program *)
  if List.assoc_opt "heap" flags <> Some "modest" then
  Gc.set { (Gc.get ()) with Gc.space_overhead = 700 };
  let display = Display.init caps in
  let win = ref (w.make display) in
  let show (shapes : Playground.shape list) (fps : int) : bool = w.show display !win shapes fps in
  let mouse = Mouse.init caps and keyboard = Keyboard.init caps in
  (* the keys held, where the system says them (None: only what is typed).
   * Here, before the program starts: each of these is a process
   * forked to read a file, and a fork copies the memory touched so far
   * (the kernel shares none of it). old: asked after Session.start,
   * that is after the program's init: mini-page's draws its first
   * page, tens of megabytes touched by then, copied for a process that
   * reads /dev/kbd: the two no longer fit in mini-9pi's 192 MB, and
   * the program was ended for want of a page (2026-10-10:
   * docs/plans/bugs/ix.md) *)
  let kbd = Keyboard.held caps in
  (* (a system without /dev/cursor keeps its arrow) *)
  setter := (fun (c : Cursor.t option) -> try Cursor.set caps c with Unix.Unix_error _ -> ());
  reader := (fun () -> Snarf.read caps);
  writer := Snarf.write caps;
  (* (and the clock's, which the loop below asks: the fourth) *)
  let alarm = Source.alarm caps in
  let run = Session.start app flags in
  (* the mouse: its place in the playground's units (the middle of the
   * picture is 0, 0, up is more), a button by its change *)
  let buttons = ref 0 and was : (float * float) option ref = ref None in
  let on_mouse (m : Mouse.state) : unit =
    let at = w.at !win in
    let k = float (fst (w.units !win)) /. float (Rectangle.dx at) in
    let x = float (m.pos.x - at.min.x) -. (float (Rectangle.dx at) /. 2.) and y = (float (Rectangle.dy at) /. 2.) -. float (m.pos.y - at.min.y) in
    Session.event run (Sub.EMouseMove (int_of_float (x *. k), int_of_float (y *. k)));
    (* how far it moved, too (mdx, mdy), as the playground's loop says
     * it: a game that follows the mouse only when it moves, the arrows
     * otherwise, never saw it move (the author, of TinyMissileCommand
     * on the Pi 1, 2026-10-13: "a crosshair in the middle, not moving,
     * and then the regular cursor with the arrow that was moving") *)
    (match !was with
     | Some (x0, y0) when x0 <> x *. k || y0 <> y *. k -> Session.event run (Sub.EMouseMoveBy ((x *. k) -. x0, (y *. k) -. y0))
     | _ -> ());
    was := Some (x *. k, y *. k);
    let changed (bit : int) : bool option = if m.buttons land bit <> !buttons land bit then Some (m.buttons land bit <> 0) else None in
    (match changed 1 with Some down -> Session.event run (Sub.EMouseButton down) | None -> ());
    (match changed 2 with Some down -> Session.event run (Sub.EMiddleMouseButton down) | None -> ());
    (match changed 4 with Some down -> Session.event run (Sub.ERightMouseButton down) | None -> ());
    (* the wheel: Plan 9's buttons 4 and 5, down for a notch *)
    (match changed 8 with Some true -> Session.event run (Sub.EMouseWheel 1.) | _ -> ());
    (match changed 16 with Some true -> Session.event run (Sub.EMouseWheel (-1.)) | _ -> ());
    buttons := m.buttons in
  let said = List.assoc_opt "keys" (Playground.flags_of_strings cli.args) = Some "on" in
  let down = ref [] in
  (* the keys that went down since the last tick; those whose release
   * waits for the next one (without a kbd: every key typed) *)
  let fresh = ref [] and held = ref [] in
  let on_held (m : string) : unit =
    (* old: let now = List.map key_name (Keyboard.keys m) in *)
    let now = List.filter (fun (k : string) -> not (List.mem k edits)) (List.map key_name (Keyboard.keys m)) in
    (* (the flag keys=on: each message's keys on the standard error, for
     * kernels/9pi/tests/perf/held.py, which looks for a release lost) *)
    if said then (prerr_string ("keys: " ^ String.concat "," now ^ "\n"); flush stderr);
    (* A key that went down since the last tick and is up already (a
     * tap shorter than a frame: a tenth of a second, when a frame is
     * that long) stays down until a tick has seen it: a program that
     * asks at each tick which keys are down (Playground.game) would
     * never know it was pressed. Its release is kept for after that
     * tick ([held], [release]). *)
    List.iter
      (fun (k : string) ->
        if not (List.mem k now) then
          if List.mem k !fresh then held := k :: !held else Session.event run (Sub.EKeyChanged (false, k)))
      !down;
    List.iter
      (fun (k : string) ->
        if not (List.mem k !down) then begin
          (* (down again before its release was given: it never came up) *)
          if List.mem k !held then held := List.filter (fun (h : string) -> h <> k) !held
          else Session.event run (Sub.EKeyChanged (true, k));
          fresh := k :: !fresh
        end)
      now;
    down := now in
  (* A key that edits is a tick's only key. A program asks at each
   * tick what was typed and which keys went down, and takes one of the
   * two (TinyOffice's text: what was typed, else Enter, else
   * Backspace), a key down being one press however many times it was
   * struck: right where a tick has one event, a person's hands and a
   * frame of a sixtieth of a second, wrong where the keys of some
   * frames come at once, a slow frame or a session typed by a program.
   * "Typed on mini-9pi." and Enter, on mini-9pi under QEMU: the Enter
   * in the tick of the full stop, and no line broken. So the tick is
   * given first ([tick], the loop's), when the keys since the last one
   * are a character before an edit, or an edit before anything. *)
  let typed = ref false and edited = ref false in
  let tick : (unit -> unit) ref = ref (fun () -> ()) in
  let on_keys (keys : string list) : unit =
    List.iter
      (fun (k : string) ->
        let name = key_name k in
        let edit = List.mem name edits in
        if !edited || (edit && !typed) then !tick ();
        if kbd = None || edit then begin
          Session.event run (Sub.EKeyChanged (true, name));
          held := name :: !held
        end;
        if edit then edited := true;
        if String.length k > 0 && k.[0] >= ' ' && k <> Keyboard.up && k <> Keyboard.down && k <> Keyboard.left && k <> Keyboard.right then begin
          Session.event run (Sub.ETyped k);
          typed := true
        end)
      keys in
  let release () : unit =
    List.iter (fun (name : string) -> Session.event run (Sub.EKeyChanged (false, name))) (List.rev !held);
    held := [];
    fresh := [];
    typed := false;
    edited := false in
  let resized () : unit =
    w.free !win;
    win := w.make display;
    Session.event run (Sub.EResized (w.units !win)) in
  (* (a screen other than the square: the program told at once) *)
  if w.units !win <> square then
    Session.event run (Sub.EResized (w.units !win));
  if cli.frames > 0 then begin
    (* a session played at once, then its picture, until Ctrl-Q *)
    (* (-dump-audio file: each frame's sixtieth of a second of sound
     * written to it as it is made, the samples alone, as /dev/audio
     * takes them: -dump-audio /dev/audio plays the session, the device
     * making the program wait when it is ahead; and the program ends
     * after the last frame, its picture not kept: a test's, which then
     * has its shell back) *)
    let heard = if cli.audio = "" then None else (try Some (FS.open_device_fd caps cli.audio) with Unix.Unix_error _ -> None) in
    for n = 1 to cli.frames do
      Session.frame run cli.script n (Session.time_of_frame cli n);
      (* (pulled though not written, as on the other platforms:
       * Session.hear says why) *)
      (match !Audio_source.source with
       | Some a ->
           let samples = a.pull Audio_source.frame_samples in
           (match heard with
            | Some fd -> let s = Audio_source.s16 samples in ignore (Unix.write_substring fd s 0 (String.length s))
            | None -> ())
       | None -> ())
    done;
    ignore (show (Session.view run) 0);
    let rec wait () : unit =
      if cli.audio <> "" then () else
      match Event.select [ Event.wrap (Mouse.receive mouse) (fun (m : Mouse.state) -> Mouse m); Event.wrap (Keyboard.receive keyboard) (fun (k : string list) -> Keys k) ] with
      | Keys k when quits k -> ()
      | Mouse m when m.resized -> resized (); ignore (show (Session.view run) 0); wait ()
      | Keys _ | Mouse _ | Held _ | Tick -> wait () in
    wait ()
  end
  else begin
    (* What wakes the loop for a frame: a process that sleeps and says so
     * (Plan 9 has no other way to wait for a time or a key, whichever
     * is first). It is asked each time, for the next tick's time
     * (Source.alarm), and not left to say so a hundred times a second:
     * a frame may take a tenth of a second, the wakings piled up before
     * the loop, and a key typed meanwhile waited behind them all (the
     * author, playing: "sometimes nothing is sent and then it's
     * buffered or something and send; for a game it does not feel
     * right").
     * old: let ticks = Source.timer caps 0.01 in *)
    let ask, ticks = alarm in
    let start = CapUnix.gettimeofday caps () in
    (* the ticks given so far; the frames drawn in the second that began at [since], and in the one before it *)
    let given = ref 0 and since = ref start and drawn = ref 0 and fps = ref 0 in
    (* (a sleep is counted in the kernel's ticks, a hundredth of a second,
     * and rounded up: asked a tick short of the time. A tick already
     * due, the frame having taken longer than a sixtieth of a second, is
     * not slept for: a sleep of no time gives the processor to who waits
     * for it and comes back, where the shortest sleep waited for the
     * kernel's next tick, 5 ms of each frame of a game that is late.
     * old: ask (if left > 0.010 then left -. 0.010 else 0.001)) *)
    (* The sound, when the program has one (Audio_source) and the system
     * a /dev/audio (mini-9pi's Devaudio: 16 bits, two channels, 44,100).
     * The device plays at its own pace, and a write to it waits when
     * its buffer (a third of a second) is full: so it is never given
     * more than a little ahead of the clock. What it has still to play
     * is what was written less what the time since says was played;
     * after each frame, what is missing of three frames ahead is pulled
     * and written (the playground's way with SDL's queue), or of twice
     * the last frame's time when frames are slow (a game at ten frames
     * a second is silent between two otherwise), a third of a second at
     * most. Run empty, the count starts again. *)
    let audio =
      match !Audio_source.source with
      | None -> None
      | Some a -> (try Some (a, Console.open_audio caps) with Unix.Unix_error _ -> None) in
    let written = ref 0 and playing_since = ref start and last = ref start in
    let sound (now : float) : unit =
      match audio with
      | None -> ()
      | Some (a, fd) ->
          let played = int_of_float ((now -. !playing_since) *. 44100.) in
          if played > !written then begin playing_since := now; written := 0 end;
          let queued = if played > !written then 0 else !written - played in
          let ahead = min 13230 (max Audio_source.queue_ahead (int_of_float (2. *. (now -. !last) *. 44100.))) in
          last := now;
          a.latency (float queued /. 44100.);
          if queued < ahead then begin
            let s = Audio_source.s16 (a.pull (ahead - queued)) in
            (try ignore (Unix.write_substring fd s 0 (String.length s)) with Unix.Unix_error _ -> ());
            written := !written + (ahead - queued)
          end in
    (* A program that says idle=wait among its flags (a file manager, what
     * only changes when it is used): its picture the same for half a
     * second, nothing typed or moved, it is looked at 4 times a second and
     * not 60. On mini-9pi under QEMU mini-files alone, doing nothing, took
     * 58% of the processor: nothing drawn, but an update, a view and their
     * comparison 60 times a second. Only when asked: a game may count
     * ticks through a still picture (Tetris's piece, between two falls),
     * and those ticks are not given here: what is due is one, the
     * program's time still the clock's. Its fps meter is left out, which
     * would change, and say nothing a person wants. The flag idle=spin on
     * the command line: as other programs, to compare. Not for a program
     * with work under a still picture done a slice a tick: mini-maps'
     * tiles, where there is no second domain (Plan 9), would go at 4
     * slices a second. mini-netscape's page being loaded is such work,
     * but its picture is not still then: its throbber turns. *)
    let calm =
      audio = None
      && List.assoc_opt "idle" (Playground.flags_of_strings cli.args @ flags) = Some "wait" in
    (* the frames with nothing to show, since the last that had or the last
     * input; whether the last alarm asked was the long one; whether an
     * alarm is on its way (one asking at a time: Source.alarm) *)
    let quiet = ref 0 and slept = ref false and on_its_way = ref false in
    let wake () : unit =
      if not !on_its_way then begin
        on_its_way := true;
        if calm && !quiet >= 30 then begin slept := true; ask 0.25 end
        else begin
          (* (No sleep of no time unless a tick is due, by the loop's own
           * count, its [due] below. mini-9pi's clock moves by the
           * kernel's ticks, 10 ms, and every third frame's time is a
           * multiple of 10 ms: the time left was then 10 ms give or
           * take a rounding, and when a hair above, left -. 0.010 was
           * no whole millisecond, a sleep of none. It came back at
           * once, no tick due, and was asked again until the clock
           * moved: cameltry's still title, 20 s of the board's at
           * ips=200, 1,077 million instructions where 400, or not at
           * all, by the timing alone (the page's JIT's chains of 64 or
           * 1024 instructions).
           * old: let left = start +. (float (!given + 1) /. 60.) -. now in
           * ask (if left > 0.010 then left -. 0.010 else if left > 0. then 0.001 else 0.)) *)
          let elapsed = CapUnix.gettimeofday caps () -. start in
          if int_of_float (elapsed *. 60.) > !given then ask 0.
          else begin
            let left = (float (!given + 1) /. 60.) -. elapsed in
            ask (Float.max 0.001 (left -. 0.010))
          end
        end
      end in
    let mice = Event.wrap (Mouse.receive mouse) (fun (m : Mouse.state) -> Mouse m)
    and keys = Event.wrap (Keyboard.receive keyboard) (fun (k : string list) -> Keys k)
    and clock = Event.wrap (Event.receive ticks) (fun () -> Tick) in
    let holds = match kbd with Some h -> [ Event.wrap (Keyboard.message h) (fun (m : string) -> Held m) ] | None -> [] in
    let quit = ref false and ticked = ref false in
    (* the program's picture at the last frame, for the red frame *)
    let previous : Playground.shape list ref = ref [] in
    (* The meter (the flag stats=on): every 40 frames drawn, what one
     * cost, on the standard error: the program's ticks (its update), its
     * view made, the frame shown (the platform says more of that part);
     * and the heap: what was alive at the last collection, the heap's
     * size now and at most (Gc.stat; mini-ml's, one half of two) *)
    (* (the command line's flags, not the ones the program chose to pass on) *)
    let stats = List.assoc_opt "stats" (Playground.flags_of_strings cli.args) = Some "on" in
    let most = match Option.bind (List.assoc_opt "late" (Playground.flags_of_strings cli.args)) int_of_string_opt with Some n when n > 0 -> n | _ -> most in
    let m_update = ref 0. and m_view = ref 0. and m_show = ref 0. and m_ticks = ref 0 and m_frames = ref 0 and m_since = ref start in
    let meter (update : float) (view : float) (shown : float) (ticks : int) : unit =
      m_update := !m_update +. update; m_view := !m_view +. view; m_show := !m_show +. shown; m_ticks := !m_ticks + ticks;
      incr m_frames;
      if !m_frames = 40 then begin
        let t = CapUnix.gettimeofday caps () in
        prerr_string
          (Printf.sprintf "40 frames in %.1f s, %d ticks: update %.0f ms, view %.0f ms, show %.0f ms each\n" (t -. !m_since) !m_ticks
             (!m_update *. 25.) (!m_view *. 25.) (!m_show *. 25.));
        let g : Gc.stat = Gc.stat () and mb (words : int) = float (words * (Sys.word_size / 8)) /. 1048576. in
        prerr_string (Printf.sprintf "  the heap: %.1f MB alive, %.1f MB (at most %.1f)\n" (mb g.live_words) (mb g.heap_words) (mb g.top_heap_words));
        flush stderr;
        m_update := 0.; m_view := 0.; m_show := 0.; m_ticks := 0; m_frames := 0; m_since := t
      end in
    let input (i : input) : unit =
      (* (a calm program answers at once, not at the end of its long sleep) *)
      (match i with
       | Tick -> ()
       | _ -> if calm then begin quiet := 0; ticked := true end);
      match i with
      | Keys k when quits k -> quit := true
      | Keys k -> on_keys k
      | Held m -> on_held m
      | Mouse m ->
          if m.resized then resized ();
          on_mouse m
      | Tick -> on_its_way := false; ticked := true in
    (* What waits, taken without waiting: the keys and the mouse, before
     * a frame is drawn. The threads are cooperative: what a source has
     * read is given by its thread, which runs when this one lets it
     * (yield); only then is there something to take. *)
    let rec pending (e : input Event.event) : unit =
      Thread.yield ();
      match Event.poll e with Some i -> input i; pending e | None -> () in
    (* (a tick before its time, for [on_keys]: the next is not given
     * sooner for it, the ticks due being counted from [given]) *)
    tick := (fun () -> incr given; Session.frame run None !given (start +. (float !given /. 60.)); release ());
    wake ();
    let rec loop () : unit =
      input (Event.select ([ mice; keys; clock ] @ holds));
      pending keys;
      List.iter pending holds;
      pending mice;
      if !ticked && not !quit then begin
        ticked := false;
        let now = CapUnix.gettimeofday caps () in
        let due = int_of_float ((now -. start) *. 60.) - !given in
        (* (a calm program after its long sleep: one, and it is not late) *)
        let due =
          if !slept && due > 1 then begin given := !given + due - 1; 1 end else due in
        slept := false;
        (* (more than [most]: the others are not owed any more) *)
        let cut = due > most in
        if cut then given := !given + (due - most);
        let due = min due most in
        for tick = 1 to due do
          ignore tick;
          incr given;
          (* A tick's time is its own, a sixtieth of a second after the
           * one before, not the time the ticks due were all given at:
           * what is given at once is several updates, and the Gui
           * knows one from the next by its time (a click is one
           * update's: a menu opened by the first was closed by the
           * second, mini-office's on mini-9pi and on Linux).
           * old: Session.frame run None !given now *)
          Session.frame run None !given (start +. (float !given /. 60.));
          release ()
        done;
        sound now;
        if due > 0 then begin
          (* (a frame like the one before is not drawn, but counted: the
           * frames a second say how fast the game goes, and a game whose
           * picture stays most of the time, Tetris between two falls of
           * its piece, said 4 where it was making 60 (the author: "tetris
           * still display 4 fps"); the meter has the drawn ones only.
           * old: if did then incr drawn) *)
          let t1 = if stats then CapUnix.gettimeofday caps () else 0. in
          let shapes = Session.view run in
          (* (the red frame only on a picture that changed: a program
           * whose picture is the very list of the frame before is
           * still, late only for having drawn it. Else the red frame
           * kept itself: drawn, a frame took 250 ms, the next was late,
           * one without it was another picture, drawn again: mini-
           * netscape on a page at rest, every frame drawn under QEMU.
           * old: if cut then shapes @ late_frame else shapes) *)
          let still = shapes == !previous in
          previous := shapes;
          let shapes = if cut && not still then shapes @ late_frame (w.units !win) else shapes in
          let t2 = if stats then CapUnix.gettimeofday caps () else 0. in
          (* (-1: no meter: Session.fps_counter's callers) *)
          let did = show shapes (if calm then -1 else !fps) in
          if did then quiet := 0 else incr quiet;
          incr drawn;
          if stats && did then meter (t1 -. now) (t2 -. t1) (CapUnix.gettimeofday caps () -. t2) due;
          if now -. !since >= 1. then (fps := !drawn; drawn := 0; since := now)
        end;
        wake ()
      end;
      if not !quit then loop () in
    loop ();
    (* (the arrow again, for what the window shows next) *)
    set_cursor Playground.Arrow
  end
