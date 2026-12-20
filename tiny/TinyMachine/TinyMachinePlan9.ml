(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachinePlan9.mli *)

module U = TinyMachineUnix

let usage = {|usage: tiny-machine [-d disk [-d disk]] [-cores n] image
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
    (keys : keys) (k : TinyMachineDevices.console) =
  if not k.opened then begin
    k.opened <- true;
    if not (Unix.isatty (U.stdin_fd caps)) then (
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
(* The machine *)
(*****************************************************************************)

(* the console looked at every [polled] instructions: a system call
 * each, so not every 1,024 as on Linux *)
let polled = 0x4000

let run (caps : < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in;
                  Cap.open_out; Cap.readdir; Cap.signal; Cap.fork; Cap.pipe;
                  Cap.kill; Cap.clock; Cap.exit; .. >)
    (disk_files : Fpath.t list) (cores : int) (image : string) : int =
  (* (946684800: 2000-01-01 in Unix's seconds) *)
  TinyMachineDevices.date :=
    int_of_float (CapUnix.time caps ()) - 946684800;
  TinyMachineDevices.cores := cores;
  (* the disks, each the file's, or a blank one of 8 MB; each block the
   * kernel writes, written to the file at once *)
  let disks = List.map (fun f ->
      if CapSys.file_exists caps (Fpath.to_string f) then
        Bytes.of_string (TinyLibSystem.read_file caps f)
      else begin
        let blank = Bytes.make (8 * 1024 * 1024) '\000' in
        TinyLibSystem.write_file caps f (Bytes.to_string blank);
        blank
      end) disk_files in
  let disk_fds =
    List.map (fun f -> U.open_out_fd caps (Fpath.to_string f)) disk_files in
  let put ch =
    TinyLibSystem.print caps (String.make 1 ch);
    TinyLibSystem.flush caps in
  let keys = { reader = None } in
  let mc : TinyMachineDevices.machine =
    TinyMachineDevices.create ~put ~on_open:(console_open caps keys)
      ~send:None ~hear:(fun _ -> ()) ~disks ~events:None image in
  List.iteri (fun n (fd, disk) -> mc.disks.(n).wrote <- (fun b ->
    ignore (Unix.lseek fd (b * TinyMachineDevices.bsize) Unix.SEEK_SET);
    ignore (Unix.write fd disk (b * TinyMachineDevices.bsize)
              TinyMachineDevices.bsize))) (List.combine disk_fds disks);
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
  try
    while true do
      let t = mc.now + 1 in
      if t land (polled - 1) = 0 then console_poll keys mc.cons;
      TinyMachineDevices.ticks mc env (1024 - (t land 1023));
      List.iter (fun (h, env) ->
        TinyMachineDevices.ticks h env (1024 - (t land 1023))) others
    done;
    0
  with TinyMachineDevices.Halt n -> halted n

let main (caps : < Cap.stdin; Cap.stdout; Cap.stderr; Cap.open_in;
                   Cap.open_out; Cap.readdir; Cap.signal; Cap.fork; Cap.pipe;
                   Cap.kill; Cap.clock; Cap.exit; .. >)
    (argv : string array) : Exit.t =
  TinyMachineCPU.memsize := TinyMachineDevices.memsize;
  let rec options disks cores = function
    | ("-h" | "--help") :: _ -> TinyLibSystem.print caps usage; Exit.OK
    | "-d" :: f :: rest -> options (disks @ [ Fpath.v f ]) cores rest
    | "-cores" :: n :: rest
      when (match int_of_string_opt n with
            | Some n -> n >= 1 && n <= 16
            | None -> false) ->
        options disks (int_of_string n) rest
    | [ f ] when f.[0] <> '-' ->
        let image =
          TinyMachineCPU.image f (TinyLibSystem.read_file caps (Fpath.v f)) in
        (* the kernel's halt code *)
        (match run caps disks cores image with
         | 0 -> Exit.OK
         | n -> Exit.Code n)
    | _ -> TinyLibSystem.eprint caps usage; Exit.Code 2 in
  try options [] 1 (List.tl (Array.to_list argv))
  with TinyLibMachine.Error e | Sys_error e -> Exit.Err e

let () = TinyLibSystem.main "tiny-machine" main
