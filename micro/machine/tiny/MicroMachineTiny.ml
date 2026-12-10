(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-machine on t-IX: the machine (Machine.ml) given t-IX's console
 * and files, as MicroMachine.ml gives it Unix's. The console only, so
 * far: no window, and an image in its binary form alone (micro-ml's
 * output), not the text that MicroMachine.ml assembles.
 *)
module TSys = TinyLibSystem

let help : string =
  "usage: micro-machine [-m megs] [-d disk] [-save state] [-resume] image\n\
   Runs an image of u-IX's machine (micro/docs/machine.md) at the\n\
   console. -m: the memory in MiB (4, under 8); -d: the disk's file, made empty\n\
   (2 MiB) if there is none; -save: at the end of the console's input,\n\
   the machine's registers and memory written to the file, the machine\n\
   stopped; -resume: image is such a state (MicroMachine.ml's too), the\n\
   machine goes on from there, with the disk it had. The exit status is\n\
   the program's; 2 for an uncaught exception, 3 for a fault.\n"

type caps = < Cap.open_in; Cap.open_out; Cap.stdin; Cap.stdout; Cap.stderr;
              Cap.keyboard >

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

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

let main (caps : caps) (argv : string array) : Exit.t =
  let megs = ref 4 and disk = ref "" and file = ref "" in
  let save = ref "" and resume = ref false in
  let rec args (l : string list) : bool =
    match l with
    | "-m" :: n :: rest -> megs := int_of_string n; args rest
    | "-d" :: d :: rest -> disk := d; args rest
    | "-save" :: f :: rest -> save := f; args rest
    | "-resume" :: rest -> resume := true; args rest
    | [ f ] when f <> "-h" -> file := f; true
    | _ -> false
  in
  if not (args (List.tl (Array.to_list argv))) then Exit.Err help
  else begin
    let image = TSys.read_file caps (Fpath.v !file) in
    (* a state's memory, its size less the registers' 28 bytes *)
    if !resume then megs := String.length image / (1024 * 1024);
    (* a tiny-ml block's size is under 2^21 words (runtime/ml/ml.c) *)
    if !megs >= 8 then Exit.Err "the memory: under 8 MiB on t-IX"
    else begin
      let m =
        if !resume then Machine.resume image false
        else Machine.create !megs image false
      in
      console caps m (!save <> "");
      if !disk <> "" then attach caps m (Fpath.v !disk);
      let status =
        try Machine.run m
        with Machine.Pause ->
          TSys.write_file caps (Fpath.v !save) (Machine.state m);
          0
      in
      TSys.flush caps;
      if status = 0 then Exit.OK else Exit.Code status
    end
  end

let () = TSys.main "micro-machine" (fun caps argv -> main (caps :> caps) argv)
