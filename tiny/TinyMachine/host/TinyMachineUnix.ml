(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineUnix.mli *)

let stdin_fd (_ : < Cap.stdin; .. >) = Unix.stdin
let stdout_fd (_ : < Cap.stdout; .. >) = Unix.stdout

let open_in_fd (_ : < Cap.open_in; .. >) (file : string) =
  Unix.openfile file [ Unix.O_RDONLY ] 0
let open_out_fd (_ : < Cap.open_out; .. >) (file : string) =
  Unix.openfile file [ Unix.O_WRONLY ] 0

let write_all (fd : Unix.file_descr) (s : string) : unit =
  let rec go off =
    if off < String.length s then
      match Unix.write_substring fd s off (String.length s - off) with
      | k -> go (off + k)
      | exception Unix.Unix_error (Unix.EINTR, _, _) -> go off
  in
  try go 0 with Unix.Unix_error (Unix.EPIPE, _, _) -> ()

let read_pieces (fd : Unix.file_descr) (put : Bytes.t -> int -> int -> unit)
    : unit =
  let chunk = Bytes.create 65536 in
  let rec go at =
    match Unix.read fd chunk 0 65536 with
    | 0 -> ()
    | k -> put chunk at k; go (at + k)
    | exception Unix.Unix_error (Unix.EINTR, _, _) -> go at
  in
  go 0

let read_all (fd : Unix.file_descr) : string =
  let b = Buffer.create 1024 in
  read_pieces fd (fun chunk _ k -> Buffer.add_subbytes b chunk 0 k);
  Buffer.contents b

let size (fd : Unix.file_descr) : int =
  let n = Unix.lseek fd 0 Unix.SEEK_END in
  ignore (Unix.lseek fd 0 Unix.SEEK_SET);
  n

(* (what is buffered written first, or the helper's lines would come
 * before ours) *)
let spawn (_ : < Cap.exec; Cap.stdout; Cap.stderr; .. >) (prog : string)
    (args : string list)
    ~(stdin : Unix.file_descr) ~(stdout : Unix.file_descr) : int =
  Logs.info (fun m -> m "run %s" (String.concat " " (prog :: args)));
  flush_all ();
  Unix.create_process prog (Array.of_list (prog :: args)) stdin stdout
    Unix.stderr
