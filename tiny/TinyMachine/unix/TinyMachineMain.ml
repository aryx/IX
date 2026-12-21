(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * testing:
 * tests/TinyMachine_test.sh, on v0's kernel and tests/TinyMachine_tests/
 *)

(* the terminal's, the disks' and the helpers' descriptors *)
module U = TinyMachineUnix

let usage = {|usage: tiny-machine [-l | -d disk [-d disk] | -window | -rate n | -date n
         | -seed n | -prof file | -screen ppm | -audio wav | -events file
         | -net dir | -net-trace | -net-lose n | -net-out | -net-forward h:m
         | -net-pcap f | -net-loop n | -cores n | -cores-parallel
         | -jit | -jit-check] image|}

(* -h: how, by examples, each one as it runs *)
let help = usage ^ {|
TinyCPU's CPU with a kernel's machine: two modes, traps, a timer, pages, a
console and a disk. ./tiny-machine tiny-kernel, t6 or v0 builds a kernel
and runs it; the same by hand, in tiny/TinyKernel/steps/v0/, for example:
  for f in kernel a b c d; do tiny-as $f.s; done
  tiny-lk -o kernel.img kernel.o a.o b.o c.o d.o
      an image (the kernel first, at 0)
  tiny-machine kernel.img
      the image run: aabbc<illegal>...
  tiny-machine -l kernel.img
      the listing: 0:  20100000  lui r1, 0x0
  tiny-machine -d fs.img kernel.img
      t6 (in TinyKernel/steps/t6/), fs.img its disk, written back at the halt
  tiny-machine -d system.img -d src.img boot.img
      two disks: the first at -32(r0), the second at -80(r0)
  tiny-machine -window kernel.img
      its screen (1024 by 768, at 0xf00000) in a window, whose keys and mouse
      are its
  tiny-machine -window -rate 40 kernel.img
      the machine at 40 million instructions a second (with a window, by
      default, a part of the host's speed, measured at the start and said
      on stderr, as -rate 0 does without one; without one, 8, the speed
      the recorded sessions use). tiny-kernel reads the rate, so its
      programs keep their pace: a faster machine has more instructions in
      each of its ticks of 2.5 ms
  tiny-machine -date 819000000 kernel.img
      the date at the boot, in seconds since 2000-01-01 (the host's clock
      otherwise): make check's, so its runs are the same
  tiny-machine -seed 1 kernel.img
      the programs' first random number (a game's: tetris's pieces), not 0;
      the clock's ticks otherwise: make check's, so its games are the same
      however long the boot took
  tiny-machine -prof p kernel.img
      each instruction counted by where it was (the kernel's or a program's,
      its address) into p at the end (or at a SIGTERM), for tiny-prof
  tiny-machine -events f -screen s.ppm kernel.img
      the keys and the mouse from f, a line each (1000 m 320 240 1: at time
      1000 the mouse there, its left button down; 2000 k ls\n: these keys),
      the input's end after the last; the screen at the halt in s.ppm
  tiny-machine -audio a.wav kernel.img
      the speaker's samples (8,000 a second, a byte each) from its first
      sound to its last, written in a.wav at the halt (tiny-kernel: tetris's
      sounds); with -window the window plays them
  tiny-machine -net dir -net-trace kernel.img
      a network: the wire's other end is this program, at 10.0.0.1 (the
      machine is 10.0.0.2), answering a ping (tiny-kernel: ping) 5 ms of the
      machine's time after, and giving dir's files by their names
      (tiny-kernel: get hello.txt); -net-trace: each packet said on the
      standard error, with its time; -net-lose 9: its ninth packet is lost;
      -net-pcap f: the packets written in f at the halt, for tcpdump -r or
      Wireshark
  tiny-machine -net dir -net-out kernel.img
      and it is the way to other machines: a connection the kernel asks for
      to another address is made by the host (TCP), and a name has an
      address (tiny-kernel: get / gopher.floodgap.com, web example.com); a
      request "GET address HTTP/1.0" asks the host for a web page, fetched
      by tiny-machine-fetch (tiny-kernel: rc, then get 'GET OCaml HTTP/1.0'),
      or kept in dir without -net-out
  tiny-machine -net dir -net-forward 8080:80 kernel.img
      a connection to the host's port 8080 is one to the machine's port 80
      (tiny-kernel: httpd, then http://localhost:8080/)
  tiny-machine -net-loop 100 kernel.img
      a network whose wire comes back: each packet sent is received 100
      instructions after (a test's; -36(r0) then reads 1)
  tiny-machine -cores 4 kernel.img
      four cores (tiny-kernel: tiny-build -j 4 compiles four units at
      once), in turns: a slice of each in one thread, the same run each
      time; -cores-parallel: each core on a domain of its own, on the
      host's cores, where OCaml has domains (5: tiny-machine built by it);
      at the halt, each core's instructions, how many were a program's,
      the kernel's and idle (on the standard error)
  tiny-machine-jit -jit kernel.img
      the machine's code translated to the host's, arm's, where it runs
      often (tiny/TinyMachine/jit/), instruction for instruction what
      the interpreter does: a build of mini-ml's that links the JIT;
      -jit-check: each block's words also as mini-asm encodes them
The console is this terminal; ^D ends t6's shell, and the machine; ^C
is the kernel's (tiny-kernel: the program running killed); ^\ quits.
|}

(*****************************************************************************)
(* The console, a terminal *)
(*****************************************************************************)

let tty (caps : < Cap.stdin; .. >) = Unix.isatty (U.stdin_fd caps)

(* A ^C of the terminal's, not yet given to the machine. The handler
 * does not type it itself: coming while console_poll reads, it would be
 * lost when the bytes read replace the queue. *)
let interrupted = ref false

let console_open (caps : < Cap.stdin; Cap.signal; .. >)
    (k : TinyMachineDevices.console) =
  if not k.opened then begin
    k.opened <- true;
    if not (tty caps) then (
      k.queue <- U.read_all (U.stdin_fd caps);
      k.eof <- true)
    else
      CapSys.set_signal caps Sys.sigint
        (Sys.Signal_handle (fun _ -> interrupted := true))
  end

let console_poll (caps : < Cap.stdin; .. >) (k : TinyMachineDevices.console) =
  if !interrupted then (
    interrupted := false;
    TinyMachineDevices.console_type k "\003");
  if k.opened && not k.eof && k.next >= String.length k.queue && tty caps then
    match Unix.select [ U.stdin_fd caps ] [] [] 0.0 with
    | [], _, _ -> ()
    | _ ->
        let b = Bytes.create 256 in
        let n = Unix.read (U.stdin_fd caps) b 0 256 in
        if n = 0 then k.eof <- true
        else (k.queue <- Bytes.sub_string b 0 n; k.next <- 0)
    | exception Unix.Unix_error (Unix.EINTR, _, _) -> ()   (* a ^C meanwhile *)

(*****************************************************************************)
(* The screen as a file, and in a window *)
(*****************************************************************************)

(* the screen as a PPM: a header, then red, green and blue bytes, row
 * after row *)
let ppm (m : TinyMachineCPU.machine) =
  let width = TinyMachineDevices.width and height = TinyMachineDevices.height in
  let header = Printf.sprintf "P6\n%d %d\n255\n" width height in
  let h = String.length header in
  let out = Bytes.create (h + (3 * width * height)) in
  Bytes.blit_string header 0 out 0 h;
  for i = 0 to (width * height) - 1 do
    Bytes.blit_string TinyMachineDevices.colours
      (3 * Char.code (Bigarray.Array1.get m.mem (TinyMachineDevices.screen + i)))
      out (h + (3 * i)) 3
  done;
  Bytes.to_string out

(* a number's 32 bits, the low byte first: a WAV's, a pcap's *)
let le32 v = String.init 4 (fun i -> Char.chr ((v lsr (8 * i)) land 255))

(* the speaker's samples as a WAV: RIFF's header, then 8 bits a sample,
 * which a WAV has unsigned (128 the silence) *)
let wav samples =
  let le16 n = String.init 2 (fun k -> Char.chr ((n lsr (8 * k)) land 255)) in
  let n = String.length samples and hz = TinyMachineDevices.hz in
  "RIFF" ^ le32 (36 + n) ^ "WAVEfmt " ^ le32 16 ^ le16 1 ^ le16 1
  ^ le32 hz ^ le32 hz ^ le16 1 ^ le16 8
  ^ "data" ^ le32 n
  ^ String.map (fun ch -> Char.chr (Char.code ch lxor 128)) samples

(* The host's window (-window) is another program's, tiny-machine-window
 * (TinyMachineWindow.ml), so that this one links no library of C's and
 * is built by ix's tools as by OCaml's: a child, given the screen on
 * its standard input, a PPM each time it changed, and writing the
 * events on its standard output; its end (the window closed) is the
 * machine's. Thirty times a second, by the host's clock: what it shows
 * is not the machine's time's, only what it types and points is.
 *
 * With a window, the machine also has a speed: it runs
 * TinyMachineDevices.rate instructions a second, which must be below
 * what the host can do. The machine's time is counted in instructions,
 * so without a fixed speed a game's pieces would fall as fast as the
 * host happens to be, faster when nothing else runs. The machine sleeps
 * when it is ahead ([due] is the host's time at which the instructions
 * run so far should be done), and it does not hurry to catch up when
 * it is behind. A recorded session has no window and never waits. The
 * kernel reads the rate from the machine and makes its tick 2.5 ms long
 * whatever the speed. So on a faster machine, a program paced by ticks
 * (a game) keeps its pace, and a program that computes (the browser)
 * finishes sooner. *)
type window = {
  to_w : Unix.file_descr; from_w : Unix.file_descr; mutable shown : string;
  mutable frame : float; mutable partial : string;
  mutable cursor : int; heard : Buffer.t;
  mutable due : float;
  now : unit -> float; sleep : float -> unit;  (* the clock, window_open's *)
}

let window_open
    (caps : < Cap.exec; Cap.pipe; Cap.signal; Cap.clock; Cap.stdout;
             Cap.stderr; .. >) =
  let screen_r, to_w = CapUnix.pipe caps ~cloexec:true ()
  and from_w, events_w = CapUnix.pipe caps ~cloexec:true () in
  (* beside this program, by its installed name, or by dune's in its
   * build of ../sdl/ *)
  let name =
    if Filename.check_suffix Sys.executable_name ".exe" then
      "../sdl/TinyMachineWindow.exe"
    else "tiny-machine-window" in
  ignore (U.spawn caps
    (Filename.concat (Filename.dirname Sys.executable_name) name) []
    ~stdin:screen_r ~stdout:events_w);
  Unix.close screen_r; Unix.close events_w;
  (* the window closed while a screen is written: its end is read next *)
  CapSys.set_signal caps Sys.sigpipe Sys.Signal_ignore;
  { to_w; from_w; shown = ""; frame = 0.; partial = ""; cursor = 0;
    heard = Buffer.create 4096; due = CapUnix.gettimeofday caps ();
    now = CapUnix.gettimeofday caps; sleep = CapUnix.sleepf caps }

(* every [polled] instructions *)
let polled = 0x10000
(* the instructions of one sleep of core 0's, with a window and the
 * other cores on their domains: 0.8 ms at 20 million a second, less
 * at a faster rate *)
let dozed = 0x4000
let window_poll w (m : TinyMachineCPU.machine)
    (ms : TinyMachineDevices.mouse) k =
  let now = w.now () in
  w.due <-
    w.due +. (float_of_int polled /. float_of_int !TinyMachineDevices.rate);
  if w.due > now then w.sleep (w.due -. now)
  else if now -. w.due > 0.1 then w.due <- now;
  let now = w.now () in
  if now -. w.frame > 1. /. 30. then begin
    w.frame <- now;
    let pixels =
      TinyMachineCPU.sub_string m.mem TinyMachineDevices.screen
        (TinyMachineDevices.width * TinyMachineDevices.height) in
    if pixels <> w.shown then (
      w.shown <- pixels;
      U.write_all w.to_w (ppm m));
    if ms.cursor <> w.cursor then begin
      w.cursor <- ms.cursor;
      U.write_all w.to_w (Printf.sprintf "C %d\n" ms.cursor)
    end;
    (* the speaker's samples since the last picture: a line "A n", then
     * the n bytes *)
    if Buffer.length w.heard > 0 then begin
      U.write_all w.to_w
        (Printf.sprintf "A %d\n%s" (Buffer.length w.heard)
           (Buffer.contents w.heard));
      Buffer.clear w.heard
    end;
    match Unix.select [ w.from_w ] [] [] 0.0 with
    | [], _, _ -> ()
    | _ ->
        let b = Bytes.create 4096 in
        let n = Unix.read w.from_w b 0 4096 in
        if n = 0 then raise (TinyMachineDevices.Halt 0);
        (match
           String.split_on_char '\n' (w.partial ^ Bytes.sub_string b 0 n)
         with
         | [] -> ()
         | lines ->
             let rec go = function
               | [ last ] -> w.partial <- last
               | l :: rest -> TinyMachineDevices.event ms k l; go rest
               | [] -> () in
             go lines)
    | exception Unix.Unix_error (Unix.EINTR, _, _) -> ()
  end

(*****************************************************************************)
(* The loop: the hosts' turns, then the machine's instruction *)
(*****************************************************************************)

type options = {
  disk_files : Fpath.t list; screen_file : Fpath.t option;
  audio_file : Fpath.t option; events_file : Fpath.t option; window : bool;
  rate : int option; date : int option; seed : int option;
  net_loop : int option; net : Fpath.t option; net_trace : bool;
  net_lose : int list; net_out : bool; net_forward : (int * int) list;
  net_pcap : Fpath.t option; prof : Fpath.t option; cores : int;
  parallel : bool }

(* The way out (TinyMachineSocket.mli): a connection of the host's is
 * a program run beside this one, tiny-machine-socket, its bytes on two
 * pipes: no socket here. What it says first (+ or -) is whether there
 * is a connection; a relay is then the pipes, as TinyMachinePeer wants
 * them. The ones that ended are waited for when the next one starts. *)
let helpers = ref []

let helper
    (caps : < Cap.exec; Cap.wait; Cap.pipe; Cap.signal; Cap.stdout;
             Cap.stderr; .. >)
    args =
  helpers := List.filter (fun pid ->
      match CapUnix.waitpid caps [ Unix.WNOHANG ] pid with
      | 0, _ -> true
      | _ -> false
      | exception Unix.Unix_error _ -> false) !helpers;
  let in_r, to_ = CapUnix.pipe caps ~cloexec:true ()
  and from, out_w = CapUnix.pipe caps ~cloexec:true () in
  let name =
    if Filename.check_suffix Sys.executable_name ".exe" then
      "TinyMachineSocket.exe"
    else "tiny-machine-socket" in
  (* A helper that cannot run is one that ended at once: its pipe's end
   * read first, the connection or the name fails as when it is not
   * there. *)
  let path = Filename.concat (Filename.dirname Sys.executable_name) name in
  (match U.spawn caps path args ~stdin:in_r ~stdout:out_w with
   | pid -> helpers := pid :: !helpers
   | exception Unix.Unix_error (e, _, _) ->
       TinyLibSystem.eprint caps
         ("tiny-machine: " ^ path ^ ": " ^ Unix.error_message e ^ "\n"));
  Unix.close in_r; Unix.close out_w;
  CapSys.set_signal caps Sys.sigpipe Sys.Signal_ignore;
  to_, from

(* what it wrote, if it wrote: None when nothing waits, "" at its end *)
let helper_read from wait =
  match Unix.select [ from ] [] [] wait with
  | [], _, _ -> None
  | _ ->
      let b = Bytes.create 4096 in
      Some (Bytes.sub_string b 0 (Unix.read from b 0 4096))
  | exception Unix.Unix_error (Unix.EINTR, _, _) -> None

(* [first]: the bytes that came with the helper's + (a client's
 * request is often there before the + is read) *)
let helper_relay (to_, from) first : TinyMachinePeer.relay =
  let first = ref first in
  { take = (fun () ->
      if !first <> "" then (let bytes = !first in first := ""; Some bytes)
      else
        match helper_read from 0. with
        | None -> Some ""
        | Some "" -> None
        | Some bytes -> Some bytes);
    put = (fun bytes ->
      try U.write_all to_ bytes with Unix.Unix_error _ -> ());
    shut = (fun () -> Unix.close to_; Unix.close from) }

(* what the helper said first, if it has: a relay when it is +, its
 * pipes closed when it is not *)
let helper_said pipes wait =
  match helper_read (snd pipes) wait with
  | None -> None
  | Some bytes when bytes <> "" && bytes.[0] = '+' ->
      Some (Some (helper_relay pipes
        (Common.String_.drop_prefix bytes 1)))
  | Some _ -> (helper_relay pipes "").shut (); Some None

(* -net-out, for "GET address HTTP/1.0": tiny-machine-fetch, which
 * links ix's TLS and HTTP, writes the answer, HTTP's response. The
 * machine waits meanwhile, which changes nothing of its time. When it
 * cannot fetch (no network, no such host), Error has a line saying why. *)
let fetch
    (caps : < Cap.exec; Cap.wait; Cap.pipe; Cap.stdout; Cap.stderr; .. >)
    args =
  let in_r, in_w = CapUnix.pipe caps ~cloexec:true ()
  and from, out_w = CapUnix.pipe caps ~cloexec:true () in
  let name =
    if Filename.check_suffix Sys.executable_name ".exe" then
      "TinyMachineFetch.exe"
    else "tiny-machine-fetch" in
  let path = Filename.concat (Filename.dirname Sys.executable_name) name in
  match U.spawn caps path args ~stdin:in_r ~stdout:out_w with
  | exception Unix.Unix_error (e, _, _) ->
      List.iter Unix.close [ in_r; in_w; from; out_w ];
      Error (path ^ ": " ^ Unix.error_message e ^ "\n")
  | pid ->
      Unix.close in_r; Unix.close in_w; Unix.close out_w;
      let out = U.read_all from in
      Unix.close from;
      (match CapUnix.waitpid caps [] pid with
       | _, Unix.WEXITED 0 -> Ok out
       | _ -> Error out)

(* -net-out: a connection is tried for five seconds by the helper, while
 * the machine waits. *)
let outside caps : TinyMachinePeer.outside =
  { connect = (fun address port ->
      let pipes = helper caps [ "dial"; address; string_of_int port ] in
      match helper_said pipes 10. with
      | Some relay -> relay
      | None -> (helper_relay pipes "").shut (); None);
    name = (fun name ->
      let to_, from = helper caps [ "name"; name ] in
      let answer =
        match helper_read from 10. with
        | Some line -> String.trim line
        | None -> "" in
      Unix.close to_; Unix.close from;
      answer) }

(* pcap: a capture's header (the magic, version 2.4, a packet's 65,535
 * bytes at most, link type 101: raw IP), and a packet after its time
 * (seconds, microseconds) and its length twice, all little-endian:
 * what tcpdump -r and Wireshark read *)
let pcap_header =
  le32 0xa1b2c3d4 ^ "\002\000\004\000" ^ le32 0 ^ le32 0 ^ le32 65535
  ^ le32 101
let pcap_packet instructions packet =
  let us =
    int_of_float (float_of_int instructions *. 1e6
                  /. float_of_int !TinyMachineDevices.rate) in
  le32 (us / 1000000) ^ le32 (us mod 1000000) ^ le32 (String.length packet)
  ^ le32 (String.length packet) ^ packet

(* The speed with a window, in instructions per second, when -rate does
 * not say: a part of the host's, measured at the start. The kernel reads
 * the rate once, at its boot, and the machine then runs that many
 * instructions a second, sleeping when it is ahead: its time stays the
 * host's, and a game paced by ticks keeps its pace on any host. A host
 * that cannot keep up just runs as fast as it can, its programs' time
 * then slower than the host's, hence the margin: the CPU's loop alone
 * (host_speed) ran some 93 million a second on an M3 Pro, the whole
 * machine 72 on a session of u-IX's console, less with a window's
 * frames to show (a 2.2 GHz Neoverse ran the native machine at 22
 * million a second: plan_tiny_web.md, tests/TinyMachine_bench.sh). *)
let window_share = 0.6
(* The same by the JIT (tiny-machine-jit -jit): its loop is much faster
 * than its sessions, where loads, stores and the exits to the devices
 * cost more: on a 2.2 GHz Neoverse N1, the loop 566 million a second,
 * recorded window sessions (tetris, office, orrery) 146 to 191 without
 * a window, so 0.2 keeps the interpreter's margin. *)
let jit_window_share = 0.2

(* The host's speed, in instructions a second: a loop of five (a load,
 * an addition, a store, an addition, a branch) run by the CPU alone (by
 * the JIT, with -jit),
 * the best of its slices of 20 ms in 150 ms (the first ones slower,
 * while the host's processor speeds up). *)
let host_speed (caps : < Cap.clock; .. >) : int =
  let m : TinyMachineCPU.machine =
    { r = TinyMachineCPU.registers (); pc = 0;
      mem = TinyMachineCPU.memory 0x2000 } in
  List.iteri (fun i ins ->
      TinyMachineCPU.set32 m.mem (4 * i)
        (Int32.of_int (TinyLibMachine.encode ins)))
    [ TinyLibMachine.Load (TinyLibMachine.W, 1, 0, 0x1000);
      TinyLibMachine.Alui (TinyLibMachine.Add, 1, 1, 1);
      TinyLibMachine.Store (TinyLibMachine.W, 1, 0, 0x1000);
      TinyLibMachine.Alui (TinyLibMachine.Add, 2, 2, 3);
      TinyLibMachine.Branch (TinyLibMachine.Ne, 1, 0, -5) ];
  let env = TinyMachineCPU.plain ~sys:(fun _ _ -> ()) in
  let now = CapUnix.gettimeofday caps in
  let start = now () and best = ref 0. in
  while now () -. start < 0.15 do
    let t0 = now () and n = ref 0 in
    while now () -. t0 < 0.02 do
      match !TinyMachineDevices.jit_alone with
      | Some run ->
          let ran = run m 10_000 in
          if ran > 0 then n := !n + ran
          else begin TinyMachineCPU.step env m; incr n end
      | None ->
          for _i = 1 to 10_000 do TinyMachineCPU.step env m done;
          n := !n + 10_000
    done;
    let r = float_of_int !n /. (now () -. t0) in
    if r > !best then best := r
  done;
  int_of_float !best

(* -rate 0, and a window without -rate: window_share of the host's
 * speed (jit_window_share by the JIT), in whole millions, said on
 * stderr *)
let measured_rate caps =
  let s = host_speed caps in
  let share =
    if !TinyMachineDevices.jit_alone <> None then jit_window_share
    else window_share in
  let r = int_of_float (float_of_int s *. share) / 1_000_000 in
  TinyLibSystem.eprint caps
    (Printf.sprintf
       "tiny-machine: %d million instructions a second (the host's %d)\n"
       r (s / 1_000_000));
  max 1 r * 1_000_000

(* A disk's file read into its image, a piece at a time (64 MB is past
 * a string's size on 32 bits); and a block the kernel wrote, written
 * to the file *)
let disk_in (caps : < Cap.open_in; .. >) (f : Fpath.t) : TinyMachineCPU.memory =
  let fd = U.open_in_fd caps (Fpath.to_string f) in
  let d = TinyMachineCPU.memory (U.size fd) in
  U.read_pieces fd (fun chunk at k -> TinyMachineCPU.blit_bytes chunk 0 d at k);
  Unix.close fd;
  d

let disk_out (fd : Unix.file_descr) (d : TinyMachineCPU.memory) (b : int) =
  let n = TinyMachineDevices.bsize in
  let block = Bytes.create n in
  TinyMachineCPU.blit_to_bytes d (b * n) block 0 n;
  ignore (Unix.lseek fd (b * n) Unix.SEEK_SET);
  ignore (Unix.write fd block 0 n)

let run
    (caps : < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in; Cap.open_out;
              Cap.readdir; Cap.exec; Cap.wait; Cap.pipe; Cap.signal;
              Cap.clock; Cap.exit; .. >) o image =
  TinyMachineDevices.rate :=
    (match o.rate with
     | Some 0 -> measured_rate caps
     | Some r -> r
     | None ->
         if o.window then measured_rate caps
         else TinyMachineDevices.default_rate);
  (* (946684800: 2000-01-01 in Unix's seconds) *)
  TinyMachineDevices.date :=
    (match o.date with
     | Some d -> d
     | None -> int_of_float (CapUnix.time caps ()) - 946684800);
  TinyMachineDevices.seed := (match o.seed with Some s -> s | None -> 0);
  TinyMachineDevices.cores := o.cores;
  (* the disks, -d's in their order: each the file's, or a blank one
   * of 8 MB when there is no such file; each block the kernel writes,
   * written to it at once *)
  let disks = List.map (fun f ->
      if CapSys.file_exists caps (Fpath.to_string f) then disk_in caps f
      else begin
        let n = 8 * 1024 * 1024 in
        TinyLibSystem.write_file caps f (String.make n '\000');
        TinyMachineCPU.memory n
      end) o.disk_files in
  let disk_fds =
    List.map (fun f -> U.open_out_fd caps (Fpath.to_string f))
      o.disk_files in
  (* a session's keys are the console's input: the host's is then not
   * read, and a session's last event is its end. A window's keys are
   * the console's too, with the host's: a kernel that writes on the
   * console and not yet on the screen is typed at where it answers *)
  let events =
    Option.map (fun f ->
        TinyMachineDevices.timed_events (TinyLibSystem.read_file caps f))
      o.events_file in
  let stdin_keys = events = None in
  let put ch =
    TinyLibSystem.print caps (String.make 1 ch);
    TinyLibSystem.flush caps in
  (* the wire's other end: with -net-loop, the wire itself, coming back.
   * [send] is called by the machine it gives packets to: by a reference *)
  let machine = ref None in
  let give after packet =
    Option.iter (fun mc -> TinyMachineDevices.net_give mc ~after packet)
      !machine in
  (* -net-trace: a packet's line, with the machine's time in its ms *)
  let said dir packet =
    if o.net_trace then
      Option.iter (fun (mc : TinyMachineDevices.machine) ->
        TinyLibSystem.eprint caps
          (Printf.sprintf "%9.1f ms  %s %s\n"
             (float_of_int mc.now *. 1000.
              /. float_of_int !TinyMachineDevices.rate)
             dir (TinyMachinePeer.net_describe packet))) !machine in
  (* -net dir: the peer's documents are the directory's files, by names
   * with no / in them (a picture's is its address's last part). *)
  let in_dir (dir : Fpath.t) name = Fpath.add_seg dir name in
  let document (dir : Fpath.t) line messages =
    let file name =
      if name = "" || name.[0] = '.' || String.contains name '/' then None
      else
        try Some (TinyLibSystem.read_file caps (in_dir dir name))
        with Failure _ -> None in
    (* "GET address HTTP/1.0": a web page for tiny-kernel's browser. With
     * -net-out it is fetched; without, or when the fetch fails, a kept
     * copy in dir (OCaml.html) answers. *)
    match TinyMachinePeer.www_request line with
    | Some url ->
      let kept () =
        Option.bind (TinyMachinePeer.www_kept url) (fun name ->
          Option.map (TinyMachinePeer.www_kept_response name) (file name)) in
      let page =
        if o.net_out then
          match fetch caps [ url ] with
          | Ok answer -> answer
          | Error why ->
              (match kept () with
               | Some answer -> answer
               | None -> TinyMachinePeer.www_failed why)
        else
          match kept () with
          | Some answer -> answer
          | None ->
              TinyMachinePeer.www_failed
                ("www: " ^ url ^ ":\nno copy kept in " ^ Fpath.to_string dir
                 ^ " (with -net-out, tiny-machine fetches it)\n") in
      messages (TinyMachinePeer.messages page)
    | None ->
    (* "img w h address": a picture of a page, w by h, in the machine's
     * colours: the helper decodes it, the address's (with -net-out) or
     * a kept copy in dir *)
    match TinyMachinePeer.www_picture_request line with
    | Some (w, h, url) ->
      let none = TinyMachinePeer.picture "" 0 0 "" in
      let decode source =
        match fetch caps [ "-picture"; string_of_int w;
                           string_of_int h; source ] with
        | Ok rgb when String.length rgb = 3 * w * h ->
            (* the machine's colours of the helper's red, green, blue *)
            let colour i =
              let at k = Char.code rgb.[(3 * i) + k] in
              Char.chr (TinyMachineDevices.nearest (at 0) (at 1) (at 2)) in
            Some (TinyMachinePeer.picture "" w h (String.init (w * h) colour))
        | _ -> None in
      let kept () = match TinyMachinePeer.www_picture_kept url with
        | Some name
          when CapSys.file_exists caps (Fpath.to_string (in_dir dir name)) ->
            decode (Fpath.to_string (in_dir dir name))
        | _ -> None in
      messages
        (if w = 0 then none
         else match (if o.net_out then decode url else None) with
           | Some l -> l
           | None -> (match kept () with Some l -> l | None -> none))
    | None ->
    (* the empty line, Gopher's menu: dir's files, a name a line *)
    if line = "" then
      messages (TinyMachinePeer.messages
        (String.concat "" (List.map (fun n -> n ^ "\n")
          (List.filter (fun n ->
               n.[0] <> '.'
               && not
                    (CapSys.is_directory caps (Fpath.to_string (in_dir dir n))))
             (List.sort compare
                (Array.to_list (CapSys.readdir caps (Fpath.to_string dir))))))))
    else
      messages (match file line with
        | Some text -> TinyMachinePeer.messages text
        | None -> [ "get: no " ^ line ^ "\n" ]) in
  (* put: a file the machine keeps in dir, so that it outlives it; a
   * name only, as get's *)
  let store (dir : Fpath.t) name bytes =
    if name = "" || name.[0] = '.' || String.contains name '/' then
      "a name has no / and no . first"
    else
      try TinyLibSystem.write_file caps (in_dir dir name) bytes; ""
      with Sys_error why | Failure why -> why in
  (* -net-pcap: the packets that crossed, written at the halt *)
  let capture = Buffer.create 4096 in
  let said dir packet =
    said dir packet;
    if o.net_pcap <> None && dir <> "x" then
      Option.iter (fun (mc : TinyMachineDevices.machine) ->
          Buffer.add_string capture
            (pcap_packet mc.now packet))
        !machine in
  let peer = match o.net_loop, o.net with
    | None, Some dir ->
        let peer =
          TinyMachinePeer.create ~give ~said ~document:(document dir)
            ~store:(store dir)
            ~outside:(if o.net_out then Some (outside caps) else None) in
        List.iter (TinyMachinePeer.lose peer) o.net_lose;
        Some peer
    | _ -> None in
  let send = match o.net_loop, peer with
    | Some after, _ -> Some (give after)
    | None, Some peer -> Some (TinyMachinePeer.send peer)
    | None, None -> None in
  (* -net-forward 8080:80: a helper listens on the host's port 8080
   * for the whole run. For each connection it writes a line naming two
   * named pipes, and the peer dials the machine's port 80 with them as
   * the other side. A helper that cannot listen is reported and dropped. *)
  let waiting =
    ref (List.map (fun (host, port) ->
             host, port, helper caps [ "listen"; string_of_int host ], ref "")
           o.net_forward) in
  let forwards peer =
    waiting :=
      !waiting |> List.filter_map (fun ((host, port, pipes, part) as w) ->
      let rec lines = function
        | [] -> Some w
        | [ rest ] -> part := rest; Some w
        | line :: more ->
            match String.split_on_char ' ' line with
            | [ "+" ] -> lines more
            | [ inp; out ] ->
                (* (not given to a helper started later) *)
                let kept fd = Unix.set_close_on_exec fd; fd in
                let to_ = kept (U.open_out_fd caps inp) in
                let from = kept (U.open_in_fd caps out) in
                TinyMachinePeer.dial peer port (helper_relay (to_, from) "");
                lines more
            | _ ->
                TinyLibSystem.eprint caps
                  (Printf.sprintf "tiny-machine: -net-forward: %s %d\n"
                     "cannot listen on the host's port" host);
                (helper_relay pipes "").shut ();
                None in
      match helper_read (snd pipes) 0. with
      | None -> Some w
      | Some "" -> lines [ "-"; "" ]
      | Some bytes -> lines (String.split_on_char '\n' (!part ^ bytes))) in
  (* the speaker's samples: to the window, and kept for -audio *)
  let window = if o.window then Some (window_open caps) else None in
  let recorded = Buffer.create 0 in
  let listening = window <> None || o.audio_file <> None in
  let hear samples =
    Option.iter (fun w -> Buffer.add_string w.heard samples) window;
    (* -audio keeps from the first sound to the last (cut at the halt):
     * the silences before and after move with the kernel's code, and
     * would change make check's korobeiniki.wav at each change of it. *)
    if o.audio_file <> None then begin
      let rec silent i =
        if i < String.length samples && samples.[i] = '\000' then
          silent (i + 1)
        else i in
      let i = if Buffer.length recorded > 0 then 0 else silent 0 in
      Buffer.add_substring recorded samples i (String.length samples - i)
    end in
  let mc : TinyMachineDevices.machine =
    TinyMachineDevices.create ~put ~on_open:(console_open caps) ~send ~hear
      ~disks ~events image in
  machine := Some mc;
  List.iteri (fun n (fd, disk) -> mc.disks.(n).wrote <- disk_out fd disk)
    (List.combine disk_fds disks);
  let m = mc.cpu in
  let env = TinyMachineDevices.env mc in
  (* -prof f: the profile is written into f at the end, for tiny-prof. *)
  let profile = TinyMachineCPU.profile () in
  let env = match o.prof with
    | None -> env
    | Some f ->
        at_exit (fun () ->
          TinyLibSystem.write_file caps f
            (TinyMachineCPU.profile_lines profile));
        (* and when killed, as by timeout: what ran so far (tiny-ml on
         * tiny-kernel, a run of minutes) *)
        CapSys.set_signal caps Sys.sigterm
          (Sys.Signal_handle (fun _ -> CapStdlib.exit caps 1));
        TinyMachineCPU.profiled env profile (fun _ ->
          if TinyMachineDevices.supervisor mc then 1, 0
          else 0, TinyMachineDevices.window_base mc) in
  (* the other cores (-cores): in turns, a slice of each after core 0's
   * in this loop; or, asked and where OCaml has domains, each on its
   * own, a slice after another until one fails or core 0 halts *)
  let others =
    List.init (o.cores - 1) (fun k ->
      let h = TinyMachineDevices.core mc (k + 1) in
      h, TinyMachineDevices.env h) in
  let parallel = o.parallel && others <> [] && Parallel.available in
  if o.parallel && not Parallel.available then
    TinyLibSystem.eprint caps
      "tiny-machine: -cores-parallel: no domains in this OCaml; in turns\n";
  let failed = Atomic.make None in
  (* A core on its own domain that sleeps until another core's interrupt
   * (kentry.s's slave with no process) waits on its condition, which
   * that interrupt signals, instead of running ticks of sleep in a
   * loop: those spun a host's core each (2121 s of CPU for 532 s, make
   * self-cores with four) and moved the core's clock ahead by billions
   * of instructions. The interrupt's bit is set before the signal, and
   * looked at under the lock, so none is missed. *)
  let locks = Array.init o.cores (fun _ -> Parallel.lock ())
  and conds = Array.init o.cores (fun _ -> Parallel.cond ()) in
  let wake k =
    Parallel.take locks.(k); Parallel.signal conds.(k); Parallel.give locks.(k) in
  (* Core 0, this loop's, asleep while the others run: it waits for
   * their interrupt (a byte in this pipe), or a millisecond, the time
   * its timer, the console, the window and the network are looked at.
   * Its sleep used to be skipped to its next timer at once, in turn
   * after turn: it handled the timer's empty ticks as fast as the host
   * could run them, about half of its instructions in make self-cores,
   * on the core that serves every other core's system calls. *)
  let wakeup =
    if parallel then begin
      let r, w = CapUnix.pipe caps ~cloexec:true () in
      Unix.set_nonblock r; Unix.set_nonblock w;
      Some (r, w)
    end
    else None in
  let wake k =
    match wakeup with
    | Some (_, w) when k = 0 ->
        (* (the pipe full: a wake is already there to be read) *)
        (try ignore (Unix.write_substring w "i" 0 1)
         with Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> ())
    | _ -> wake k in
  let doze seconds =
    match wakeup with
    | Some (r, _) ->
        (match Unix.select [ r ] [] [] seconds with
         | _ :: _, _, _ ->
             (* (the wakes read, as many as came; none left: nothing) *)
             let b = Bytes.create 64 in
             (try ignore (Unix.read r b 0 64)
              with Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> ())
         | _ -> ())
    | None -> () in
  if parallel then begin
    TinyMachineDevices.ipi_wake := wake;
    List.iteri (fun i (h, env) ->
      let k = i + 1 in
      Parallel.spawn (fun () ->
        try
          while Atomic.get failed = None do
            if TinyMachineDevices.idle_until_ipi h then begin
              Parallel.take locks.(k);
              while Atomic.get failed = None
                    && TinyMachineDevices.idle_until_ipi h do
                Parallel.wait conds.(k) locks.(k)
              done;
              Parallel.give locks.(k)
            end
            else TinyMachineDevices.ticks h env 1024
          done
        with e -> ignore (Atomic.compare_and_set failed None (Some e))))
      others
  end;
  (* each core's instructions run, a program's or the kernel's, and the
   * share of its time it slept (wfi), which is no instruction run *)
  let spent () =
    List.iteri (fun k (h : TinyMachineDevices.machine) ->
      let u = h.spent.(0) and s = h.spent.(1) and i = h.spent.(2) in
      let ran = max 1 (u + s) and all = max 1 (u + s + i) in
      TinyLibSystem.eprint caps
        (Printf.sprintf
           "tiny-machine: core %d: %.1f M instructions run: programs %d%%, \
            kernel %d%%; asleep %d%% of its time\n"
           k (float_of_int (u + s) /. 1e6) (100 * u / ran) (100 * s / ran)
           (100 * i / all)))
      (mc :: List.map fst others) in
  let halted n =
    ignore (Atomic.compare_and_set failed None (Some Exit));
    if parallel then Array.iteri (fun k _ -> wake k) conds;
    if others <> [] then spent ();
    Option.iter (fun f -> TinyLibSystem.write_file caps f (ppm m))
      o.screen_file;
    Option.iter (fun f ->
      TinyMachineDevices.speaker_hear mc;
      let sound = Buffer.contents recorded in
      let rec last i =
        if i > 0 && sound.[i - 1] = '\000' then last (i - 1) else i in
      TinyLibSystem.write_file caps f
        (wav (String.sub sound 0 (last (String.length sound)))))
      o.audio_file;
    Option.iter (fun f ->
        TinyLibSystem.write_file caps f (pcap_header ^ Buffer.contents capture))
      o.net_pcap;
    (* (the helpers that wait for a connection: their input's end is
     * theirs) *)
    List.iter (fun (_, _, pipes, _) -> (helper_relay pipes "").shut ()) !waiting;
    n in
  (* the instructions between two looks at the hosts: 1,024 for the keys
   * of a terminal, the cores' turns and a window; else [polled], as
   * between the network's looks. A device's look is due only when
   * TinyMachineDevices.calm says so, so the machine runs the same
   * instructions either way, in fewer stretches.
   * opti: under the JIT, a third of the code's exits were these
   * stretches' ends, and their pcs split blocks; toolchain.keys 10.2 s
   * -> 6.6 s, its console the same, the blocks translated 57,000 ->
   * 19,000.
   * old: TinyMachineDevices.ticks mc env (1024 - (t land 1023)) *)
  let turn =
    if (stdin_keys && tty caps) || others <> [] || window <> None then 1024
    else polled in
  try
    while true do
      (* the hosts' turns, by the time this instruction will be *)
      let t = mc.now + 1 in
      if stdin_keys && t land 1023 = 0 then console_poll caps mc.cons;
      if t land (polled - 1) = 0 && listening then
        TinyMachineDevices.speaker_hear mc;
      if t land (polled - 1) = 0 then
        Option.iter (fun w -> window_poll w m mc.mouse mc.cons) window;
      if t land (polled - 1) = 0 && !waiting <> [] then
        Option.iter forwards peer;
      TinyMachineDevices.ticks mc env (turn - (t land (turn - 1)));
      if parallel then begin
        (match Atomic.get failed with Some e -> raise e | None -> ());
        (* With a window the machine's time is held to the host's, so
         * the sleep is as long as the instructions it stands for: a
         * millisecond for each 1,024 made the idle machine's clock 20
         * times slower than the host's (sleep 3 took 78 s, and what a
         * program drew a tick later showed a second later). *)
        if TinyMachineDevices.asleep mc then
          if window = None then doze 0.001
          else if mc.now land (dozed - 1) = 0 then
            doze (float_of_int dozed /. float_of_int !TinyMachineDevices.rate)
      end
      else
        List.iter (fun (h, env) ->
          TinyMachineDevices.ticks h env (1024 - (t land 1023))) others
    done;
    0
  with TinyMachineDevices.Halt n -> halted n

let main (caps : < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in;
                   Cap.open_out; Cap.readdir; Cap.exec; Cap.wait;
                   Cap.pipe; Cap.signal; Cap.clock; Cap.exit; .. >)
    (argv : string array) : Exit.t =
  let args = List.tl (Array.to_list argv) in
  TinyMachineCPU.memsize := TinyMachineDevices.memsize;
  let image files =
    match files with
    | [ f ] when f.[0] <> '-' ->
        TinyMachineCPU.image f (TinyLibSystem.read_file caps (Fpath.v f))
    | _ -> raise Exit in
  try
    match args with
    | ("-h" | "--help") :: _ -> TinyLibSystem.print caps help; Exit.OK
    | "-l" :: files ->
        TinyLibSystem.print caps
          (TinyMachineCPU.listing ~show:TinyMachineDevices.show ~origin:0
             (image files));
        Exit.OK
    | args ->
        let rec options o = function
          (* (the files' options as paths, here once) *)
          | "-d" :: f :: rest ->
              options { o with disk_files = o.disk_files @ [ Fpath.v f ] } rest
          | "-screen" :: f :: rest ->
              options { o with screen_file = Some (Fpath.v f) } rest
          | "-audio" :: f :: rest ->
              options { o with audio_file = Some (Fpath.v f) } rest
          | "-events" :: f :: rest ->
              options { o with events_file = Some (Fpath.v f) } rest
          | "-window" :: rest -> options { o with window = true } rest
          | "-rate" :: n :: rest
            when (match int_of_string_opt n with
                  | Some n -> n >= 0 && n <= 1000
                  | None -> false) ->
              options { o with rate = Some (int_of_string n * 1_000_000) } rest
          | "-date" :: n :: rest when int_of_string_opt n <> None ->
              options { o with date = int_of_string_opt n } rest
          | "-seed" :: n :: rest when int_of_string_opt n <> None ->
              options { o with seed = int_of_string_opt n } rest
          | "-net" :: dir :: rest ->
              options { o with net = Some (Fpath.v dir) } rest
          | "-net-trace" :: rest -> options { o with net_trace = true } rest
          | "-net-lose" :: n :: rest when int_of_string_opt n <> None ->
              options { o with net_lose = int_of_string n :: o.net_lose } rest
          | "-net-out" :: rest -> options { o with net_out = true } rest
          | "-net-pcap" :: f :: rest ->
              options { o with net_pcap = Some (Fpath.v f) } rest
          | "-prof" :: f :: rest ->
              options { o with prof = Some (Fpath.v f) } rest
          | "-net-forward" :: ports :: rest
            when (match List.map int_of_string_opt
                          (String.split_on_char ':' ports) with
                  | [ Some _; Some _ ] -> true
                  | _ -> false) ->
              let ports =
                List.map int_of_string (String.split_on_char ':' ports) in
              options { o with net_forward =
                                 (List.hd ports, List.nth ports 1)
                                 :: o.net_forward } rest
          | "-net-loop" :: n :: rest when int_of_string_opt n <> None ->
              options { o with net_loop = int_of_string_opt n } rest
          | "-cores" :: n :: rest
            when (match int_of_string_opt n with
                  | Some n -> n >= 1 && n <= 16
                  | None -> false) ->
              options { o with cores = int_of_string n } rest
          | "-cores-parallel" :: rest -> options { o with parallel = true } rest
          | ("-jit" | "-jit-check" as a) :: rest ->
              (match !TinyMachineDevices.jit_attach with
               | Some (attach : < Cap.open_in > -> checked:bool -> unit) ->
                   attach (caps :> < Cap.open_in >) ~checked:(a = "-jit-check")
               | None -> failwith (a ^ ": not in this build (tiny-machine-jit's)"));
              options o rest
          | files ->
              (* the kernel's halt code *)
              (match run caps o (image files) with
               | 0 -> Exit.OK
               | n -> Exit.Code n) in
        options { disk_files = []; screen_file = None; audio_file = None;
                  events_file = None; window = false; rate = None;
                  date = None; seed = None; net_loop = None; net = None;
                  net_trace = false; net_lose = []; net_out = false;
                  net_forward = []; net_pcap = None; prof = None; cores = 1;
                  parallel = false } args
  with
  | Exit -> TinyLibSystem.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
  | TinyLibMachine.Error e | Sys_error e -> Exit.Err e

(* (TinyLibSystem.main sets the logs up, by the program's name) *)
let () = TinyLibSystem.main "tiny-machine" main
