(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* mini-qemu has QEMU's command line, the part of it that the Pi
 * kernels' Makefiles use (plan_pi.md, "The kernels it must boot"). Its
 * usage, options and examples are in [help], which is what mini-qemu
 * -h prints. With -smp, the Pi4's cores take turns (plan_pi.md
 * decision 3). QEMU wants 4 cores, but mini-qemu defaults to 1, which
 * is the fastest. *)


let usage = "usage: mini-qemu -M raspi1ap|raspi2b|raspi4b [-m size] [-smp n] [-nographic | -display none] (-kernel image | -device loader,file=F,addr=A | -bios F) [-drive file=F,if=sd] [-serial S]... [-audiodev wav,path=F] [-ips N] [-cores-parallel] [-tinycpu] [-d] [-trace N] [-prof F] [-status N] [-symbols ELF] [-meters [on|off]] [-qmp unix:path,server,nowait]"

(* -h: how, by examples, each one as it runs *)
let help = usage ^ {|
A Raspberry Pi 1 (raspi1ap), 2 (raspi2b: one of its four cores) or 4 (raspi4b), by QEMU's command line; ./mini-pi
gives each kernel its own. For example (Ctrl-A then x quits):
  cd ~/xv6/forks/arm-pi1-bis && mini-qemu -M raspi1ap -kernel kernel.img -nographic
  cd kernels/xv6 && mini-qemu -M raspi1ap -device loader,file=kernel-pi1.img,addr=0x8000 -nographic
  cd ~/xv6/forks/arm64-pi4 && mini-qemu -cpu cortex-a72 -M raspi4b -kernel kernel/kernel -m 2G -smp 1 -nographic
The UART is this terminal, raw. Accepted as QEMU's: -cpu -serial -monitor -append
-netdev -no-reboot, -device usb-kbd, usb-mouse, usb-net (Usernet, QEMU's user net),
-audiodev wav,path=F: what the Pi 1's jack plays (its PWM), a WAV file written at the end;
in a window it is also played, by SDL.
Its own: -ips N, instructions a simulated microsecond (30); -cores-parallel, the
Pi 2's started cores each on a core of the host's (built by OCaml 5; else, and by
default, they take turns: the same run each time); -tinycpu, a device of
tiny-machine's processor, which tiny-machine on mini-9pi then runs natively here
(the Pi 2's memory 257 MB less: machine/raspberry/accel/Tinycpu.mli); -d, unassigned I/O and
undefined instructions logged; -trace N, the Pi4's first N instructions (-N: every
N-th); -prof F, every 1024th PC counted into F; -status N, where the guest is,
every N seconds (-symbols ELF: its PCs named), all on standard error.
A window has meters: the processor and the network watched, a strip of graphs under
the screen and the numbers in the title (-meters off: none; -meters without a
window: a line a second on standard error).
|}

(* the board run in batches; the host's input polled (raw on a
 * terminal, Ctrl-A x to quit), the console's output written, the
 * screen shown 30 times a second of the host's, QMP served.
 *
 * with a window, the board's time ([now], microseconds) is kept
 * from running ahead of the host's: an idle kernel's time skips to its
 * next tick (the WFI), so without it a key held 100ms of a person's
 * time lasted far longer in the board's, and 9pi's usb/kb repeated it
 * (its repeat starts after 160ms: "ls" gave "lsss"). QEMU keeps its
 * clock the host's too. Behind (a busy kernel), the board catches up
 * 30 ms at most ([late]): the time lost beyond is lost, as a slower
 * machine's. The same with a network (-device usb-net). Without
 * either (the tests, session.py's timed keys), it runs as fast as it
 * can, its time the instructions' only.
 *
 * [locked]: what touches the board or [out] between two runs is done
 * inside it, the board's cores going on meanwhile when each is on a
 * domain (Board.locked; else it is the call). Not inside: the wait
 * that paces, the window's picture. *)
let loop caps ~out ~graphics ~network ~qmp ~run ~now ~input ~frame ~key ~pointer ~qmp_poll ~status ~meters ~where ~(locked : (unit -> unit) -> unit) =
  let tty = Unix.isatty Unix.stdin in
  let saved = if tty then Some (Unix.tcgetattr Unix.stdin) else None in
  Option.iter (fun (a : Unix.terminal_io) ->
    Unix.tcsetattr Unix.stdin TCSANOW { a with c_icanon = false; c_echo = false; c_isig = false; c_icrnl = false; c_vmin = 1 }) saved;
  let restore () = Option.iter (fun a -> Unix.tcsetattr Unix.stdin TCSANOW a) saved in
  let open_input = ref true and ctrl_a = ref false in
  let buf = Bytes.create 256 in
  let poll () =
    if !open_input then
      match Unix.select [ Unix.stdin ] [] [] 0.0 with
      | [ _ ], _, _ ->
          let n = try Unix.read Unix.stdin buf 0 256 with Unix.Unix_error _ -> 0 in
          if n = 0 then open_input := false;
          for i = 0 to n - 1 do
            let c = Bytes.get buf i in
            if tty && !ctrl_a && c = 'x' then (restore (); Console.print caps "\nmini-qemu: terminated\n"; exit 0);
            ctrl_a := tty && c = '\001';
            if not !ctrl_a then input c
          done
      | _ -> () in
  (* -meters: the processor and the network watched (Monitor), in a
   * strip under the screen and the window's title; without a window,
   * its line on the standard error each second *)
  let windowed = graphics && Sys.getenv_opt "DISPLAY" <> None in
  (* (in a window unless -meters off, the author's decision of plan_monitor.md: "on by default"; without one, when asked) *)
  let meters = match meters with Some on -> on | None -> windowed in
  let monitor = if meters then Some (Monitor.create ~period:(if windowed then 0.5 else 1.)) else None in
  let stamp = ref 0 in
  let meter m ~width = { Display.stamp = !stamp; text = Monitor.line m; rows = Monitor.height; pixels = Monitor.strip m ~width } in
  let display =
    if windowed then
      (match monitor with
       | Some m -> Sdl_display.create ~meter:(meter m) ~title:"mini-qemu" ()
       | None -> Sdl_display.create ~title:"mini-qemu" ())
    else Display.none in
  let qmp = Option.map Qmp.create qmp in
  let quit () = restore (); exit 0 in
  let last_frame = ref 0. and at_bol = ref true in
  let n = ref 0 in
  (* (and with a network: a guest's wait for an answer, a name's from
   * the name server, is a timeout of its own clock, which an idle
   * kernel's jumps would end before the host's answer came) *)
  let paced = display != Display.none || network in
  (* the host's time when the board's was 0 *)
  let base = ref (CapUnix.gettimeofday caps ()) in
  let late = 0.03 in
  let pace () =
    let ahead = (float_of_int (now ()) /. 1e6) -. (CapUnix.gettimeofday caps () -. !base) in
    if ahead > 0.001 then CapUnix.sleepf caps (min ahead 0.02)
    (* OPTIMIZATION: behind by less than [late], nothing is lost yet: the
     * board catches up while its kernel waits, a wait costing the host
     * nothing. A kernel busy three tenths of the time (a mouse that
     * moves) runs those tenths at the host's 17 million instructions a
     * second, not the board's 30, and each such burst was time lost:
     * the board went at 0.7 of the host's clock with 70% of its own
     * time idle (docs/plans/plan_mini_qemu_speed.md). Short of a key's
     * repeat (160 ms held, above) even on a key held 100.
     * old: else if ahead < 0. then base := !base -. ahead *)
    else if ahead < -. late then base := !base -. (ahead +. late) in
  (try
     while true do
       run ();
       (* (where empties the board's counts: asked once, for both) *)
       if status <> None || monitor <> None then begin
         let cpus = where () in
         Option.iter (fun st -> Status.sample st cpus) status;
         Option.iter (fun m -> Monitor.sample m cpus) monitor
       end;
       if Buffer.length out > 0 then locked (fun () ->
         at_bol := Buffer.nth out (Buffer.length out - 1) = '\n';
         Console.print caps (Buffer.contents out); flush stdout; Buffer.clear out);
       incr n;
       if !n land 15 = 0 then begin
         if paced then pace ();
         (* on its own line, not after a prompt *)
         Option.iter (fun st -> Option.iter (fun l -> Console.eprint caps ((if !at_bol then "" else "\n") ^ "mini-qemu: " ^ l ^ "\n"); at_bol := true)
           (Status.report st ~now:(now ()))) status;
         locked (fun () ->
           poll ();
           Usernet.poll_all ();
           Option.iter (fun q -> qmp_poll q ~quit) qmp);
         let board = now () in
         let now = CapUnix.gettimeofday caps () in
         Option.iter (fun m ->
           if Monitor.tick m ~host:now ~board ~net:(Usernet.totals ()) then begin
             incr stamp;
             if display == Display.none then begin
               Console.eprint caps ((if !at_bol then "" else "\n") ^ "mini-qemu: " ^ Monitor.line m ^ "\n"); at_bol := true
             end
           end) monitor;
         if now -. !last_frame > 1. /. 30. then begin
           last_frame := now;
           let shown = ref None in
           locked (fun () -> shown := frame ());
           Option.iter (fun (g, data) -> display.Display.present g data) !shown;
           (* the mouse's events of a poll synced as one, as QEMU syncs
            * a window's *)
           let evs = display.poll () in
           locked (fun () ->
             List.iter (function Display.Key (u, down) -> key u down | Display.Quit -> quit () | _ -> ()) evs;
             let inputs = List.concat_map (function
               | Display.Motion (dx, dy) -> [ Usb.Rel_x dx; Usb.Rel_y dy ]
               | Display.Button (b, down) -> [ Usb.Button (b, down) ]
               | Display.Wheel v -> [ Usb.Wheel v ]
               | _ -> []) evs in
             if inputs <> [] then pointer inputs)
         end
       end
     done
   with e -> restore (); raise e);
  0

(* -audiodev wav,path=F: the jack's samples kept, and written as a WAV
 * file (16 bits, two channels, the rate the guest's PWM plays at) at
 * any exit, SIGTERM made one. The file is the board's time, not ours:
 * a second of it is a second the guest played, however long the
 * emulator took. *)
let wav_file (caps : < Cap.open_out; .. >) (file : string) : rate:int -> int -> int -> unit =
  let samples = Buffer.create 65536 and played_at = ref 44100 in
  at_exit (fun () ->
    let n = Buffer.length samples in
    let b = Buffer.create (n + 44) in
    let u32 v = Buffer.add_int32_le b (Int32.of_int v) and u16 v = Buffer.add_uint16_le b v in
    Buffer.add_string b "RIFF"; u32 (36 + n); Buffer.add_string b "WAVEfmt "; u32 16; u16 1; u16 2;
    u32 !played_at; u32 (4 * !played_at); u16 4; u16 16; Buffer.add_string b "data"; u32 n;
    Buffer.add_buffer b samples;
    FS.write caps (Fpath.v file) (Buffer.contents b));
  Sys.set_signal Sys.sigterm (Sys.Signal_handle (fun _ -> exit 0));
  fun ~rate left right ->
    played_at := rate;
    Buffer.add_uint16_le samples (left land 0xffff);
    Buffer.add_uint16_le samples (right land 0xffff)

let main (caps : < Cap.argv; Cap.open_in; Cap.open_out; Cap.stdin; Cap.stdout; Cap.stderr; .. >) =
  let args = List.tl (Array.to_list (CapSys.argv caps)) in
  if List.mem "-h" args || List.mem "-help" args || List.mem "--help" args then (Console.print caps help; exit 0);
  let kernel = ref None and machine = ref "" and ips = ref 30 and debug = ref false and usb = ref [] in
  let qmp = ref None and graphics = ref true and wav = ref None in
  let serials = ref [] and drive = ref None and loader = ref None in
  let others = ref [] and pokes = ref [] in
  let ram = ref (2 * 1024 * 1024 * 1024) and smp = ref 1 and trace = ref 0 and prof = ref None in
  let status = ref 0. and symbols = ref None and meters = ref None and cores_parallel = ref false in
  (* the board's random numbers: the host's, 4096 bytes read at a time *)
  let pool = ref "" and next = ref 0 in
  Devices.random := (fun () ->
    if !next + 4 > String.length !pool then begin
      pool := FS.with_open_in caps (fun (ch : Chan.i) -> really_input_string ch.ic 4096) (Fpath.v "/dev/urandom");
      next := 0
    end;
    let at = !next in
    next := at + 4;
    let b i = Char.code !pool.[at + i] in
    b 0 lor (b 1 lsl 8) lor (b 2 lsl 16) lor (b 3 lsl 24));
  (* QEMU's sizes: a number of MB, or with a suffix K, M, G *)
  let size s =
    let n = String.length s in
    let num k = int_of_string (String.sub s 0 k) in
    match s.[n - 1] with
    | 'G' | 'g' -> num (n - 1) lsl 30 | 'M' | 'm' -> num (n - 1) lsl 20 | 'K' | 'k' -> num (n - 1) lsl 10
    | _ -> num n lsl 20 in
  (* key=value options, after the first comma-separated word *)
  let options s = List.filter_map (fun kv -> match String.index_opt kv '=' with
    | Some i -> Some (String.sub kv 0 i, String.sub kv (i + 1) (String.length kv - i - 1)) | None -> None) (String.split_on_char ',' s) in
  let rec parse = function
    | [] -> ()
    | ("-M" | "-machine") :: m :: rest -> machine := List.hd (String.split_on_char ',' m); parse rest
    | "-kernel" :: k :: rest -> kernel := Some k; parse rest
    | "-ips" :: n :: rest -> ips := int_of_string n; parse rest
    | "-cores-parallel" :: rest -> cores_parallel := true; parse rest
    | "-tinycpu" :: rest -> Board.tinycpu := true; parse rest
    | "-d" :: rest -> debug := true; parse rest
    | "-trace" :: n :: rest -> trace := int_of_string n; parse rest
    | "-prof" :: f :: rest -> prof := Some f; parse rest
    | "-status" :: n :: rest -> status := float_of_string n; parse rest
    | "-symbols" :: f :: rest -> symbols := Some f; parse rest
    | "-meters" :: "off" :: rest -> meters := Some false; parse rest
    | "-meters" :: "on" :: rest | "-meters" :: rest -> meters := Some true; parse rest
    | "-device" :: d :: rest when List.mem (List.hd (String.split_on_char ',' d)) [ "usb-kbd"; "usb-mouse"; "usb-net" ] ->
        usb := !usb @ [ List.hd (String.split_on_char ',' d) ];
        (* a network: 10.0.2.3 is the host's name server, the first of
         * /etc/resolv.conf with an IPv4 address *)
        if List.hd (String.split_on_char ',' d) = "usb-net" then begin
          Usernet.clock := CapUnix.gettimeofday caps;
          let lines = match FS.read caps (Fpath.v "/etc/resolv.conf") with t -> String.split_on_char '\n' t | exception Sys_error _ -> [] in
          let words l = List.filter (fun w -> w <> "") (String.split_on_char ' ' l) in
          match List.find_map (fun l -> match words l with [ "nameserver"; a ] when not (String.contains a ':') -> Some a | _ -> None) lines with
          | Some a -> (try Usernet.resolver := Unix.inet_addr_of_string a with Failure _ -> ())
          | None -> ()
        end;
        parse rest
    | "-device" :: d :: rest when List.hd (String.split_on_char ',' d) = "loader" ->
        let o = options d in
        (* (cpu-num other than 0: where another core starts, QEMU's
         * raspi2b having four) *)
        (* (old: | _, _, Some n when n <> "0" -> (), the one core; now
         * the Pi 2's other cores start there, Board.start_core, and a
         * word may be put in memory: data=, data-len=4) *)
        (match List.assoc_opt "file" o, List.assoc_opt "addr" o, List.assoc_opt "cpu-num" o with
         | None, Some a, None when List.mem_assoc "data" o -> pokes := (int_of_string a, int_of_string (List.assoc "data" o)) :: !pokes
         | _, Some a, Some n when n <> "0" -> others := (int_of_string n, int_of_string a) :: !others
         | _, _, Some n when n <> "0" -> ()
         | Some f, Some a, _ -> loader := Some (f, int_of_string a)
         | _ -> Console.eprint caps "mini-qemu: -device loader needs file= and addr=\n"; exit 2);
        parse rest
    | "-bios" :: f :: rest -> loader := Some (f, 0x8000); parse rest
    | "-drive" :: d :: rest ->
        let o = options ("drive," ^ d) in
        drive := Some (List.assoc "file" o, List.assoc_opt "snapshot" o = Some "on"); parse rest
    | "-serial" :: s :: rest -> serials := !serials @ [ s ]; parse rest
    | "-qmp" :: q :: rest -> qmp := Some q; parse rest
    | "-audiodev" :: a :: rest ->
        (match String.split_on_char ',' a with
         | "wav" :: options ->
             List.iter (fun o -> if String.length o > 5 && String.sub o 0 5 = "path=" then wav := Some (String.sub o 5 (String.length o - 5))) options;
             if !wav = None then wav := Some "qemu.wav"
         | _ -> Console.eprint caps ("mini-qemu: -audiodev " ^ a ^ ": only wav,path=F\n"); exit 2);
        parse rest
    | "-display" :: "none" :: rest -> graphics := false; parse rest
    | "-nographic" :: rest -> graphics := false; parse rest
    | "-m" :: m :: rest -> ram := size (List.hd (String.split_on_char ',' m)); parse rest
    | "-smp" :: n :: rest -> smp := int_of_string (List.hd (String.split_on_char ',' n)); parse rest
    | ("-monitor" | "-device" | "-append" | "-D" | "-display" | "-cpu" | "-netdev") :: _ :: rest -> parse rest
    | ("-no-reboot" | "-S") :: rest -> parse rest
    | a :: _ -> Console.eprint caps (Printf.sprintf "mini-qemu: unknown option %s\n%s   (-h: how)\n" a usage); exit 2 in
  parse args;
  match !kernel, !loader with
  | None, None -> Console.eprint caps (usage ^ "   (-h: how)\n"); 2
  | _ when not (List.mem !machine [ "raspi1ap"; "raspi2b"; "raspi4b" ]) ->
      Console.eprint caps (Printf.sprintf "mini-qemu: machine %s not (yet) supported\n" !machine); 2
  | _ when !machine = "raspi4b" && (!smp < 1 || !smp > 4) ->
      Console.eprint caps "mini-qemu: raspi4b: -smp 1 to 4\n"; 2
  | kernel, loader ->
      (* the profile written at any exit: Ctrl-A x, QMP's quit, the
       * window closed, and SIGTERM (a test script's kill) made one *)
      Option.iter (fun f ->
        Prof.start ~every:1024;
        at_exit (fun () -> Out_channel.with_open_bin f (fun oc -> output_string oc (Prof.contents ())));
        Sys.set_signal Sys.sigterm (Sys.Signal_handle (fun _ -> exit 0))) !prof;
      let log s = if !debug || !trace <> 0 then Console.eprint caps ("mini-qemu: " ^ s ^ "\n") in
      let out = Buffer.create 256 in
      (* -symbols ELF, for -status: none when not an ELF (9pi's
       * Plan 9 a.out) *)
      let symbols = match !symbols with
        | None -> []
        | Some f ->
            (try Elf.symbols (FS.read caps (Fpath.v f)) with
             | Sys_error m | Elf.Bad m -> Console.eprint caps ("mini-qemu: -symbols: " ^ m ^ "\n"); []
             | Invalid_argument _ | Not_found -> Console.eprint caps ("mini-qemu: -symbols " ^ f ^ ": no symbols read\n"); []) in
      let status = if !status > 0. then Some (Status.create ~clock:(CapUnix.gettimeofday caps) ~every:!status ~symbols) else None in
      (* the serials, QEMU's order: the PL011, the mini UART; stdio (or
       * mon:stdio) the console, null or absent nowhere; with none said,
       * the PL011 on stdio *)
      let serials = if !serials = [] then [ "stdio" ] else !serials in
      let target i = match List.nth_opt serials i with
        | Some ("stdio" | "mon:stdio") -> Buffer.add_char out
        | Some "null" | None -> ignore
        | Some s -> Console.eprint caps ("mini-qemu: -serial " ^ s ^ ": only stdio, mon:stdio, null\n"); exit 2 in
      let read f = match FS.read caps (Fpath.v f) with
        | image -> image
        | exception Sys_error m -> Console.eprint caps ("mini-qemu: " ^ m ^ "\n"); exit 1 in
      if !machine = "raspi4b" then begin
        let sd = Option.map (fun (f, snapshot) -> Storage.file f ~snapshot) !drive in
        let board = Pi4.create { ram_size = !ram; ips = !ips; log; serial = target 0; trace = !trace; cores = !smp; usb_devices = !usb; sd } in
        (match kernel with
         | Some k ->
             let image = read k in
             if String.length image >= 4 && String.sub image 0 4 = "\127ELF" then
               (try Pi4.load_elf board image with Elf.Bad m -> Console.eprint caps ("mini-qemu: " ^ k ^ ": " ^ m ^ "\n"); exit 1)
             else Pi4.load_raw board image
         | None -> Console.eprint caps "mini-qemu: raspi4b: -kernel only\n"; exit 2);
        (* the Pi4's framebuffer in the window and QMP's
         * screendump; the USB keyboard and mouse on its DWC2 *)
        let machine = { Qmp.screen = (fun () -> Pi4.screen board); send_keys = Pi4.send_keys board;
                        key = Pi4.key board; pointer = Pi4.pointer board } in
        loop caps ~out ~graphics:!graphics ~network:(List.mem "usb-net" !usb) ~qmp:!qmp ~run:(fun () -> Pi4.run board ~batch:4096) ~now:(fun () -> Pi4.now board) ~input:(Pi4.input board)
          ~frame:(fun () -> Pi4.frame board) ~key:(Pi4.key board) ~pointer:(Pi4.pointer board)
          ~qmp_poll:(fun q ~quit -> Qmp.poll q machine ~quit) ~status ~meters:!meters ~where:(fun () -> Pi4.where board) ~locked:(fun f -> f ())
      end
      else begin
        let console = match List.nth_opt serials 1 with Some ("stdio" | "mon:stdio") -> 1 | _ -> 0 in
        let sd = Option.map (fun (f, snapshot) -> Storage.file f ~snapshot) !drive in
        let pi2 = !machine = "raspi2b" in
        (* (asked where it cannot be: said, and the turns) *)
        if !cores_parallel && not (pi2 && Parallel.available) then
          Console.eprint caps ("mini-qemu: -cores-parallel: " ^ (if pi2 then "this mini-qemu was built by an OCaml without domains (OCaml 5 has them)" else "raspi2b only") ^ "; the cores take turns\n");
        Board.cores_parallel := !cores_parallel;
        let board = Board.create { pi2; ram_size = (if pi2 then 1024 else 512) * 1024 * 1024; ips = !ips; log; usb_devices = !usb; sd;
                                   serial0 = target 0; serial1 = target 1; console } in
        (* the jack: to the WAV file asked for, and in a window to the host's
         * sound card *)
        let sinks = (match !wav with Some f -> [ wav_file caps f ] | None -> [])
                    @ (if !graphics && Sys.getenv_opt "DISPLAY" <> None then [ Sdl_display.audio () ] else []) in
        if sinks <> [] then Board.set_audio board (fun ~rate left right -> List.iter (fun sink -> sink ~rate left right) sinks);
        (match kernel, loader with
         | _, Some (f, addr) -> Board.load_raw board ~addr (read f)
         | Some k, None -> Board.load_kernel board (read k)
         | None, None -> ());
        if pi2 then List.iter (fun (n, addr) -> Board.start_core board n ~addr) !others;
        List.iter (fun (addr, v) -> Board.poke board ~addr v) !pokes;
        loop caps ~out ~graphics:!graphics ~network:(List.mem "usb-net" !usb) ~qmp:!qmp ~run:(fun () -> Board.run board ~batch:4096) ~now:(fun () -> Board.now board) ~input:(Board.input board)
          ~frame:(fun () -> Board.frame board) ~key:(Board.key board) ~pointer:(Board.pointer board) ~qmp_poll:(fun q ~quit ->
            Qmp.poll q { Qmp.screen = (fun () -> Board.screen board); send_keys = Board.send_keys board;
                         key = Board.key board; pointer = Board.pointer board } ~quit)
          ~status ~meters:!meters ~where:(fun () -> Board.where board) ~locked:(Board.locked board)
      end

let () = Cap.main (fun caps -> CapStdlib.exit caps (main caps))
