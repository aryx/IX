(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-machine on t-IX: the machine (Machine.ml) given t-IX's console
 * and files, as MicroMachine.ml gives it Unix's: the console, and with
 * -window the screen in t-IX's window (tiny-kernel's screen, or one of
 * tiny-windows'), the keys and the mouse from there. An image in its
 * binary form alone (micro-ml's output), not the text that
 * MicroMachine.ml assembles. With -net or -net-out, the network
 * (device 5) through tiny-machine's; the speaker (device 7) is
 * tiny-kernel's.
 *)
module TSys = TinyLibSystem
module D = TinyLibDraw

let help : string =
  "usage: micro-machine [-m megs] [-d disk] [-window] [-size WxH]\n\
   [-net | -net-out] [-save state] [-resume] image\n\
   Runs an image of u-IX's machine (micro/docs/machine.md) at the\n\
   console. -m: the memory in MiB (4, under 8); -d: the disk's file, made empty\n\
   (2 MiB) if there is none; -window: the screen in t-IX's window, the\n\
   keys and the mouse from there; -size: the screen's (1024x768);\n\
   -net: the network's pages tiny-machine's -net dir, the names\n\
   tiny-machine's (every one 10.0.0.1 without its -net-out);\n\
   -net-out: u-IX's connections relayed by tiny-machine\n\
   (which runs with -net-out too);\n\
   -save: at the end of the console's input,\n\
   the machine's registers and memory written to the file, the machine\n\
   stopped; -resume: image is such a state (MicroMachine.ml's too), the\n\
   machine goes on from there, with the disk it had. The exit status is\n\
   the program's; 2 for an uncaught exception, 3 for a fault.\n"

type caps = < Cap.open_in; Cap.open_out; Cap.stdin; Cap.stdout; Cap.stderr;
              Cap.keyboard; Cap.draw; Cap.mouse; Cap.clock; Cap.network >

(*****************************************************************************)
(* The host: t-IX's *)
(*****************************************************************************)

(* The console's bytes, read a block at a time; what was printed shown
 * before a read waits (a prompt). *)
let console (caps : caps) (m : Machine.t) (save : bool) : unit =
  let input = ref "" and next = ref 0 in
  m.put <- (fun c -> TSys.print caps (String.make 1 c));
  m.get <-
    (fun () ->
      if !next >= String.length !input then begin
        TSys.flush caps;
        input := TSys.read (TSys.fd_stdin caps) 4096;
        next := 0
      end;
      if !input = "" then (if save then raise Machine.Pause else -1)
      else begin
        incr next;
        Char.code !input.[!next - 1]
      end);
  m.say <- (fun s -> TSys.flush caps; TSys.eprint caps s)

(* u-IX's instructions run by tiny-machine itself, through tiny-kernel's
 * microcpu call (tiny/TinyMachine/micro/MicroCPU.mli), a million at a
 * call: the instructions before the next IO or HALT, which Machine.step
 * runs here. None when the machine has no micro-cpu (tiny-machine on
 * the web, on m-IX), or the memory is not in one piece; and not for
 * -trace, whose instructions step prints. *)
let native (caps : caps) (m : Machine.t) : (Machine.t -> unit) option =
  let regs = Bytes.make 20 '\000' in
  let set i v = Word.store regs (4 * i) v in
  let call (m : Machine.t) =
    set 0 m.pc; set 1 m.sp; set 2 m.fp; set 3 m.limit; set 4 1_000_000;
    if TSys.microcpu caps regs m.mem then begin
      m.pc <- Word.load regs 0;
      m.sp <- Word.load regs 4;
      m.fp <- Word.load regs 8
    end in
  set 4 0;
  if m.trace || not (TSys.microcpu caps regs m.mem) then None else Some call

(* The disk: the file's sectors, a new file of 2 MiB if there is none;
 * each sector written goes to the file at once. *)
let attach (caps : caps) (m : Machine.t) (file : Fpath.t) : unit =
  if not (TSys.exists caps file) then
    TSys.write_file caps file (String.make (2048 * Machine.sector_size) '\000');
  m.disk <- Bytes.of_string (TSys.read_file caps file);
  let fd = TSys.open_rw caps file in
  m.written <-
    (fun d ->
      TSys.seek fd d;
      TSys.write fd (Bytes.sub_string m.disk d Machine.sector_size))

(* A 3-3-2 pixel's colour in Plan 9's table (t-IX's pixels): the
 * nearest of its 256 (tiny/TinyMachine/TinyMachineDevices.ml's colour,
 * libmemdraw's cmap.c), by the squares of the differences. *)
let plan9 : string =
  let colour (i : int) : int * int * int =
    let r = i lsr 6 and v = (i lsr 4) land 3 in
    let j = (i - v + r) land 15 in
    let g = j lsr 2 and b = j land 3 in
    let den = max r (max g b) in
    if den = 0 then (17 * v, 17 * v, 17 * v)
    else
      let num = 17 * ((4 * den) + v) in
      (r * num / den, g * num / den, b * num / den)
  in
  let colours = Array.init 256 colour in
  let nearest (p : int) : char =
    let level (v : int) (bits : int) : int = v * 255 / ((1 lsl bits) - 1) in
    let r = level (p lsr 5) 3 and g = level ((p lsr 2) land 7) 3 in
    let b = level (p land 3) 2 in
    let d (k : int) : int =
      let r2, g2, b2 = colours.(k) in
      ((r - r2) * (r - r2)) + ((g - g2) * (g - g2)) + ((b - b2) * (b - b2))
    in
    let rec go (k : int) (best : int) : int =
      if k = 256 then best else go (k + 1) (if d k < d best then k else best)
    in
    Char.chr (go 1 0)
  in
  String.init 256 nearest

(* The screen in t-IX's window, its rows sent when they changed; the
 * keys (raw, an arrow a byte, 128 to 131, as u-IX's) and the mouse
 * from the window's descriptors, waited for with ready. *)
let window (caps : caps) (m : Machine.t) : unit =
  let draw = TSys.fd_draw caps and mouse = TSys.fd_mouse caps in
  let keys = TSys.fd_stdin caps in
  let shown = ref "" and typed = ref [] in
  TSys.raw_console caps true;
  m.show <-
    (fun pixels ->
      let w = m.width in
      let b = Buffer.create 4096 in
      for y = 0 to m.height - 1 do
        let row = String.sub pixels (y * w) w in
        if !shown = "" || String.sub !shown (y * w) w <> row then
          Buffer.add_string b
            (D.d_pixels 0 (0, y)
               (String.map (fun c -> plan9.[Char.code c]) row))
      done;
      shown := pixels;
      TSys.write draw (Buffer.contents b));
  let rec wait (ms : int) : Machine.event =
    match !typed with
    | k :: rest -> typed := rest; Machine.Key k
    | [] -> (
        let until = if ms = 0 then None else Some (TSys.millis caps + ms) in
        match TSys.ready [ keys; mouse ] until with
        | None -> Machine.Timeout
        | Some fd when fd = mouse -> (
            match D.mouse_event (TSys.read mouse 16) with
            | Some e when e.mo_buttons >= 0 ->
                Machine.Mouse (e.mo_x, e.mo_y, e.mo_buttons)
            | _ -> wait ms)
        | Some _ ->
            let s = TSys.read keys 64 in
            if s = "" then Machine.End
            else begin
              typed := List.init (String.length s) (fun i -> Char.code s.[i]);
              wait ms
            end)
  in
  m.wait <- wait

(* The speaker (device 7): a voice of tiny-kernel's, /dev/audio, opened
 * at the first samples, each block written as its message p n (as
 * t-IX's play writes); none when the kernel has no speaker. The kernel
 * takes a voice's samples at most a second ahead, so a write may
 * wait. *)
let speaker (caps : caps) (m : Machine.t) : unit =
  let voice = ref None and tried = ref false in
  m.hear <-
    (fun samples ->
      if not !tried then begin
        tried := true;
        voice := (try Some (TSys.open_audio caps) with Failure _ -> None)
      end;
      match !voice with
      | Some fd ->
          TSys.write fd (D.msg 'p' [ String.length samples ] ^ samples)
      | None -> ());
  m.millis <- (fun () -> TSys.millis caps)

(*****************************************************************************)
(* The network: tiny-machine's *)
(*****************************************************************************)

(* The host's end of the wire (../host/Peer.ml), given t-IX's means:
 * a connection is a dial of tiny-kernel's, which tiny-machine relays
 * with -net-out; a name, a URL and a page kept are asked of
 * tiny-machine itself, at 10.0.0.1, as t-IX's programs ask: by DNS
 * (u-IX's Dns, over tiny-kernel's UDP) a name's address, and of its
 * port 70 a URL's whole answer ("GET url HTTP/1.0") or the file of its
 * -net dir by its name. *)

(* The connections relayed, and those of them that ready said have
 * bytes, which their read then takes. *)
let links_ : TSys.fd list ref = ref []
let ready_ : TSys.fd list ref = ref []

let link (fd : TSys.fd) : Peer.link =
  let ended = ref false in
  links_ := fd :: !links_;
  Peer.link
    (fun s -> try TSys.write fd s with Failure _ -> ended := true)
    (fun () ->
      if !ended || not (List.mem fd !ready_) then ""
      else begin
        ready_ := List.filter (fun d -> d <> fd) !ready_;
        let s = TSys.read fd 4096 in
        if s = "" then ended := true;
        s
      end)
    (fun () -> !ended)
    (* tiny-kernel's connections have no half of them closed *)
    (fun () -> ())
    (fun () ->
      if List.mem fd !links_ then begin
        links_ := List.filter (fun d -> d <> fd) !links_;
        ready_ := List.filter (fun d -> d <> fd) !ready_;
        TSys.close fd
      end)

(* What tiny-machine's port answers to the line, to its end; "" when
 * nothing does. *)
let ask (caps : caps) (port : int) (line : string) : string =
  try
    let fd = TSys.dial caps "10.0.0.1" port in
    TSys.write fd line;
    let b = Buffer.create 4096 in
    let rec go () =
      let s = TSys.read fd 4096 in
      if s <> "" then begin Buffer.add_string b s; go () end
    in
    go ();
    TSys.close fd;
    Buffer.contents b
  with Failure _ -> ""

(* A name's address asked of tiny-machine by DNS, as t-IX's reach()
 * asks it: the query sent again each second, three times; "" when the
 * name has none or nothing answers. *)
let name (caps : caps) (n : string) : string =
  try
    let fd = TSys.dial caps "udp!10.0.0.1" 53 in
    let r = ref None and tries = ref 0 in
    while !r = None && !tries < 3 do
      incr tries;
      TSys.write fd (Dns.query 1 n);
      let until = TSys.millis caps + 1000 in
      while !r = None && TSys.ready [ fd ] (Some until) <> None do
        r := Dns.answer 1 (TSys.read fd 512)
      done
    done;
    TSys.close fd;
    match !r with
    | Some a -> if a = "" then "" else Ip.dotted a
    | None -> ""
  with Failure _ -> ""

(* m's device 5: kept (-net), the pages of tiny-machine's -net dir for
 * every port 80; out (-net-out), the connections relayed. The names
 * are tiny-machine's either way: with no way out, every one is
 * 10.0.0.1. *)
let network (caps : caps) (m : Machine.t) (kept : bool) (out : bool) : unit =
  let wait (ms : int) : unit =
    let fds = List.filter (fun d -> not (List.mem d !ready_)) !links_ in
    if fds = [] then TSys.sleep caps ms
    else
      match TSys.ready fds (Some (TSys.millis caps + ms)) with
      | Some fd -> ready_ := fd :: !ready_
      | None -> ()
  in
  let file (name : string) : string option =
    let a = ask caps 70 name in
    let no = "get: no " in
    let n = String.length no in
    if a = "" || (String.length a >= n && String.sub a 0 n = no) then None
    else Some a
  in
  let p =
    Peer.create
      (Peer.host
         (fun a port -> try Some (link (TSys.dial caps a port)) with Failure _ -> None)
         (name caps)
         (fun url -> ask caps 70 ("GET " ^ url ^ " HTTP/1.0\r\n\r\n"))
         wait kept file out (fun _ -> ()))
  in
  m.send <- Peer.send p;
  m.receive <- Peer.receive p

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

let main (caps : caps) (argv : string array) : Exit.t =
  let megs = ref 4 and disk = ref "" and file = ref "" in
  let save = ref "" and resume = ref false in
  let win = ref false and size = ref "" in
  let kept = ref false and out = ref false in
  let rec args (l : string list) : bool =
    match l with
    | "-m" :: n :: rest -> megs := int_of_string n; args rest
    | "-d" :: d :: rest -> disk := d; args rest
    | "-save" :: f :: rest -> save := f; args rest
    | "-resume" :: rest -> resume := true; args rest
    | "-window" :: rest -> win := true; args rest
    | "-size" :: s :: rest -> size := s; args rest
    | "-net" :: rest -> kept := true; args rest
    | "-net-out" :: rest -> out := true; args rest
    | [ f ] when f <> "-h" -> file := f; true
    | _ -> false
  in
  if not (args (List.tl (Array.to_list argv))) then Exit.Err help
  else begin
    let image = TSys.read_file caps (Fpath.v !file) in
    (* a state's memory, its size less the registers' few bytes *)
    if !resume then megs := String.length image / (1024 * 1024);
    (* a tiny-ml block's size is under 2^21 words (runtime/ml/ml.c) *)
    if !megs >= 8 then Exit.Err "the memory: under 8 MiB on t-IX"
    else begin
      let m =
        if !resume then Machine.resume image false
        else Machine.create !megs image false
      in
      (match String.split_on_char 'x' !size with
       | [ w; h ] ->
           m.width <- int_of_string w;
           m.height <- int_of_string h
       | _ -> ());
      console caps m (!save <> "");
      m.time <- (fun () -> TSys.time caps);
      speaker caps m;
      if !win then begin
        window caps m;
        if Machine.shown m <> "" then m.show (Machine.shown m)
      end;
      if !disk <> "" then attach caps m (Fpath.v !disk);
      if !kept || !out then network caps m !kept !out;
      let status =
        try
          match native caps m with
          | Some call -> Machine.run_by m call
          | None -> Machine.run m
        with Machine.Pause ->
          TSys.write_file caps (Fpath.v !save) (Machine.state m);
          0
      in
      TSys.flush caps;
      if status = 0 then Exit.OK else Exit.Code status
    end
  end

let () = TSys.main "micro-machine" (fun caps argv -> main (caps :> caps) argv)
