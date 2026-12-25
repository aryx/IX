(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineMix.mli *)

module U = TinyMachineUnix

let usage = {|usage: tiny-machine [-d disk [-d disk]] [-cores n] [-window]
         [-keys file] [-net dir] [-rate n] [-jit | -jit-check] image
|}

(*****************************************************************************)
(* The console *)
(*****************************************************************************)

(* A ^C (Plan 9's interrupt note, DEL at the console), given to the
 * machine at its next poll, as TinyMachine's *)
let interrupted = ref false

(* The keys come through a pipe that a reader process fills from the
 * console, its read waiting in the machine's place. [None]: the input
 * is not a console, and was read whole. *)
type keys = { mutable reader : (Unix.file_descr * int) option }

let console_open (caps : < Cap.stdin; Cap.signal; Cap.fork; Cap.pipe;
                           Cap.exit; .. >)
    (keys : keys) (window : bool) (k : TinyMachineDevices.console) =
  if not k.opened then begin
    k.opened <- true;
    (* (with a window, the keys are the window's) *)
    if window then ()
    else if not (Unix.isatty (U.stdin_fd caps)) then (
      k.queue <- U.read_all (U.stdin_fd caps);
      k.eof <- true)
    else begin
      CapSys.set_signal caps Sys.sigint
        (Sys.Signal_handle (fun _ -> interrupted := true));
      let r, w = CapUnix.pipe caps ~cloexec:false () in
      match CapUnix.fork caps () with
      | 0 ->
          (* the reader: a line at a time, as the console gives them,
           * until its end *)
          Unix.close r;
          let b = Bytes.create 256 in
          let rec copy () =
            match Unix.read (U.stdin_fd caps) b 0 256 with
            | 0 -> ()
            | n -> ignore (Unix.write w b 0 n); copy ()
            | exception Unix.Unix_error (Unix.EINTR, _, _) -> copy () in
          copy ();
          CapUnix._exit caps 0
      | pid ->
          Unix.close w;
          keys.reader <- Some (r, pid)
    end
  end

(* the keys come, when the pipe holds some: its length on Plan 9 is
 * the bytes waiting (pipestat's qlen; 0 on Linux, whose console is
 * then not read) *)
let console_poll (keys : keys) (k : TinyMachineDevices.console) =
  if !interrupted then (
    interrupted := false;
    TinyMachineDevices.console_type k "\003");
  match keys.reader with
  | Some (r, _) when not k.eof && k.next >= String.length k.queue ->
      if (Unix.fstat r).st_size > 0 then begin
        let b = Bytes.create 256 in
        match Unix.read r b 0 256 with
        | 0 -> k.eof <- true
        | n -> k.queue <- Bytes.sub_string b 0 n; k.next <- 0
        | exception Unix.Unix_error (Unix.EINTR, _, _) -> ()
      end
  | _ -> ()

(*****************************************************************************)
(* The speaker *)
(*****************************************************************************)

(* The machine's speaker plays signed bytes, TinyMachineDevices.hz
 * (8,000) a second; mini-9pi's /dev/audio takes pairs of 16-bit samples
 * (the left ear, the right one), 44,100 pairs a second. Each byte
 * becomes 5 or 6 pairs, so that 8,000 bytes make 44,100 pairs: the
 * k-th byte's pairs end at the (k + 1) * 44,100 / 8,000-th, k counted
 * from 0 to 7,999 and again (the same 44,100 pairs a second). The
 * device's speed could be set to 8,000 instead (/dev/volume's
 * "speed 8000"), but it is the board's: every other program's sound
 * would change with it. *)
type speaker = { fd : Unix.file_descr; mutable k : int }

let device_hz = 44100

(* [None] where /dev/audio does not open: under QEMU, which has no PWM,
 * and on boards whose sound mini-9pi has not yet (Devaudio: the Pi 1's
 * only); the machine then plays to no one *)
let speaker_open (caps : < Cap.open_out; .. >) : speaker option =
  match U.open_out_fd caps "/dev/audio" with
  | fd -> Some { fd; k = 0 }
  | exception Unix.Unix_error _ -> None

let speaker_write (sp : speaker) (samples : string) : unit =
  let hz = TinyMachineDevices.hz in
  let b = Buffer.create (String.length samples * 24) in
  String.iter (fun c ->
    (* the signed byte as a 16-bit sample: its high byte, the low byte
     * 0 and first; for both ears *)
    let n = ((sp.k + 1) * device_hz / hz) - (sp.k * device_hz / hz) in
    for _i = 1 to n do
      Buffer.add_char b '\000'; Buffer.add_char b c;
      Buffer.add_char b '\000'; Buffer.add_char b c
    done;
    sp.k <- (sp.k + 1) mod hz) samples;
  U.write_all sp.fd (Buffer.contents b)

(*****************************************************************************)
(* The machine *)
(*****************************************************************************)

(* the console looked at every [polled] instructions: a system call
 * each, so not every 1,024 as on Linux *)
let polled = 0x4000

(* With a window, the machine runs between two of its polls (a tick of
 * 20 ms at most apart) the instructions due at its rate since the last
 * slice, a quarter of a second's at most, and for 20 ms of the host's
 * time at most: on a host slower than the rate, the machine's time is
 * then slower than the host's, and the window still answers. *)
let slice = 0.02

(* -keys: with a window, a line to the file when what it says changed,
 * once a second at most: the key bytes the window gave the console, and
 * those the machine read (the others still wait in the console's
 * queue). It tells keys lost from keys not read yet when the machine is
 * slow; a session under QEMU gives '#c/cons', the serial line. *)
type keys_log = { fd : Unix.file_descr; mutable said : int * int;
                  mutable at : float }

let keys_report (log : keys_log) (w : TinyMachineMixWindow.t)
    (k : TinyMachineDevices.console) (now : float) : unit =
  if now -. log.at >= 1. then begin
    log.at <- now;
    let given = TinyMachineMixWindow.given w in
    let counts = (given, given - (String.length k.queue - k.next)) in
    if counts <> log.said then begin
      log.said <- counts;
      U.write_all log.fd
        (Printf.sprintf "tiny-machine: keys: %d given, %d read\n" given
           (snd counts))
    end
  end

(* A disk's file read into its image as the kernel uses it, 64 KB at
 * the first use of one of its blocks (the disk's [needs]), and a block
 * the kernel wrote, written to the file, as TinyMachine's. The file
 * stays open for the machine's life.
 * opti: the 64 KB that the kernel uses only. t-IX's start touches a
 * part of its 58 MB of disks, and m-IX's reads of them were most of
 * that start under mini-qemu (cat of the 50 MB one alone, 38 s).
 * old: the whole file at once, before the boot, by the same loop.
 * opti: read by the kernel straight into the image (Unix.read_bigarray).
 * From 64 KB pieces, each copied into the image a byte at a time by
 * OCaml's code, the copy was 35% of mini-qemu's instructions from t-ix
 * typed to t-IX's prompt.
 * old: U.read_pieces fd (fun chunk at k ->
 *        TinyMachineCPU.blit_bytes chunk 0 d at k) *)
let chunk = 65536

let disk_in (caps : < Cap.open_in; .. >) (f : Fpath.t)
    : TinyMachineCPU.memory * (int -> unit) =
  let fd = U.open_in_fd caps (Fpath.to_string f) in
  let size = U.size fd in
  let d = TinyMachineCPU.memory size in
  let loaded = Bytes.make ((size + chunk - 1) / chunk) '\000' in
  let rec go at upto =
    if at < upto then
      match Unix.read_bigarray fd d at (upto - at) with
      | 0 -> ()
      | k -> go (at + k) upto
  in
  let needs b =
    let c = b * TinyMachineDevices.bsize / chunk in
    if Bytes.get loaded c = '\000' then begin
      Bytes.set loaded c '\001';
      ignore (Unix.lseek fd (c * chunk) Unix.SEEK_SET);
      go (c * chunk) (min size ((c + 1) * chunk))
    end in
  d, needs

let disk_out (fd : Unix.file_descr) (d : TinyMachineCPU.memory) (b : int) =
  let n = TinyMachineDevices.bsize in
  let block = Bytes.create n in
  TinyMachineCPU.blit_to_bytes d (b * n) block 0 n;
  ignore (Unix.lseek fd (b * n) Unix.SEEK_SET);
  ignore (Unix.write fd block 0 n)

let run (caps : < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in;
                  Cap.open_out; Cap.readdir; Cap.signal; Cap.fork; Cap.pipe;
                  Cap.kill; Cap.clock; Cap.exit; Cap.draw; Cap.mouse;
                  Cap.keyboard; .. >)
    (disk_files : Fpath.t list) (cores : int) (window : bool)
    (keys_file : string option) (net : Fpath.t option) (image : string)
    : int =
  (* (946684800: 2000-01-01 in Unix's seconds) *)
  TinyMachineDevices.date :=
    int_of_float (CapUnix.time caps ()) - 946684800;
  TinyMachineDevices.cores := cores;
  (* the disks, each the file's, or a blank one of 8 MB; each block the
   * kernel writes, written to the file at once *)
  let disks = List.map (fun f ->
      if CapSys.file_exists caps (Fpath.to_string f) then disk_in caps f
      else begin
        let n = 8 * 1024 * 1024 in
        TinyLibSystem.write_file caps f (String.make n '\000');
        TinyMachineCPU.memory n, ignore
      end) disk_files in
  let disk_fds =
    List.map (fun f -> U.open_out_fd caps (Fpath.to_string f)) disk_files in
  let w = if window then Some (TinyMachineMixWindow.open_ caps) else None in
  let put ch =
    TinyLibSystem.print caps (String.make 1 ch);
    TinyLibSystem.flush caps;
    Option.iter
      (fun w -> TinyMachineMixWindow.console w (String.make 1 ch)) w in
  let keys = { reader = None } in
  (* -net dir: the wire's other end, its documents dir's files, as
   * TinyMachineMain's without -net-out: there is no helper to fetch a
   * page or decode a picture on m-IX. [give] reaches the machine made
   * below by a reference. *)
  let machine = ref None in
  let give after packet =
    Option.iter (fun mc -> TinyMachineDevices.net_give mc ~after packet)
      !machine in
  let send = Option.map (fun dir ->
      TinyMachinePeer.send
        (TinyMachinePeer.create ~give ~said:(fun _ _ -> ())
           ~document:(TinyMachineFiles.document caps dir None false)
           ~store:(TinyMachineFiles.store caps dir) ~outside:None)) net in
  let speaker = speaker_open caps in
  let hear samples = Option.iter (fun sp -> speaker_write sp samples) speaker in
  let mc : TinyMachineDevices.machine =
    TinyMachineDevices.create ~put ~on_open:(console_open caps keys window)
      ~send ~hear ~disks:(List.map fst disks) ~events:None image in
  machine := Some mc;
  List.iteri (fun n (fd, (disk, needs)) ->
      mc.disks.(n).wrote <- disk_out fd disk;
      mc.disks.(n).needs <- needs)
    (List.combine disk_fds disks);
  let env = TinyMachineDevices.env mc in
  (* the other cores, in turns: a slice of each after core 0's *)
  let others =
    List.init (cores - 1) (fun k ->
      let h = TinyMachineDevices.core mc (k + 1) in
      h, TinyMachineDevices.env h) in
  let halted n =
    Option.iter (fun (_, pid) -> CapUnix.kill caps pid Sys.sigkill)
      keys.reader;
    n in
  (* each core to the next 1,024th instruction of core 0's; the
   * speaker's samples due every [polled] instructions (2 ms of the
   * machine's), well within its ring's second *)
  let step () =
    let t = mc.now + 1 in
    if speaker <> None && t land (polled - 1) = 0 then
      TinyMachineDevices.speaker_hear mc;
    TinyMachineDevices.ticks mc env (1024 - (t land 1023));
    List.iter (fun (h, env) ->
      TinyMachineDevices.ticks h env (1024 - (t land 1023))) others in
  let now = CapUnix.gettimeofday caps in
  try
    (match w with
     | None ->
         while true do
           if (mc.now + 1) land (polled - 1) = 0 then
             console_poll keys mc.cons;
           step ()
         done
     | Some w ->
         let last = ref (now ()) in
         let log = Option.map (fun f ->
             { fd = U.open_out_fd caps f; said = (-1, -1); at = 0. })
             keys_file in
         while true do
           TinyMachineMixWindow.poll w mc;
           Option.iter (fun log -> keys_report log w mc.cons (now ())) log;
           let start = now () in
           let due =
             truncate
               (float_of_int !TinyMachineDevices.rate
                *. Float.min 0.25 (start -. !last)) in
           last := start;
           (* the instructions left of [due], each step's counted by the
            * clock's difference in 32 bits: mc.now wraps (at 2^32, and
            * at 2^30 with mini-ml's 31-bit ints on arm), so it is never
            * compared with a time to come. mc.now < mc.now + due
            * stopped the machine for good 134 s into its time, at
            * 8 million a second, under mini-ml on mini-9pi. *)
           let left = ref due in
           (* opti: a core asleep (after a wfi, its timer far: an idle
            * tiny-kernel's) has only its time to move, at once up to
            * its next event, not 1,024 instructions a step; an idle t-IX
            * took 45% of QEMU's processor under m-IX.
            * old: the steps below alone *)
           if others = [] && speaker = None && TinyMachineDevices.asleep mc
           then begin
             let k = min !left (TinyMachineDevices.calm mc) in
             if k > 0 then begin
               TinyMachineDevices.ticks mc env k;
               left := !left - k
             end
           end;
           (* (the clock asked every 16 steps: a system call too) *)
           while !left > 0 && now () -. start < slice do
             for _i = 1 to 16 do
               if !left > 0 then begin
                 let before = mc.now in
                 step ();
                 left := !left - TinyMachineCPU.m32 (mc.now - before)
               end
             done
           done
         done);
    0
  with TinyMachineDevices.Halt n -> halted n

let main (caps : < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in;
                   Cap.open_out; Cap.readdir; Cap.signal; Cap.fork; Cap.pipe;
                   Cap.kill; Cap.clock; Cap.exit; Cap.draw; Cap.mouse;
                   Cap.keyboard; .. >)
    (argv : string array) : Exit.t =
  TinyMachineCPU.memsize := TinyMachineDevices.memsize;
  let positive n =
    match int_of_string_opt n with Some n -> n >= 1 | None -> false in
  let keys_file = ref None in
  let net = ref None in
  let rec options disks cores window = function
    | ("-h" | "--help") :: _ -> TinyLibSystem.print caps usage; Exit.OK
    | "-d" :: f :: rest -> options (disks @ [ Fpath.v f ]) cores window rest
    | "-cores" :: n :: rest when positive n && int_of_string n <= 16 ->
        options disks (int_of_string n) window rest
    | "-window" :: rest -> options disks cores true rest
    | "-keys" :: f :: rest ->
        keys_file := Some f;
        options disks cores window rest
    | "-net" :: dir :: rest ->
        net := Some (Fpath.v dir);
        options disks cores window rest
    (* (in millions of instructions a second, as the host's -rate) *)
    | "-rate" :: n :: rest when positive n ->
        TinyMachineDevices.rate := int_of_string n * 1_000_000;
        options disks cores window rest
    (* (tiny-machine-jit's, tiny/TinyMachine/jit/arm32/, as the host's -jit) *)
    | ("-jit" | "-jit-check" as a) :: rest ->
        (match !TinyMachineDevices.jit_attach with
         | Some (attach : < Cap.open_in > -> checked:bool -> unit) ->
             attach (caps :> < Cap.open_in >) ~checked:(a = "-jit-check")
         | None -> failwith (a ^ ": not in this build (tiny-machine-jit's)"));
        options disks cores window rest
    | [ f ] when f.[0] <> '-' ->
        (* (under mini-qemu -tinycpu: the processor run by mini-qemu, in
         * place of the JIT or the interpreter) *)
        if TinyMachineMixCpu.use () then
          TinyLibSystem.eprint caps
            "tiny-machine: the processor run by mini-qemu (Tinycpu)\n";
        let image =
          TinyMachineCPU.image f (TinyLibSystem.read_file caps (Fpath.v f)) in
        (* the kernel's halt code *)
        (match run caps disks cores window !keys_file !net image with
         | 0 -> Exit.OK
         | n -> Exit.Code n)
    | _ -> TinyLibSystem.eprint caps usage; Exit.Code 2 in
  try options [] 1 false (List.tl (Array.to_list argv))
  with TinyLibMachine.Error e | Sys_error e -> Exit.Err e

let () = TinyLibSystem.main "tiny-machine" main
