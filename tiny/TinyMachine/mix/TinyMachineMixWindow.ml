(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineMixWindow.mli *)

type caps = < Cap.draw; Cap.mouse; Cap.keyboard; Cap.fork; Cap.clock >

(* rows loaded at once: a message to the draw device is not long, and a
 * band is also what is compared with the screen shown *)
let rows = 8

type t = {
  display : Display.t;
  mutable view : Display.image;
  picture : Display.image;
  mouse : Mouse.t;
  keyboard : Keyboard.t;
  tick : unit Event.event;
  (* the screen's bytes as they were shown, and its rows' red, green and
   * blue, a band's *)
  shown : Bytes.t;
  band : Bytes.t;
  mutable all : bool;
  (* the key bytes given to the machine's console so far *)
  mutable given : int;
  mutable frame : float;
  now : unit -> float;
}

let open_ (caps : < caps; .. >) : t =
  let display = Display.init caps in
  let w = TinyMachineDevices.width and h = TinyMachineDevices.height in
  { display; view = Display.screen display;
    picture =
      Display.alloc display (Rectangle.v 0 0 w h) "r8g8b8" ~repl:false
        Display.black;
    mouse = Mouse.init caps; keyboard = Keyboard.init caps;
    tick = Event.receive (Source.timer caps 0.02);
    shown = Bytes.make (w * h) '\000'; band = Bytes.create (3 * w * rows);
    all = true; given = 0; frame = 0.; now = CapUnix.gettimeofday caps }

let redraw (w : t) : unit = w.all <- true
let given (w : t) : int = w.given

(* a key's bytes for the machine: the arrows 128 to 131 (up, down, left,
 * right), as on the other hosts; others of more than a byte dropped *)
let key_bytes (k : string) : string =
  if k = Keyboard.up then "\128"
  else if k = Keyboard.down then "\129"
  else if k = Keyboard.left then "\130"
  else if k = Keyboard.right then "\131"
  else if String.length k = 1 && Char.code k.[0] < 128 then k
  else ""

(* the band of rows from y: whether the machine's screen differs from
 * what was shown there *)
let changed (w : t) (mem : TinyMachineCPU.memory) (y : int) (n : int) : bool =
  let from = y * TinyMachineDevices.width
  and last = (y + n) * TinyMachineDevices.width in
  let rec go i =
    i < last
    && (Bigarray.Array1.unsafe_get mem (TinyMachineDevices.screen + i)
        <> Bytes.unsafe_get w.shown i
        || go (i + 1)) in
  go from

(* the bands that changed (all of them after a [redraw]), each through
 * the 256 colours into the picture, then drawn in the window: the rows
 * from the first band changed to the last.
 * opti: only those rows drawn. The draw device converts each pixel
 * drawn into the screen's format, about 2 s for the whole picture
 * under QEMU (Pi 2); a frame where square's clock changed went from
 * 260-930 ms to 47-110 ms, most of it now the comparison (32 ms).
 * old: Draw.draw w.view (Rectangle.add (Rectangle.v 0 0 width height)
 *        w.view.r.min) w.picture None Point.zero *)
let show (w : t) (mem : TinyMachineCPU.memory) : unit =
  let width = TinyMachineDevices.width
  and height = TinyMachineDevices.height in
  let top = ref height and bottom = ref 0 in
  let y = ref 0 in
  while !y < height do
    let n = min rows (height - !y) in
    if w.all || changed w mem !y n then begin
      top := min !top !y; bottom := !y + n;
      for i = 0 to (n * width) - 1 do
        let p = (!y * width) + i in
        let c =
          Bigarray.Array1.unsafe_get mem (TinyMachineDevices.screen + p) in
        Bytes.unsafe_set w.shown p c;
        (* (r8g8b8 is a 24-bit word from its high byte down, so in memory
         * its bytes are blue, green, red) *)
        let k = 3 * Char.code c in
        Bytes.unsafe_set w.band (3 * i) TinyMachineDevices.colours.[k + 2];
        Bytes.unsafe_set w.band ((3 * i) + 1)
          TinyMachineDevices.colours.[k + 1];
        Bytes.unsafe_set w.band ((3 * i) + 2) TinyMachineDevices.colours.[k]
      done;
      Display.load_sub w.picture (Rectangle.v 0 !y width (!y + n)) w.band 0
        (3 * n * width)
    end;
    y := !y + n
  done;
  if !top < !bottom then begin
    w.all <- false;
    Draw.draw w.view
      (Rectangle.add (Rectangle.v 0 !top width !bottom) w.view.r.min)
      w.picture None (Point.v 0 !top);
    Display.flush w.display
  end

let poll (w : t) (mc : TinyMachineDevices.machine) : unit =
  let moved (m : Mouse.state) : unit =
    if m.resized then begin
      w.view <- Display.screen w.display; w.all <- true
    end;
    (* (Plan 9's buttons are the machine's: 1 left, 2 middle, 4 right;
     * mouse_set keeps the place on the screen) *)
    TinyMachineDevices.mouse_set mc.mouse
      (m.pos.x - w.view.r.min.x) (m.pos.y - w.view.r.min.y) m.buttons in
  let typed (ks : string list) : unit =
    let b = String.concat "" (List.map key_bytes ks) in
    w.given <- w.given + String.length b;
    TinyMachineDevices.console_type mc.cons b in
  (* the mouse, the keys or the tick, whichever comes first: waited for,
   * since mini-ml's threads read the mouse and the keys only when the
   * program waits; then what else is there already *)
  Event.select [
    Event.wrap (Mouse.receive w.mouse) moved;
    Event.wrap (Keyboard.receive w.keyboard) typed;
    Event.wrap w.tick (fun () -> ());
  ];
  let rec more () : unit =
    match Event.poll (Mouse.receive w.mouse) with
    | Some m -> moved m; more ()
    | None -> (
        match Event.poll (Keyboard.receive w.keyboard) with
        | Some ks -> typed ks; more ()
        | None ->
            (match Event.poll w.tick with Some () -> more () | None -> ())) in
  more ();
  let now = w.now () in
  if now -. w.frame >= 0.1 then begin
    w.frame <- now;
    show w mc.cpu.mem
  end
