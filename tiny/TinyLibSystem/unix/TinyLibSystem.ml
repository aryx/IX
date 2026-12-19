(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See ../../TinyLibSystem.mli. This is the host's implementation, over
 * OCaml's Unix, with opam's caps and logs: not over m-ix's lib_core, so
 * that tiny/ builds alone (old: lib_core's Console, FS, Procs and
 * Logging, whose few lines used here are now in this file). Its
 * sections follow the .mli's. *)

(*****************************************************************************)
(* System types *)
(*****************************************************************************)

(* See ../../TinyLibSystem.mli for what the types mean. *)
type pid = int
type fd = int
type status = string
type stat = { st_dir : bool; st_size : int }
type seconds = int
type milliseconds = int

(*****************************************************************************)
(* Helpers *)
(*****************************************************************************)

(* Turns a path into the string that Unix takes. *)
let ( !! ) = Fpath_.Operators.( !! )

(* On Unix a descriptor is a number, which Unix.file_descr hides. *)
let fd (n : int) : Unix.file_descr = Obj.magic n
let number (f : Unix.file_descr) : int = Obj.magic f

(* [reason f] returns f's result. When f fails, it raises Failure with
 * the system's message, as the .mli promises for every call. *)
let reason f =
  try f () with
  | Unix.Unix_error (e, _, _) -> failwith (Unix.error_message e)
  | Sys_error m -> failwith m

(* A window's program alone asks for these: a window's keys raw, a wait
 * on several descriptors, the machine's seed, a child not waited for,
 * the wire. No program asks for them on plain Unix: a window's program
 * runs on sdl/'s implementation instead. *)
let not_here what =
  failwith (what ^ ": a window's (TinyLibSystem/sdl/) or tiny-kernel's, \
                    not plain Unix's")

(* 2000-01-01 in Unix's seconds, where tiny-kernel's dates start *)
let y2000 = 946684800

(* Writes all of s, in as many writes as Unix needs. *)
let write_all (n : fd) (s : string) : unit =
  let rec go at =
    if at < String.length s then
      go (at + reason (fun () ->
        Unix.write_substring (fd n) s at (String.length s - at)))
  in
  go 0

(* Reads up to the end, again when a signal interrupts a read. *)
let read_to_end (f : Unix.file_descr) : string =
  let b = Buffer.create 1024 and chunk = Bytes.create 4096 in
  let rec go () =
    match Unix.read f chunk 0 4096 with
    | 0 -> Buffer.contents b
    | k -> Buffer.add_subbytes b chunk 0 k; go ()
    | exception Unix.Unix_error (Unix.EINTR, _, _) -> go ()
  in
  go ()

(* Prints on stderr at once, which a crash would not lose. *)
let say_err (_ : < Cap.stderr; .. >) (s : string) : unit =
  prerr_string s; Stdlib.flush stderr

(* The messages' level from $IX_LOG (Warning by default), each message
 * after the program's name and its level, as m-ix's programs say them:
 * "tiny-build: [INFO] ..." *)
let setup_logs (caps : < Cap.env; .. >) (name : string) : unit =
  Logs.set_level
    (match CapSys.getenv caps "IX_LOG" with
     | s -> (match Logs.level_of_string s with
             | Ok l -> l
             | Error _ -> Some Logs.Warning)
     | exception Not_found -> Some Logs.Warning);
  let pp_header ppf (l, _) =
    Format.fprintf ppf "%s: [%s] " name
      (String.uppercase_ascii (Logs.level_to_string (Some l))) in
  Logs.set_reporter (Logs_fmt.reporter ~pp_header ~dst:Format.err_formatter ())

(*****************************************************************************)
(* main() and the process *)
(*****************************************************************************)

(* Err's message is printed as a Failure's is, the same way on both
 * systems, and not by lib_core's Exit module, whose exit logs the
 * message too. *)
let main (name : string) (f : Cap.all_caps -> string array -> Exit.t) : unit =
  Cap.main (fun caps ->
    setup_logs caps name;
    let said m = flush_all (); say_err caps (name ^ ": " ^ m ^ "\n"); 1 in
    CapStdlib.exit caps
      (try
         match f caps (CapSys.argv caps) with
         | Exit.OK -> 0
         | Exit.Err m -> said m
         | Exit.Code n -> n
       with
       | Failure m -> said m
       | Exit.ExitCode n -> n))

let logging args =
  List.filter (fun a ->
    match a with
    | "-v" -> Logs.set_level (Some Logs.Info); false
    | "-debug" -> Logs.set_level (Some Logs.Debug); false
    | "-quiet" -> Logs.set_level None; false
    | _ -> true) args

let environment (caps : < Cap.env; .. >) =
  List.filter_map (Common.String_.cut '=')
    (Array.to_list (CapUnix.environment caps ()))
let getpid (caps : < Cap.env; .. >) = CapUnix.getpid caps ()

let seed (_ : < Cap.random; .. >) : int = not_here "seed"

(*****************************************************************************)
(* The terminal *)
(*****************************************************************************)

let print (_ : < Cap.stdout; .. >) s = print_string s
let eprint (caps : < Cap.stderr; .. >) s = say_err caps s
let flush (_ : < Cap.stdout; Cap.stderr; .. >) = flush_all ()
let read_line (_ : < Cap.stdin; .. >) =
  try Some (input_line Stdlib.stdin) with End_of_file -> None
let stdin (_ : < Cap.stdin; .. >) : Chan.i =
  { ic = Stdlib.stdin; origin = Stdin }
let isatty (_ : < Cap.stdin; .. >) = Unix.isatty Unix.stdin

(* A handler, unlike an ignored signal, is not inherited through exec:
 * the program run still gets the interrupt. *)
let typed_interrupt = ref false
let catch_interrupt (_ : < Cap.signal; .. >) =
  Sys.set_signal Sys.sigint
    (Sys.Signal_handle (fun _ -> typed_interrupt := true))
let interrupted (_ : < Cap.signal; .. >) =
  let r = !typed_interrupt in typed_interrupt := false; r

let raw_console (_ : < Cap.keyboard; .. >) (_ : bool) = not_here "raw_console"

(*****************************************************************************)
(* Files *)
(*****************************************************************************)

(* (Unix's descriptors, the system's reason when it cannot: Unix_error) *)
let open_in (_ : < Cap.open_in; .. >) (file : Fpath.t) =
  reason (fun () -> number (Unix.openfile !!file [ Unix.O_RDONLY ] 0))
let open_out (_ : < Cap.open_out; .. >) (file : Fpath.t) =
  reason (fun () -> number (Unix.openfile !!file
    [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] 0o666))
let open_append (_ : < Cap.open_out; .. >) (file : Fpath.t) =
  reason (fun () -> number (Unix.openfile !!file
    [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_APPEND ] 0o666))
let close n = reason (fun () -> Unix.close (fd n))

(* a file made, which must not be there *)
let create (_ : < Cap.open_out; .. >) (file : Fpath.t) : unit =
  Unix.close
    (Unix.openfile !!file [ Unix.O_RDONLY; Unix.O_CREAT; Unix.O_EXCL ] 0o666)

let open_rw (caps : < Cap.open_in; Cap.open_out; .. >) (file : Fpath.t) =
  reason (fun () ->
    if not (Sys.file_exists !!file) then create caps file;
    number (Unix.openfile !!file [ Unix.O_RDWR ] 0))
let seek n off = ignore (reason (fun () -> Unix.lseek (fd n) off Unix.SEEK_SET))
let seek_end n = reason (fun () -> Unix.lseek (fd n) 0 Unix.SEEK_END)

let read_file (_ : < Cap.open_in; .. >) (file : Fpath.t) =
  Logs.debug (fun m -> m "read %a" Fpath.pp file);
  reason (fun () ->
    let ic = Stdlib.open_in_bin !!file in
    Fun.protect ~finally:(fun () -> close_in ic) (fun () ->
      In_channel.input_all ic))
let write_file (caps : < Cap.open_out; .. >) (file : Fpath.t) s =
  let fd = open_out caps file in
  write_all fd s;
  close fd

(* (a failed open says the file's name in Sys_error's message) *)
let with_open_in (_ : < Cap.open_in; .. >) f (file : Fpath.t) =
  reason (fun () ->
    let ic = Stdlib.open_in !!file in
    let chan : Chan.i = { ic; origin = File file } in
    Fun.protect ~finally:(fun () -> close_in ic) (fun () -> f chan))
let with_open_out (_ : < Cap.open_out; .. >) f (file : Fpath.t) =
  reason (fun () ->
    let oc = Stdlib.open_out !!file in
    let chan : Chan.o = { oc; dest = OutFile file } in
    Fun.protect ~finally:(fun () -> close_out oc) (fun () -> f chan))
let with_open_append (_ : < Cap.open_out; .. >) f (file : Fpath.t) =
  (* A failed open names the file, as with_open_in()'s Sys_error does. *)
  let fd =
    try
      Unix.openfile !!file [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_APPEND ]
        0o666
    with Unix.Unix_error (e, _, _) ->
      failwith (!!file ^ ": " ^ Unix.error_message e) in
  let oc = Unix.out_channel_of_descr fd in
  let chan : Chan.o = { oc; dest = OutFile file } in
  reason (fun () ->
    Fun.protect ~finally:(fun () -> close_out oc) (fun () -> f chan))

let readdir (_ : < Cap.readdir; .. >) (dir : Fpath.t) =
  try Array.to_list (Sys.readdir !!dir) with Sys_error _ -> []
let is_directory (_ : < Cap.readdir; .. >) (file : Fpath.t) =
  try Sys.is_directory !!file with Sys_error _ -> false

let chdir (caps : < Cap.chdir; .. >) (dir : Fpath.t) =
  reason (fun () -> CapUnix.chdir caps !!dir)
let stat (_ : < Cap.open_in; .. >) (file : Fpath.t) : stat =
  reason (fun () ->
    (* Unix's fields have the same st_ prefix as ours: the annotation
     * picks Unix's. *)
    let (st : Unix.stats) = Unix.stat !!file in
    { st_dir = st.st_kind = Unix.S_DIR; st_size = st.st_size })
let exists (_ : < Cap.open_in; .. >) (file : Fpath.t) = Sys.file_exists !!file
let links (_ : < Cap.open_in; .. >) (file : Fpath.t) =
  reason (fun () -> (Unix.stat !!file).st_nlink)
let mtime (_ : < Cap.open_in; .. >) (file : Fpath.t) =
  reason (fun () -> int_of_float (Unix.stat !!file).st_mtime - y2000)

let mkdir (_ : < Cap.open_out; .. >) (dir : Fpath.t) =
  reason (fun () -> Unix.mkdir !!dir 0o777)
(* a file or an empty directory, Plan 9's remove (Unix has two calls) *)
let remove (_ : < Cap.open_out; .. >) (file : Fpath.t) =
  reason (fun () ->
    try Unix.unlink !!file
    with Unix.Unix_error ((Unix.EISDIR | Unix.EPERM), _, _) ->
      Unix.rmdir !!file)
let link (_caps : < Cap.open_out; .. >) (a : Fpath.t) (b : Fpath.t) =
  reason (fun () -> Unix.link !!a !!b)
let rename (_caps : < Cap.open_out; .. >) (a : Fpath.t) (b : Fpath.t) =
  reason (fun () -> Unix.rename !!a !!b)

let is_executable (_ : < Cap.open_in; .. >) (file : Fpath.t) =
  try (Unix.stat !!file).st_perm land 0o100 <> 0
  with Unix.Unix_error _ -> false
let set_executable (_caps : < Cap.open_out; .. >) (file : Fpath.t) x =
  reason (fun () -> Unix.chmod !!file (if x then 0o755 else 0o644))

(* utimes() with two zeros sets the times to now. *)
let touch (caps : < Cap.open_in; Cap.open_out; .. >) (file : Fpath.t) =
  reason (fun () ->
    if Sys.file_exists !!file then Unix.utimes !!file 0.0 0.0
    else create caps file)

let getcwd (caps : < Cap.cwd; .. >) = Fpath.v (CapSys.getcwd caps ())

(*****************************************************************************)
(* Time *)
(*****************************************************************************)

let time (caps : < Cap.clock; .. >) =
  int_of_float (CapUnix.time caps ()) - y2000
let sleep (caps : < Cap.clock; .. >) ms =
  CapUnix.sleepf caps (float_of_int ms /. 1000.0)
let millis (caps : < Cap.clock; .. >) =
  int_of_float (CapUnix.gettimeofday caps () *. 1000.0)

(*****************************************************************************)
(* Descriptors *)
(*****************************************************************************)

let fd_stdin (_ : < Cap.keyboard; .. >) : fd = 0
let fd_draw (_ : < Cap.draw; .. >) : fd = 3
let fd_mouse (_ : < Cap.mouse; .. >) : fd = 4
let open_audio (_ : < Cap.audio; .. >) : fd = not_here "open_audio"
let fd_stdout (_ : < Cap.stdout; .. >) : fd = 1
let fd_stderr (_ : < Cap.stderr; .. >) : fd = 2

let ready (_ : fd list) (_ : milliseconds option) : fd option =
  not_here "ready"

let read n max =
  let buf = Bytes.create max in
  let k = reason (fun () -> Unix.read (fd n) buf 0 max) in
  Bytes.sub_string buf 0 k
let read_all n = reason (fun () -> read_to_end (fd n))
let write = write_all

let save n =
  try Some (number (Unix.dup ~cloexec:true (fd n)))
  with Unix.Unix_error _ -> None
let dup2 a b = reason (fun () -> Unix.dup2 (fd a) (fd b))
let pipe (caps : < Cap.pipe; .. >) =
  let r, w = reason (fun () -> CapUnix.pipe caps ~cloexec:true ()) in
  number r, number w
let box (_ : < Cap.pipe; .. >) : int * int = not_here "box"

(*****************************************************************************)
(* Processes *)
(*****************************************************************************)

let fork (caps : < Cap.fork; .. >) : pid option =
  reason (fun () -> match CapUnix.fork caps () with 0 -> None | p -> Some p)

let kill (caps : < Cap.kill; .. >) pid =
  try CapUnix.kill caps pid Sys.sigkill; true with Unix.Unix_error _ -> false

let exec (caps : < Cap.exec; .. >) (file : Fpath.t) (argv : string list)
    (env : string list) : string =
  try CapUnix.execve caps !!file (Array.of_list argv) (Array.of_list env); ""
  with Unix.Unix_error (e, _, _) -> Unix.error_message e

(* The signals by rc's names for them. OCaml numbers its own signals
 * from -1 in this order: abrt, alrm, fpe, hup, ill, int, kill, pipe,
 * quit, segv, term.
 * old: "signal " ^ string_of_int n, OCaml's number (-6 for an
 * interrupt) *)
let signals =
  [| "sys: abort"; "alarm"; "sys: fp: trap"; "hangup";
     "sys: illegal instruction"; "interrupt"; "sys: kill";
     "sys: write on closed pipe"; "quit"; "sys: segmentation violation";
     "kill" |]

let status = function
  | Unix.WEXITED 0 -> ""
  | Unix.WEXITED n -> string_of_int n
  | Unix.WSIGNALED n | Unix.WSTOPPED n ->
    "signal: "
    ^ if n < 0 && -n <= Array.length signals then signals.(-n - 1)
      else string_of_int n

(* (each again when a signal interrupts it) *)
let rec wait (caps : < Cap.wait; .. >) pid =
  match CapUnix.waitpid caps [] pid with
  | _, st -> status st
  | exception Unix.Unix_error (Unix.EINTR, _, _) -> wait caps pid
  | exception Unix.Unix_error (e, _, _) -> failwith (Unix.error_message e)
let rec wait_any (caps : < Cap.wait; .. >) =
  match CapUnix.wait caps () with
  | pid, st -> Some (pid, status st)
  | exception Unix.Unix_error (Unix.EINTR, _, _) -> wait_any caps
  | exception Unix.Unix_error (Unix.ECHILD, _, _) -> None

let shell
    (caps : < Cap.fork; Cap.exec; Cap.env; Cap.stdout; Cap.stderr; .. >)
    vars script =
  (* The environment keeps its variables but those that vars sets. A
   * name given twice would make the shell take the environment's value:
   * a recipe running tiny-build would see its parent's $stem. *)
  let mine s =
    match Common.String_.cut '=' s with
    | Some (name, _) -> List.mem_assoc name vars
    | None -> false in
  (* A variable's words are joined by \001, as rc keeps a list in the
   * environment, and TinyShell.start() splits them back: $prereq stays
   * a list, not one string. *)
  let env =
    List.map (fun (k, v) -> k ^ "=" ^ String.concat "\001" v) vars
    @ List.filter (fun s -> not (mine s))
        (Array.to_list (CapUnix.environment caps ()))
  in
  flush_all ();
  match CapUnix.fork caps () with
  | 0 ->
    (* rc is tiny-shell, found in the PATH by env, as tiny-kernel's is
     * /bin/rc: a script is rc's on both systems. *)
    (try
       CapUnix.execve caps "/usr/bin/env"
         [| "env"; "tiny-shell"; "-e"; "-c"; script |] (Array.of_list env)
     with _ -> ());
    Unix._exit 127
  | pid -> Some pid
  | exception Unix.Unix_error _ -> None

let spawn (_ : < Cap.fork; Cap.exec; .. >) (_ : Fpath.t) (_ : string list) :
    pid option =
  not_here "spawn"

let exit (caps : < Cap.exit; Cap.stderr; .. >) (e : Exit.t) =
  Unix._exit
    (match e with
     | Exit.OK -> 0
     | Exit.Err m -> say_err caps (m ^ "\n"); 1
     | Exit.Code n -> n)

(*****************************************************************************)
(* The network *)
(*****************************************************************************)

let dial (_ : < Cap.network; .. >) (_ : string) (_ : int) : fd =
  not_here "dial"
