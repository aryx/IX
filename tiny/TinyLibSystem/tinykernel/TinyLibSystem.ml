(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* TinyLibSystem on tiny-machine: what a tool asks of the system (the
 * shell, the utilities, the compilers, the assembler and the linker,
 * the build system, the editor...; ../../TinyLibSystem.mli says each
 * function), over tiny-kernel's calls (mlsys.c's, beside this file;
 * the first section names them).
 *
 * Not in tiny/ with the other TinyLibXxx.ml: the host's file (../unix/) has the
 * same name, as it must (TinyShell.ml names one module), and mini-ml
 * looks for a module beside the file it compiles before anywhere else.
 *
 * A module, as the host's: the tool writes TinyLibSystem.fork for
 * both. The capabilities are read and forgotten: a function's caps is a
 * value like another, that nothing looks at. Not OCaml's to compile.
 *
 * What tiny-kernel has not, and what is done about it here:
 * - an environment: a PATH, /bin, where the programs are, and a HOME,
 *   the root, where rc's cd goes without an argument
 * - a dup2: the descriptor closed, then copies made until the kernel
 *   gives its number (it gives the lowest free one)
 * - descriptors closed when a program is run: the ones made here
 *   (save, pipe) are remembered, and closed before the exec. Not all
 *   above 2: a window's program has its drawing at 3 and its mouse at 4
 * - a wait for one child: the kernel says the next that ended, so the
 *   others' ends are kept until asked for
 * - more than 63 arguments for a program, its name one of them: said
 * - a signal, a terminal to ask about, a reason for a call that
 *   failed: nothing, yes, "cannot"
 * - a stat: a file's kind and size are read from its entry in the
 *   directory it is in, found by its path cleaned as the kernel cleans
 *   it (the current directory first, "." and ".." taken away)
 * - a rename: a copy and a remove, as 9P's mv does, and so not for a
 *   directory
 * - a file's time: touch makes a file that is not there, and does
 *   nothing to one that is
 * - a file's modes: no file is a program to run (x)
 *)

