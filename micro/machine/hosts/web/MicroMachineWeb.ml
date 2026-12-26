(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-machine in a web page: the shared machine (../Machine.ml),
 * compiled to JavaScript by js_of_ocaml, with this host's pieces, as
 * t-IX's TinyMachineWeb is tiny-machine's. The page (docs/u-ix.html,
 * or MicroMachineWeb.html, which ../../../micro-machine -web dir puts
 * in a directory) has a canvas, id screen, and may have a pre, console,
 * and a line, status.
 *
 * The page does not boot u-IX: the boot compiles the system's modules,
 * 840 million instructions, seconds on a host and most of a minute
 * here. It resumes a booted u-IX instead, the state micro-machine -save
 * wrote at the end of the boot's input (Machine.state), with the disk
 * as it was then: the page's variable, micro_machine = { state: ...,
 * disk: ... }, or the address's (?state=state.gz&disk=disk.gz), else
 * state.gz and disk.gz beside the page. A name that ends in .gz (before
 * a ?v=1, if any) is undone by the browser (DecompressionStream). The
 * disk is kept by the browser (IndexedDB): what is written to it is
 * there at the next visit, unless the page's disk changed since, a new
 * u-IX (the kept disk below). The resumed state can take a disk it did
 * not boot with: u-IX's Files keeps nothing of the disk in memory.
 *
 * The machine runs in slices, one a frame of the browser's, while it
 * has work; when it waits for an event, Display's wait, its device
 * raises Machine.Pause, which takes it back to before the instruction
 * that asked, and the next frame asks again: an event of the page's,
 * or the time asked for passed, lets it go on.
 *
 * A slice's instructions are run by the JIT (jit/MicroMachineJitJs.mli)
 * where it can: the runs reached often, as JavaScript functions; the
 * rest by Machine.step. ?jit=0 in the address runs the interpreter
 * alone, to compare. Under node the boot and the speed session take
 * 23 s with it, 61 s without (micro/tests/web_bench.sh).
 *
 * The keys go to the machine once the screen has the focus (a click on
 * it). The mouse's buttons are the machine's, 1 left, 2 middle, 4
 * right, as Plan 9's; a browser's are 1 left, 2 right, 4 middle. As in
 * tiny-machine-window on a Mac, an Option-click is the middle button,
 * which runs a phrase, and a Command-click the right one. The wheel is
 * the button 8 (up) or 16 (down) pressed and let go, its steps added up
 * until the machine asks for an event: however far the swipe, u-IX
 * draws once, and not a screen for each line.
 *
 * The network's other end is the page: the peer both hosts share
 * (../../peer/Peer.ml), given what a page can do, which is no socket.
 * Every name is 10.0.0.1, as with micro-machine -net dir, so every
 * request is the peer's proxy's, which the host fetches: an https URL
 * by the browser, from the sites that allow a page to (Wikipedia's
 * REST API does: wp OCaml); an http one, whose target is a path, from
 * the files of www/ beside the state (?www= or the page's www:), the
 * copies kept that -net dir answers with in the tests. The peer wants
 * its answer at once, so the fetch is XMLHttpRequest's synchronous
 * one, the page still while it lasts. The wait for a packet is a pause,
 * as the events' wait is.
 *
 * The speaker's samples are played by Web Audio, once a key or a click
 * let the page make a sound (hear).
 *
 * dropped: against the Unix host (../unix/), the connections relayed
 * (-net-out), -t, -count, -save and the text form of an image.
 *)

module Js = Js_of_ocaml.Js
module U = Js_of_ocaml.Js.Unsafe

let call o name args = U.meth_call o name args
let str s = U.inject (Js.string s)
let get o name = U.get o (Js.string name)
let document = get U.global "document"
let element id = call document "getElementById" [| str id |]
let present e = Js.Opt.test (Obj.magic e : U.any Js.opt)
let listen o name f =
  ignore
    (call o "addEventListener" [| str name; U.inject (Js.wrap_callback f) |])
let now () : float =
  Js.float_of_number (call (get U.global "performance") "now" [||])

let status (s : string) : unit =
  let e = element "status" in
  if present e then U.set e (Js.string "textContent") (Js.string s)

(*****************************************************************************)
(* The console: the machine's bytes, the system's log among them *)
(*****************************************************************************)

