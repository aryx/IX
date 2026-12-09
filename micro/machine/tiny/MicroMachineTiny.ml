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
  "usage: micro-machine [-m megs] [-d disk] image\n\
   Runs an image of u-IX's machine (micro/docs/machine.md) at the\n\
   console. -m: the memory in MiB (4, under 8); -d: the disk's file, made empty\n\
   (2 MiB) if there is none. The exit status is the program's; 2 for an\n\
   uncaught exception, 3 for a fault.\n"

type caps = < Cap.open_in; Cap.open_out; Cap.stdin; Cap.stdout; Cap.stderr;
              Cap.keyboard >

(*****************************************************************************)
(* The host: t-IX's *)
(*****************************************************************************)

(* The console's bytes, read a block at a time; what was printed shown
 * before a read waits (a prompt). *)
let console (caps : caps) (m : Machine.t) : unit =
  let input = ref "" and next = ref 0 in
  m.put <- (fun c -> TSys.print caps (String.make 1 c));
  m.get <-
    (fun () ->
      if !next >= String.length !input then begin
        TSys.flush caps;
        input := TSys.read (TSys.fd_stdin caps) 4096;
        next := 0
      end;
      if !input = "" then -1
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
  let rec args (l : string list) : bool =
    match l with
    | "-m" :: n :: rest -> megs := int_of_string n; args rest
    | "-d" :: d :: rest -> disk := d; args rest
    | [ f ] when f <> "-h" -> file := f; true
    | _ -> false
  in
  if not (args (List.tl (Array.to_list argv))) then Exit.Err help
  else if !megs >= 8 then
    (* a tiny-ml block's size is under 2^21 words (runtime/ml/ml.c) *)
    Exit.Err "-m: under 8 MiB on t-IX"
  else begin
    let image = TSys.read_file caps (Fpath.v !file) in
    let m = Machine.create !megs image false in
    console caps m;
    if !disk <> "" then attach caps m (Fpath.v !disk);
    let status = Machine.run m in
    TSys.flush caps;
    if status = 0 then Exit.OK else Exit.Code status
  end

let () = TSys.main "micro-machine" (fun caps argv -> main (caps :> caps) argv)