(*****************************************************************************)
(* The kernel's calls *)
(*****************************************************************************)

(* mlsys.c's functions, as externals, their values ML's; -1 when the
 * kernel refuses: what the rest of this file is written over. The
 * debugger and the tracer declare the one more they call, u_trace,
 * tiny-kernel's alone.
 *
 * This section is ML's list of the calls, as a C program's is
 * ../../runtime/c/user.h, with sys.s's stubs beside it: the
 * two lists side by side, a call in both. *)

(* a program's first descriptors (../../TinyLibSystem.mli says them) *)
let fd_stdin _caps = 0
(* its number, for read_line and stdin, which need no Cap.keyboard *)
let n_stdin = 0
let fd_stdout _caps = 1
let fd_stderr _caps = 2
let fd_draw _caps = 3
let fd_mouse _caps = 4

external u_write : int -> string -> int = "u_write"
external u_read : int -> int -> string = "u_read"
external u_ready : int array -> int -> int -> int = "u_ready"
external u_rawcons : int -> int = "u_rawcons"
external u_flush : unit -> unit = "u_flush"
external u_dup : int -> int = "u_dup"
external u_pipe : unit -> int = "u_pipe"
external u_box : unit -> int = "u_box"

external u_open : string -> int -> int = "u_open"

(* u_open's flags: to read (O_RDONLY, 0); to write anew (O_WRONLY |
 * O_CREATE | O_TRUNC); to write, made when it is not there (O_WRONLY |
 * O_CREATE: an append seeks its end); to read and write, made when it is
 * not there (O_RDWR | O_CREATE) *)
let o_read = 0
let o_anew = 0x601
let o_write = 0x201
let o_read_write = 0x202

external u_close : int -> int = "u_close"
external u_seek : int -> int -> int -> int = "u_seek"
external u_stat : string -> string = "u_stat"
external u_chdir : string -> int = "u_chdir"
external u_mkdir : string -> int = "u_mkdir"
external u_unlink : string -> int = "u_unlink"
external u_link : string -> string -> int = "u_link"
external u_getcwd : unit -> string = "u_getcwd"

external u_ticks : unit -> int = "u_ticks"
external u_time : unit -> int = "u_time"
external u_seed : unit -> int = "u_seed"

external u_fork : unit -> int = "u_fork"
external u_exec : string -> string list -> int = "u_exec"
external u_spawn : string -> string list -> int -> int = "u_spawn"
external u_waits : unit -> int = "u_waits"
external u_kill : int -> int = "u_kill"
external u_trace : int -> int = "u_trace"
external u_getpid : unit -> int = "u_getpid"
external u_argc : unit -> int = "u_argc"
external u_arg : int -> string = "u_arg"

external u_dial : string -> int -> int = "u_dial"

(* the host's .mli's names (TinyLibSystem.mli) *)
type pid = int
type fd = int
type status = string
type stat = { st_dir : bool; st_size : int }
type seconds = int
type milliseconds = int

let main name f =
  let said m =
    u_flush ();
    ignore (u_write (fd_stderr ()) (name ^ ": " ^ m ^ "\n"));
    1 in
  (* Logs' messages said as an error is *)
  Logs.set_reporter (fun _ m -> ignore (said m));
  exit
    (try
       match f () (Array.init (u_argc ()) u_arg) with
       | Exit.OK -> 0
       | Exit.Err m -> said m
       | Exit.Code n -> n
     with
     | Failure m -> said m
     | Exit.ExitCode n -> n)

let logging args =
  List.filter (fun a ->
    match a with
    | "-v" -> Logs.set_level (Some Logs.Info); false
    | "-debug" -> Logs.set_level (Some Logs.Debug); false
    | "-quiet" -> Logs.set_level None; false
    | _ -> true) args

let environment _caps = [ "PATH", "/bin"; "HOME", "/" ]
let getpid _caps = u_getpid ()

(*****************************************************************************)
(* The terminal *)
(*****************************************************************************)

let print _caps s = print_string s
let eprint caps s = ignore (u_write (fd_stderr caps) s)
let flush _caps = u_flush ()

(* what was read of the input and is not yet a line given *)
let pending = ref ""

let rec read_line caps =
  match String.index_opt !pending '\n' with
  | Some i ->
      let line = String.sub !pending 0 i in
      pending := String.sub !pending (i + 1) (String.length !pending - i - 1);
      Some line
  | None ->
      let s = u_read n_stdin 4096 in
      if s <> "" then (pending := !pending ^ s; read_line caps)
      else if !pending = "" then None
      else (let line = !pending in pending := ""; Some line)

let isatty _caps = true
let ignore_interrupt _caps = ()
let raw_console _caps raw = ignore (u_rawcons (if raw then 1 else 0))

(*****************************************************************************)
(* Files *)
(*****************************************************************************)

(* the descriptors made here, which a program run is not to have *)
let private_fds = ref []
let keep fd = private_fds := fd :: !private_fds; fd
(* the same as spawn's mask: a spawned child does not have them, as an
 * exec closes them (descriptors above 30 are none of a mask's) *)
let hidden () =
  List.fold_left (fun m d -> if d <= 30 then m lor (1 lsl d) else m) 0 !private_fds

(* a path for the kernel's calls, which take strings (not !!: / is
 * the integers' division in this file) *)
let str = Fpath.to_string

(* where u_seek's offset counts from: the file's start, its end (Unix's
 * SEEK_SET and SEEK_END; old: 0 and 2 where it was called) *)
let from_start = 0
let from_end = 2

(* to read, to write anew, and to write then a seek to the end
 * (u_open's flags, above) *)
let open_in _caps file =
  let fd = u_open (str file) o_read in
  if fd < 0 then failwith "cannot open" else fd
let open_out _caps file =
  let fd = u_open (str file) o_anew in
  if fd < 0 then failwith "cannot create" else fd
(* a voice of the speaker: an open of /dev/audio, a file as any other
 * for the kernel, by Cap.audio *)
let open_audio _caps =
  let fd = u_open "/dev/audio" o_anew in
  if fd < 0 then failwith "no speaker" else fd
let open_append _caps file =
  let fd = u_open (str file) o_write in
  if fd < 0 then failwith "cannot create"
  else if u_seek fd 0 from_end < 0 then (
    ignore (u_close fd);
    failwith "cannot seek")
  else fd
(* to read and write, made when it is not there *)
let open_rw _caps file =
  let fd = u_open (str file) o_read_write in
  if fd < 0 then failwith "cannot open" else fd
let seek fd off = if u_seek fd off from_start < 0 then failwith "cannot seek"
let seek_end fd =
  let off = u_seek fd 0 from_end in
  if off < 0 then failwith "cannot seek" else off
let close fd =
  ignore (u_close fd);
  private_fds := List.filter (fun d -> d <> fd) !private_fds

(* (the pieces joined at the end; old: acc ^ s at each, the file copied
 * again at each 4 KB) *)
let read_all fd =
  let rec go acc =
    let s = u_read fd 4096 in
    if s = "" then String.concat "" (List.rev acc) else go (s :: acc)
  in
  go []
let read_file caps file =
  let fd = open_in caps file in
  let s = read_all fd in
  close fd;
  s

(* (a channel is the descriptor: TinyLibCore's Stdlib.ml) *)
external in_channel_of_descr : int -> in_channel = "%identity"
(* the file named in an open's failure, as the host's Sys_error names it
 * ("f: cannot open"; old: "cannot open", the file said by no one) *)
let named file g =
  try g () with Failure m -> failwith (str file ^ ": " ^ m)
let with_open_in caps f file =
  let fd = named file (fun () -> open_in caps file) in
  let chan : Chan.i = { ic = in_channel_of_descr fd; origin = File file } in
  let r = try f chan with e -> close fd; raise e in
  close fd;
  r

external out_channel_of_descr : int -> out_channel = "%identity"
(* f on a file opened by opener to write, closed after *)
let with_out opener caps f file =
  let fd = named file (fun () -> opener caps file) in
  let chan : Chan.o = { oc = out_channel_of_descr fd; dest = OutFile file } in
  let r = try f chan with e -> close fd; raise e in
  close fd;
  r
let with_open_out caps f file = with_out open_out caps f file
let with_open_append caps f file = with_out open_append caps f file
let stdin _caps : Chan.i = { ic = in_channel_of_descr n_stdin; origin = Stdin }

(* A directory entry, 80 bytes (user.h's dirent): a name of 64 bytes
 * ended by a 0 when shorter, its type (1 for a directory), its links,
 * its size and its date, a word each, the low bytes first. A directory
 * is read as a file of them; the kernel's stat gives one. *)
type dirent = { e_dir : bool; e_links : int; e_size : int; e_mtime : int }

(* an entry's size, and its name's, the words after it *)
let entry_size = 80
let name_size = 64

(* the word at i of s *)
let word s i =
  String.get_uint16_le s i + (String.get_uint16_le s (i + 2) lsl 16)

(* the entry at i of s, but its name *)
let dirent s i =
  let w = i + name_size in
  { e_dir = Char.code s.[w] = 1; e_links = word s (w + 4);
    e_size = word s (w + 8); e_mtime = word s (w + 12) }

let names dir =
  let fd = u_open dir o_read in
  if fd < 0 then []
  else begin
    let s = read_all fd in
    ignore (u_close fd);
    let name i =
      let e = i + name_size in
      String.sub s i
        ((match String.index_from_opt s i '\000' with
          | Some j when j < e -> j
          | _ -> e)
         - i)
    in
    List.init (String.length s / entry_size) (fun k -> name (k * entry_size))
  end

let readdir _caps dir = names (str dir)

(* a path's names from the root, as the kernel finds them *)
let path_names file =
  let start = if String.length file > 0 && file.[0] = '/' then "" else u_getcwd () in
  let clean acc n =
    if n = "" || n = "." then acc
    else if n = ".." then (match acc with [] -> [] | _ :: r -> r)
    else n :: acc
  in
  List.rev (List.fold_left clean [] (String.split_on_char '/' (start ^ "/" ^ file)))

(* the file's entry, the kernel's stat *)
let entry file : dirent =
  let s = u_stat (str file) in
  if s = "" then failwith "not there" else dirent s 0

let stat _caps file =
  let e = entry file in { st_dir = e.e_dir; st_size = e.e_size }
let links _caps file = (entry file).e_links
let mtime _caps file = (entry file).e_mtime

let is_directory caps file = try (stat caps file).st_dir with Failure _ -> false
let exists caps file = try ignore (stat caps file); true with Failure _ -> false

let read fd max = u_read fd max
let write fd s = if u_write fd s < 0 then failwith "cannot write"
let write_file caps file s =
  let fd = open_out caps file in
  write fd s;
  close fd
let mkdir _caps dir = if u_mkdir (str dir) < 0 then failwith "cannot"
let remove _caps file = if u_unlink (str file) < 0 then failwith "cannot"
let link _caps a b = if u_link (str a) (str b) < 0 then failwith "cannot"

let rename caps a b =
  if path_names (str a) <> path_names (str b) then begin
    if (stat caps a).st_dir then failwith "a directory, which tiny-kernel cannot move";
    (* (a piece at a time, as cp: a big file does not fit in the heap) *)
    let src = open_in caps a in
    let fd = open_out caps b in
    let rec go () =
      let s = u_read src 4096 in
      if s <> "" then begin write fd s; go () end
    in
    go ();
    close fd;
    close src;
    remove caps a
  end

let is_executable _caps _file = false
let set_executable _caps _file _x = ()

let touch caps file =
  if not (exists caps file) then
    close (open_out caps file)

let getcwd _caps = Fpath.v (u_getcwd ())

let time _caps = u_time ()

(* the milliseconds, from the ticks, 400 a second (a tick is 2.5 ms),
 * and back, rounded up; a sleep is a ready on no descriptor, until a
 * tick *)
let millis _caps = u_ticks () * 5 / 2
let ticks ms = ((ms * 2) + 4) / 5
let sleep _caps ms =
  if ms > 0 then ignore (u_ready (Array.make 0 0) 0 (u_ticks () + ticks ms))

let seed _caps = u_seed ()

let chdir _caps dir = if u_chdir (str dir) < 0 then failwith "cannot"

(*****************************************************************************)
(* Descriptors *)
(*****************************************************************************)


(* (u_ready's until in ticks, 0 none: a deadline already passed is the
 * first tick, not none) *)
let ready fds until =
  let t = match until with None -> 0 | Some ms -> max 1 (ticks ms) in
  let r = u_ready (Array.of_list fds) (List.length fds) t in
  if r < 0 then None else Some r

let save n = let d = u_dup n in if d < 0 then None else Some (keep d)

let dup2 a b =
  if a <> b then begin
    ignore (u_close b);
    let rec go others =
      let d = u_dup a in
      if d = b || d < 0 then List.iter (fun o -> ignore (u_close o)) others
      else go (d :: others)
    in
    go []
  end

(* u_pipe's and u_box's two ends in a number: where to read, and 256
 * times where to write; each kept in its turn (a tuple's two would be
 * in the compiler's order) *)
let ends what n =
  if n < 0 then failwith ("no " ^ what)
  else
    let r = keep (n mod 256) in
    let w = keep (n / 256) in
    r, w
let pipe _caps = ends "pipe" (u_pipe ())
let box _caps = ends "box" (u_box ())

(*****************************************************************************)
(* Processes *)
(*****************************************************************************)

(* (u_fork's -1: the kernel's processes all taken, which rc says "try
 * again") *)
let fork _caps =
  match u_fork () with
  | -1 -> failwith "try again"
  | 0 -> None
  | p -> Some p

let kill _caps pid = u_kill pid >= 0

let exec _caps file argv _env =
  List.iter (fun d -> ignore (u_close d)) !private_fds;
  private_fds := [];
  if List.length argv > 63 then "more than 63 arguments"
  else if u_exec (str file) argv < 0 then "not found" else ""

(* the children that ended while another was waited for: pid, status *)
let ended = ref []

(* a status's low byte as rc's; a process the kernel ended (a fault, a
 * kill) has -1 *)
let status st =
  if st = 0 then "" else if st = 255 then "signal: kill" else string_of_int st

(* the next child that ends, its pid and its status's low byte, or None
 * without children: u_waits's number is the pid times 256 plus that
 * byte (mlsys.c's; old: decoded twice here, and its comment "the
 * child's pid, and 256 times it, its status's low byte") *)
let waits () =
  let r = u_waits () in
  if r < 0 then None else Some (r / 256, r mod 256)

let rec wait caps pid =
  match List.assoc_opt pid !ended with
  | Some st -> ended := List.filter (fun (p, _) -> p <> pid) !ended; status st
  | None ->
      (match waits () with
       | None -> ""
       | Some ended_one -> ended := ended_one :: !ended; wait caps pid)

let wait_any _caps =
  match !ended with
  | (p, st) :: rest -> ended := rest; Some (p, status st)
  | [] -> Option.map (fun (p, st) -> (p, status st)) (waits ())

(* rc's words quoted, '' a quote inside *)
let quote w = "'" ^ String.concat "''" (String.split_on_char '\'' w) ^ "'"

(* the scripts written, for their files' names *)
let scripts = ref 0

(* The script in a file that removes itself, run by rc in a child made
 * by spawn: nothing of this process copied, where a fork copied it
 * whole (tiny-build's 16 MB at each recipe) for rc's exec to drop it.
 * Its pid, or None *)
let shell caps vars script =
  u_flush ();
  incr scripts;
  let file =
    ".shell" ^ string_of_int (u_getpid ()) ^ "." ^ string_of_int !scripts in
  write_file caps (Fpath.v file)
    ("rm " ^ file ^ "\n"
     ^ String.concat ""
         (List.map
            (fun (k, v) ->
              k ^ "=(" ^ String.concat " " (List.map quote v) ^ ")\n")
            vars)
     ^ script ^ "\n");
  let pid = u_spawn "/bin/rc" [ "rc"; "-e"; file ] (hidden ()) in
  if pid < 0 then (ignore (u_unlink file); None) else Some pid

let spawn _caps file argv =
  let p = u_spawn (str file) argv (hidden ()) in
  if p < 0 then None else Some p

let exit caps e =
  exit
    (match e with
     | Exit.OK -> 0
     | Exit.Err m -> ignore (u_write (fd_stderr caps) (m ^ "\n")); 1
     | Exit.Code n -> n)

(*****************************************************************************)
(* The network *)
(*****************************************************************************)

(* (the connection not given to a program run, as a pipe's ends) *)
let dial _caps address port =
  let fd = u_dial address port in
  if fd < 0 then failwith "cannot dial" else keep fd