(* the last [kept] bytes *)
let kept : int = 20000
let text = Buffer.create 1024
let text_changed = ref false

let put (c : char) : unit =
  if c <> '\r' then Buffer.add_char text c;
  if Buffer.length text > 2 * kept then begin
    let last = Buffer.sub text (Buffer.length text - kept) kept in
    Buffer.clear text;
    Buffer.add_string text last
  end;
  text_changed := true

let show_text () : unit =
  let e = element "console" in
  if !text_changed && present e then begin
    text_changed := false;
    U.set e (Js.string "textContent") (Js.bytestring (Buffer.contents text));
    U.set e (Js.string "scrollTop") (get e "scrollHeight")
  end

(*****************************************************************************)
(* The screen: a canvas *)
(*****************************************************************************)

(* A canvas's pixel is four bytes, red, green, blue and how opaque: as
 * one word of 32 bits (the browsers' machines being little-endian), a
 * byte of the machine's screen, 3-3-2 (Display.rgb_of), is one store *)
let palette : int array =
  let level (v : int) (bits : int) : int = v * 255 / ((1 lsl bits) - 1) in
  Array.init 256 (fun p ->
      (255 lsl 24)
      lor (level (p land 3) 2 lsl 16)
      lor (level ((p lsr 2) land 7) 3 lsl 8)
      lor level (p lsr 5) 3)

type screen = {
  context : U.any;
  picture : U.any;
  words : U.any;
  mutable fresh : bool;  (* words has a screen not drawn yet *)
}

let screen_open (canvas : U.any) (m : Machine.t) : screen =
  U.set canvas (Js.string "width") m.width;
  U.set canvas (Js.string "height") m.height;
  let context = call canvas "getContext" [| str "2d" |] in
  let picture =
    call context "createImageData" [| U.inject m.width; U.inject m.height |]
  in
  let words =
    U.new_obj (get U.global "Uint32Array")
      [| U.inject (get (get picture "data") "buffer") |]
  in
  { context; picture; words; fresh = false }

(* The screen at the address a, put in words at once: the machine goes
 * on and may draw there, or move it, before the frame's end, when
 * screen_draw() gives it to the canvas.
 *
 * opti: from the memory's own Uint8Array to words. Through a string,
 * which js_of_ocaml makes of pieces of 1,024 characters and reads one
 * at a time, this was 45% of the page's time while a game ran, said by
 * Chrome's profiler to be caml_call_gen's, in which frame() is inlined.
 * old: words.(i) <- palette.(Char.code pixels.[i]), pixels a string *)
let screen_show (s : screen) (m : Machine.t) (a : int) : unit =
  let mem : U.any =
    Obj.magic (Js_of_ocaml.Typed_array.Bytes.to_uint8Array m.mem) in
  for i = 0 to (m.width * m.height) - 1 do
    U.set s.words i (Array.unsafe_get palette (U.get mem (a + i)))
  done;
  s.fresh <- true

let screen_draw (s : screen) : unit =
  if s.fresh then begin
    s.fresh <- false;
    ignore
      (call s.context "putImageData"
         [| U.inject s.picture; U.inject 0; U.inject 0 |])
  end

(*****************************************************************************)
(* The speaker: Web Audio *)
(*****************************************************************************)

(* The page's AudioContext, made at the first key or click: a browser
 * plays no sound before the user did something. *)
let audio : U.any option ref = ref None

(* When the next samples play, on the AudioContext's clock, in s. *)
let next = ref 0.

let defined (v : U.any) : bool =
  Js.Optdef.test (Obj.magic v : U.any Js.optdef) && present v

(* The AudioContext made, if the browser has one; called in a key's or
 * a click's handler. *)
let audio_on () : unit =
  let make = get U.global "AudioContext" in
  if !audio = None && defined make then
    audio := Some (U.new_obj make [||])

(* The samples (signed bytes, Speaker.rate a second) played after those
 * given before, or at once when those are done. Machine.millis stays
 * the page's own clock, which goes as fast as the AudioContext's, so
 * the queue here stays as long as the machine thinks. Before the first
 * key or click, the samples are dropped. *)
let hear (samples : string) : unit =
  match !audio with
  | None -> ()
  | Some ctx ->
      let n = String.length samples in
      let b =
        call ctx "createBuffer" [| U.inject 1; U.inject n; U.inject 8000 |]
      in
      let data = call b "getChannelData" [| U.inject 0 |] in
      String.iteri
        (fun i c ->
          let v = Char.code c in
          let v = if v >= 128 then v - 256 else v in
          U.set data i (Js.number_of_float (float_of_int v /. 128.)))
        samples;
      let source = call ctx "createBufferSource" [||] in
      U.set source (Js.string "buffer") b;
      ignore (call source "connect" [| U.inject (get ctx "destination") |]);
      let t = max (Js.float_of_number (get ctx "currentTime")) !next in
      ignore (call source "start" [| U.inject (Js.number_of_float t) |]);
      next := t +. (float_of_int n /. 8000.)

(*****************************************************************************)
(* The keys and the mouse: the machine's events *)
(*****************************************************************************)

let queue : Machine.event Queue.t = Queue.create ()

(* The mouse as last given: its place, its buttons; and how far the
 * wheel turned since, in lines, down or (negative) up *)
let x = ref 0 and y = ref 0 and buttons = ref 0
let wheel = ref 0.

(* The wheel's whole lines made an event, and its release: 8 or 16,
 * and 32 for each line after the first (u-IX's Input) *)
let turn_wheel () : unit =
  let lines = truncate !wheel in
  if lines <> 0 then begin
    wheel := !wheel -. float_of_int lines;
    let button = if lines < 0 then 8 else 16 in
    let more = 32 * (abs lines - 1) in
    Queue.add (Machine.Mouse (!x, !y, !buttons lor button lor more)) queue;
    Queue.add (Machine.Mouse (!x, !y, !buttons)) queue
  end

(* when the wait asked for ends, while the machine waits *)
let deadline : float option ref = ref None

(* The machine's wait, which a page cannot do: an event queued, the
 * time out when it is past, else a pause until a frame after. *)
let wait (ms : int) : Machine.event =
  if Queue.is_empty queue then turn_wheel ();
  if not (Queue.is_empty queue) then begin
    deadline := None;
    Queue.pop queue
  end
  else
    match !deadline with
    | Some t when now () >= t ->
        deadline := None;
        Machine.Timeout
    | Some _ -> raise Machine.Pause
    | None ->
        deadline :=
          Some (if ms = 0 then infinity else now () +. float_of_int ms);
        raise Machine.Pause

(* Whether ^C was typed while a command runs, between two frames: every one
 * is taken from the queue, since the key held is typed again and
 * again. *)
let stopped () : bool =
  let found = ref false in
  for _i = 1 to Queue.length queue do
    match Queue.pop queue with
    | Machine.Key 3 -> found := true
    | e -> Queue.add e queue
  done;
  !found

(* a key's byte: the arrows 128 to 131 (up, down, left, right), as
 * u-IX's Desktop reads them; control with a letter its control
 * character *)
let key_byte (e : U.any) : int option =
  let key = Js.to_string (get e "key") in
  match key with
  | "Enter" -> Some 10
  | "Backspace" -> Some 8
  | "Tab" -> Some 9
  | "Escape" -> Some 27
  | "Delete" -> Some 127
  | "ArrowUp" -> Some 128
  | "ArrowDown" -> Some 129
  | "ArrowLeft" -> Some 130
  | "ArrowRight" -> Some 131
  | _ when String.length key = 1 && Char.code key.[0] < 127 ->
      let c = Char.code key.[0] in
      if Js.to_bool (get e "metaKey") then None
      else if Js.to_bool (get e "ctrlKey") then Some (c land 31)
      else Some c
  | _ -> None

let listen_input (canvas : U.any) (m : Machine.t) : unit =
  listen canvas "keydown" (fun e ->
      match key_byte e with
      | Some b ->
          Queue.add (Machine.Key b) queue;
          ignore (call e "preventDefault" [||])
      | None -> ());
  let release (b : int) : unit = Queue.add (Machine.Release b) queue in
  listen canvas "keyup" (fun e -> Option.iter release (key_byte e));
  (* the keys go to another part of the browser, which will not say here
   * that an arrow was let go *)
  listen canvas "blur" (fun _ -> List.iter release [ 128; 129; 130; 131 ]);
  let int_of o name : int = truncate (Js.float_of_number (get o name)) in
  (* the place in the canvas's own pixels, which the page may show
   * smaller *)
  let moved e =
    let scaled v shown full = if shown > 0 then v * full / shown else v in
    x := scaled (int_of e "offsetX") (int_of canvas "clientWidth") m.width;
    y := scaled (int_of e "offsetY") (int_of canvas "clientHeight") m.height;
    let b = int_of e "buttons" in
    let b =
      (b land 1) lor (if b land 2 <> 0 then 4 else 0)
      lor if b land 4 <> 0 then 2 else 0
    in
    let b =
      if b = 1 && Js.to_bool (get e "altKey") then 2
      else if b = 1 && Js.to_bool (get e "metaKey") then 4
      else b
    in
    buttons := b;
    Queue.add (Machine.Mouse (!x, !y, b)) queue;
    ignore (call e "preventDefault" [||])
  in
  List.iter (fun name -> listen canvas name moved)
    [ "mousemove"; "mousedown"; "mouseup" ];
  (* a trackpad gives many small moves: a line each 16 pixels, a line's
   * height, so that the text follows the fingers; or each line when the
   * browser counts in lines *)
  listen canvas "wheel" (fun e ->
      let dy = Js.float_of_number (get e "deltaY") in
      wheel := !wheel +. if int_of e "deltaMode" = 0 then dy /. 16. else dy;
      ignore (call e "preventDefault" [||]));
  listen canvas "mousedown" (fun _ -> ignore (call canvas "focus" [||]));
  List.iter (fun name -> listen canvas name (fun _ -> audio_on ()))
    [ "keydown"; "mousedown" ];
  listen canvas "contextmenu" (fun e -> ignore (call e "preventDefault" [||]))

(*****************************************************************************)
(* The network: the wire's other end is the page *)
(*****************************************************************************)

(* A URL's answer as HTTP's, its status and its Content-Type before its
 * bytes; "" if it cannot be had (no network, or a site that does not
 * allow a page to read it, CORS). x-user-defined gives the bytes as
 * they are, each the character 0xF700 + the byte above 127. *)
let http_get (url : string) : string =
  let x = U.new_obj (get U.global "XMLHttpRequest") [||] in
  try
    ignore (call x "open" [| str "GET"; str url; U.inject Js._false |]);
    ignore
      (call x "overrideMimeType"
         [| str "text/plain; charset=x-user-defined" |]);
    ignore (call x "send" [||]);
    let code : int = get x "status" in
    if code = 0 then ""
    else begin
      let t = get x "responseText" in
      let n : int = get t "length" in
      let body =
        String.init n (fun i ->
            Char.chr ((call t "charCodeAt" [| U.inject i |] : int) land 0xff))
      in
      let kind : Js.js_string Js.t Js.opt =
        call x "getResponseHeader" [| str "content-type" |]
      in
      Printf.sprintf "HTTP/1.0 %d %s\r\n" code
        (Js.to_string (get x "statusText"))
      ^ Js.Opt.case kind (fun () -> "")
          (fun k -> "Content-Type: " ^ Js.to_string k ^ "\r\n")
      ^ "\r\n" ^ body
    end
  with _ -> ""

(* The peer's fetch: an absolute URL by the browser; a path, the target
 * of an http request, from www's copies, by its last part, as Peer's
 * kept does (index.html for a directory's) *)
let fetch_for (www : string) (target : string) : string =
  if String.length target > 0 && target.[0] = '/' then begin
    let t = List.hd (String.split_on_char '?' target) in
    let parts = String.split_on_char '/' t in
    let name = List.nth parts (List.length parts - 1) in
    http_get (www ^ if name = "" then "index.html" else name)
  end
  else http_get target

(* when the wait for a packet ends, while the machine waits *)
let net_deadline : float option ref = ref None

let attach_network (m : Machine.t) (www : string) : unit =
  let p =
    Peer.create
      (Peer.host
         (fun _ _ -> None)
         (fun _ -> "10.0.0.1")
         (fetch_for www)
         (fun _ -> ())
         false
         (fun _ -> None)
         false
         (fun _ -> ()))
  in
  m.send <- Peer.send p;
  (* the packet, or, when none came, a pause until the time asked for
   * has passed; then none *)
  m.receive <-
    (fun ms ->
      let s = Peer.receive p 0 in
      if s <> "" || ms = 0 then begin
        net_deadline := None;
        s
      end
      else
        match !net_deadline with
        | Some t when now () >= t ->
            net_deadline := None;
            ""
        | Some _ -> raise Machine.Pause
        | None ->
            net_deadline := Some (now () +. float_of_int ms);
            raise Machine.Pause)

(*****************************************************************************)
(* The run, a slice a frame *)
(*****************************************************************************)

(* the most a frame gives the machine, in ms *)
let budget : float = 12.

(* k instructions or so, by the JIT (jit/MicroMachineJitJs.mli) where it
 * can, else by Machine.step; the JIT asked at the start and after a
 * step that jumped, where its blocks start (as tiny-machine's ticks);
 * the instructions run *)
let regs : int array = Array.make 4 0

let slice (m : Machine.t) (k : int) : int =
  let n = ref 0 and ask = ref true in
  while !n < k do
    let ran =
      if not !ask then 0
      else begin
        regs.(0) <- m.pc; regs.(1) <- m.sp; regs.(2) <- m.fp;
        regs.(3) <- m.floor;
        let r = MicroMachineJitJs.run m.mem regs (Machine.most m (k - !n)) in
        if r > 0 then begin
          m.pc <- regs.(0); m.sp <- regs.(1); m.fp <- regs.(2);
          Machine.ran m r
        end;
        r
      end in
    if ran > 0 then n := !n + ran
    else begin
      let pc = m.pc in
      Machine.step m;
      incr n;
      ask := m.pc <> pc + 4 && m.pc <> pc + 8
    end
  done;
  !n

(* The browser's speed, in instructions a second, as tiny-machine's
 * page measures it (TinyMachineDevices.host_speed): a loop of four (a
 * load, an addition, a store, a jump) run by the machine alone (by the
 * JIT, by [slice], when there is one), the best of its slices of 20 ms
 * in 150 ms (the first ones slower, while the browser compiles). u-IX's
 * clock is the browser's and a frame runs what fits in [budget], so the
 * page needs no rate: the measure is only said, at the start. *)
let host_speed (jit : bool) : int =
  let word op x = (x lsl 8) lor Opcode.code op in
  let image = Bytes.make 64 '\000' in
  let put a w = Bytes.set_int32_le image a (Int32.of_int w) in
  (* (the word at 4 is the entry) *)
  put 4 16;
  List.iteri (fun i w -> put (16 + (4 * i)) w)
    [ word Opcode.Global 48; word Opcode.Add 2; word Opcode.Setglobal 48;
      word Opcode.Jump (-3) ];
  let m = Machine.create 1 (Bytes.to_string image) false in
  let start = now () and best = ref 0. in
  while now () -. start < 150. do
    let t0 = now () and n = ref 0 in
    while now () -. t0 < 20. do
      if jit then n := !n + slice m 10_000
      else begin
        for _i = 1 to 10_000 do Machine.step m done;
        n := !n + 10_000
      end
    done;
    let r = float_of_int !n *. 1000. /. (now () -. t0) in
    if r > !best then best := r
  done;
  int_of_float !best

(* host_speed's, said in the status line until the machine's own speed *)
let loop_said : string ref = ref ""

let run (m : Machine.t) (canvas : U.any) (jit : bool) : unit =
  let s = screen_open canvas m in
  m.put <- put;
  m.say <- (fun msg -> String.iter put msg);
  m.show <- screen_show s m;
  Machine.show_again m;
  m.wait <- wait;
  m.stopped <- stopped;
  (* the clock: Date.now's ms since 1970, from 2000 *)
  m.time <-
    (fun () ->
      let ms = Js.float_of_number (call (get U.global "Date") "now" [||]) in
      int_of_float (ms /. 1000.) - 946684800);
  (* the speaker: its samples to Web Audio, its clock from the page's
   * start *)
  m.hear <- hear;
  let now () : float =
    Js.float_of_number (call (get U.global "Date") "now" [||]) in
  let start = now () in
  m.millis <- (fun () -> int_of_float (now () -. start));
  listen_input canvas m;
  ignore (call canvas "focus" [||]);
  status ("Running. Click the screen to type in it. " ^ !loop_said);
  (* the instructions run in the last second and the time they took,
   * for the status: its speed when it works, not its waits *)
  let count = ref 0 and busy = ref 0. and since = ref (now ()) in
  let rec frame _ =
    let start = now () in
    let running =
      try
        while now () -. start < budget do
          if jit then count := !count + slice m 10000
          else begin
            for _i = 1 to 10000 do Machine.step m done;
            count := !count + 10000
          end
        done;
        true
      with
      | Machine.Pause -> true
      | Machine.Stop n ->
          status
            (Printf.sprintf
               "u-IX stopped (%d); reload the page to start it again" n);
          false
    in
    busy := !busy +. (now () -. start);
    screen_draw s;
    show_text ();
    if running then begin
      if start -. !since > 1000. then begin
        if !count >= 1_000_000 then
          status
            (Printf.sprintf "Running at %.0f million instructions a second."
               (float_of_int !count /. !busy /. 1000.));
        count := 0;
        busy := 0.;
        since := start
      end;
      ignore
        (call U.global "requestAnimationFrame"
           [| U.inject (Js.wrap_callback frame) |])
    end
  in
  frame ()

(*****************************************************************************)
(* The kept disk *)
(*****************************************************************************)

(* The browser's IndexedDB keeps the disk, under the page's disk's name,
 * with the digest of the page's disk it grew from: a disk kept from
 * another u-IX (a new one published since) is not taken, its system's
 * files not the state's. Written, it is kept again within 2 s, and when
 * the page is left. *)

let set o name v = U.set o (Js.string name) v
let wrap f = U.inject (Js.wrap_callback f)
let store = "disks"

(* the database; None when the browser keeps nothing (a private window) *)
let kept_open (k : U.any option -> unit) : unit =
  match Js.Optdef.to_option (get U.global "indexedDB" : U.any Js.Optdef.t) with
  | None -> k None
  | Some idb ->
      let r = call idb "open" [| str "micro-machine"; U.inject 1 |] in
      set r "onupgradeneeded"
        (wrap (fun _ ->
             ignore
               (call (get r "result") "createObjectStore" [| str store |])));
      set r "onsuccess" (wrap (fun _ -> k (Some (get r "result"))));
      set r "onerror" (wrap (fun _ -> k None))

let kept_store db (mode : string) =
  call (call db "transaction" [| str store; str mode |]) "objectStore"
    [| str store |]

(* the kept disk under key: the digest it grew from, its bytes *)
let kept_get db (key : string) (k : (string * string) option -> unit) : unit =
  let r = call (kept_store db "readonly") "get" [| str key |] in
  set r "onsuccess"
    (wrap (fun _ ->
         match Js.Optdef.to_option (get r "result" : U.any Js.Optdef.t) with
         | None -> k None
         | Some v ->
             let disk = get v "disk" in
             k (Some (Js.to_string (get v "digest"),
                      Js_of_ocaml.Typed_array.String.of_uint8Array disk))));
  set r "onerror" (wrap (fun _ -> k None))

(* m's disk: the kept one if it grew from the page's disk d (reset: d,
 * the kept one dropped), then kept as it is written; k told whether it
 * is the kept one *)
let keep (m : Machine.t) (key : string) (d : string) (reset : bool)
    (k : bool -> unit) : unit =
  let digest = Digest.to_hex (Digest.string d) in
  m.disk <- Bytes.of_string d;
  kept_open (function
    | None -> k false
    | Some db ->
        kept_get db key (fun kept ->
            let taken =
              match kept with
              | Some (from, disk) when from = digest && not reset ->
                  m.disk <- Bytes.of_string disk;
                  true
              | _ -> false
            in
            let dirty = ref reset in
            m.written <- (fun _ -> dirty := true);
            (* the put copies the bytes at once (structured clone) *)
            let save _ =
              if !dirty then begin
                dirty := false;
                let disk = Js_of_ocaml.Typed_array.Bytes.to_uint8Array m.disk in
                let v =
                  U.obj [| ("digest", str digest); ("disk", U.inject disk) |]
                in
                ignore
                  (call (kept_store db "readwrite") "put"
                     [| U.inject v; str key |])
              end
            in
            save ();
            ignore (call U.global "setInterval" [| wrap save; U.inject 2000 |]);
            listen document "visibilitychange" save;
            k taken))

(*****************************************************************************)
(* The page's files *)
(*****************************************************************************)

(* a response's body, its bytes counted in the status line as they come
 * (the state is 7.6 MB, seconds on a slow line): of the total when the
 * server says it (Content-Length) *)
let counted (name : string) response =
  let total =
    Js.Opt.to_option
      (call (get response "headers") "get" [| str "content-length" |])
  in
  let mb (n : int) = Printf.sprintf "%.1f" (float n /. 1e6) in
  let n = ref 0 in
  let transform chunk controller =
    n := !n + get chunk "byteLength";
    status
      (match total with
       | Some t ->
           Printf.sprintf "loading %s: %s of %s MB" name (mb !n)
             (mb (int_of_string (Js.to_string t)))
       | None -> Printf.sprintf "loading %s: %s MB" name (mb !n));
    ignore (call controller "enqueue" [| U.inject chunk |])
  in
  call (get response "body") "pipeThrough"
    [| U.inject
         (U.new_obj (get U.global "TransformStream")
            [| U.inject
                 (U.obj
                    [| ("transform", U.inject (Js.wrap_callback transform)) |])
            |]) |]

(* a file's bytes, uncompressed when its name ends in .gz; k with None
 * if it cannot be had *)
let fetch (name : string) (k : string option -> unit) : unit =
  let failed _ = k None in
  let gz =
    Filename.check_suffix (List.hd (String.split_on_char '?' name)) ".gz"
  in
  let got response =
    if not (Js.to_bool (get response "ok")) then k None
    else begin
      let body = counted (Filename.basename name) response in
      let body =
        if gz then
          call body "pipeThrough"
            [| U.inject
                 (U.new_obj (get U.global "DecompressionStream")
                    [| str "gzip" |]) |]
        else body
      in
      let response = U.new_obj (get U.global "Response") [| U.inject body |] in
      let bytes b =
        k (Some (Js_of_ocaml.Typed_array.String.of_arrayBuffer b)) in
      ignore
        (call (call response "arrayBuffer" [||]) "then"
           [| U.inject (Js.wrap_callback bytes);
              U.inject (Js.wrap_callback failed) |])
    end
  in
  ignore
    (call (call U.global "fetch" [| str name |]) "then"
       [| U.inject (Js.wrap_callback got);
          U.inject (Js.wrap_callback failed) |])

let () =
  let search =
    U.new_obj (get U.global "URLSearchParams")
      [| U.inject (get (get U.global "location") "search") |]
  in
  let text v =
    Js.Opt.to_option
      (Js.Opt.map (Js.Opt.option (Js.Optdef.to_option v)) Js.to_string)
  in
  let page = Js.Optdef.to_option (get U.global "micro_machine") in
  let param name =
    match page with
    | Some o -> text (get o name)
    | None ->
        Js.Opt.to_option
          (Js.Opt.map (call search "get" [| str name |]) Js.to_string)
  in
  (* the JIT, unless the address says jit=0: the interpreter alone, to
   * compare *)
  let jit =
    (Js.Opt.to_option (call search "get" [| str "jit" |])
     |> Option.map Js.to_string) <> Some "0"
    && MicroMachineJitJs.start () in
  let state = Option.value (param "state") ~default:"state.gz" in
  let disk = Option.value (param "disk") ~default:"disk.gz" in
  (* the copies of www/, beside the state unless the page says *)
  let www =
    match param "www" with
    | Some w -> w
    | None -> (
        match String.rindex_opt state '/' with
        | Some i -> String.sub state 0 (i + 1) ^ "www/"
        | None -> "www/")
  in
  let missing name =
    status ("micro-machine: " ^ name ^ " could not be fetched") in
  (* the speed at the start, said while the state comes *)
  loop_said :=
    Printf.sprintf
      "This browser: the CPU's loop alone at %d million instructions a \
       second%s."
      (host_speed jit / 1_000_000) (if jit then " (by the JIT)" else "");
  status (!loop_said ^ " Loading u-IX, booted: " ^ state);
  fetch state (function
    | None -> missing state
    | Some st ->
        fetch disk (function
          | None -> missing disk
          | Some d ->
              let m = Machine.resume st false in
              let key = List.hd (String.split_on_char '?' disk) in
              let reset =
                Js.Opt.test
                  (call search "get" [| str "reset" |]
                    : Js.js_string Js.t Js.opt)
              in
              keep m key d reset (fun taken ->
                  attach_network m www;
                  run m (element "screen") jit;
                  if taken then
                    status
                      ("Running, on your disk as you left it (?reset=1: the \
                        page's own). Click the screen to type in it. "
                       ^ !loop_said))))
