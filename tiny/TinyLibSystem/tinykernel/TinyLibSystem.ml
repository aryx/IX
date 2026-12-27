(*s: tiny/TinyLibSystem/tinykernel/TinyLibSystem.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* TinyLibSystem on tiny-machine, over tiny-kernel's calls: what a
 * program asks of the system there, the tools and the window's
 * programs alike (../../TinyLibSystem.mli says what each function
 * does). The calls are mlsys.c's, beside this file, and the first
 * section names them. Its other sections follow the .mli's.
 *
 * The file is not in tiny/ with the other TinyLibXxx.ml files because
 * the host's file (../unix/) has the same name, as it must: TinyShell.ml
 * names one module, TinyLibSystem. mini-ml looks for a module beside
 * the file it compiles before anywhere else.
 *
 * It is a module, as the host's is, so that a tool writes
 * TinyLibSystem.fork for both. The capabilities are read and forgotten:
 * a function's caps is a value like any other, which nothing looks at.
 * tiny-ml alone compiles this file, not OCaml.
 *
 * What tiny-kernel lacks, and what this file does about it:
 * - An environment. environment() gives a PATH, /bin, where the
 *   programs are, and a HOME, the root, where rc's cd goes without an
 *   argument.
 * - A dup2. dup2() closes the descriptor, then makes copies until the
 *   kernel gives that number, since it gives the lowest free one.
 * - Descriptors closed when a program is run. The ones made here (by
 *   save, pipe, dial) are remembered and closed before an exec. Not all
 *   those above 2 are closed: a window's program has its drawing at 3
 *   and its mouse at 4.
 * - A wait for one child. The kernel says which child ended next, so
 *   the others' ends are kept until they are asked for.
 * - More than 63 arguments for a program, its name included: exec()
 *   says so.
 * - Signals, a terminal to ask about, and a reason for a failed call:
 *   there are no signals, isatty() always says yes, and the reasons
 *   are words such as "cannot".
 * - A stat. A file's kind and size are read from its entry in its
 *   directory.
 * - A rename. rename() copies, then removes, as 9P's mv does, so it
 *   cannot move a directory.
 * - A file's time. touch() makes a file that is not there, and does
 *   nothing to one that is.
 * - A file's modes. No file is executable.
 *)

(*****************************************************************************)
(* The kernel's calls *)
(*****************************************************************************)

(* mlsys.c's functions as externals. They take and return ML values,
 * and return -1 when the kernel refuses. The rest of this file is
 * written over them. The debugger and the tracer declare the one more
 * that they call, u_trace, which is tiny-kernel's alone.
 *
 * This section is ML's list of the calls, as ../../runtime/c/user.h is
 * a C program's, with sys.s's stubs beside it: the two lists can be
 * read side by side, each call in both. *)

(*s: externals [[TinyLibSystem]] descriptors *)
external u_write : int -> string -> int = "u_write"
external u_read : int -> int -> string = "u_read"
external u_read_into : int -> bytes -> int -> int -> int = "u_read_into"
external u_ready : int array -> int -> int -> int = "u_ready"
external u_rawcons : int -> int = "u_rawcons"
external u_interrupted : unit -> int = "u_interrupted"
external u_microcpu : bytes -> bytes -> int = "u_microcpu"
external u_flush : unit -> unit = "u_flush"
external u_dup : int -> int = "u_dup"
external u_pipe : unit -> int = "u_pipe"
external u_box : unit -> int = "u_box"
(*e: externals [[TinyLibSystem]] descriptors *)

(*s: externals [[TinyLibSystem]] files *)
external u_open : string -> int -> int = "u_open"

(* u_open's flags. o_read reads (O_RDONLY, 0). o_anew writes anew
 * (O_WRONLY | O_CREATE | O_TRUNC). o_write writes, and makes the file
 * when it is not there (O_WRONLY | O_CREATE); an append then seeks its
 * end. o_read_write reads and writes, and makes the file when it is not
 * there (O_RDWR | O_CREATE). *)
let o_read = 0
let o_anew = 0x601
let o_write = 0x201
let o_read_write = 0x202

external u_close : int -> int = "u_close"
external u_seek : int -> int -> int -> int = "u_seek"

(* Where u_seek's offset counts from: the file's start or its end, as
 * Unix's SEEK_SET and SEEK_END (old: 0 and 2 where it was called). *)
let from_start = 0
let from_end = 2
(*e: externals [[TinyLibSystem]] files *)

(*s: externals [[TinyLibSystem]] names *)
external u_stat : string -> string = "u_stat"
external u_chdir : string -> int = "u_chdir"
external u_mkdir : string -> int = "u_mkdir"
external u_unlink : string -> int = "u_unlink"
external u_link : string -> string -> int = "u_link"
external u_getcwd : unit -> string = "u_getcwd"
(*e: externals [[TinyLibSystem]] names *)

(*s: externals [[TinyLibSystem]] clock *)
external u_ticks : unit -> int = "u_ticks"
external u_time : unit -> int = "u_time"
external u_seed : unit -> int = "u_seed"
(*e: externals [[TinyLibSystem]] clock *)

(*s: externals [[TinyLibSystem]] processes *)
external u_fork : unit -> int = "u_fork"
external u_exec : string -> string list -> int = "u_exec"
external u_spawn : string -> string list -> int -> int = "u_spawn"
external u_waits : unit -> int = "u_waits"
external u_kill : int -> int = "u_kill"
external u_trace : int -> int = "u_trace"
external u_getpid : unit -> int = "u_getpid"
external u_argc : unit -> int = "u_argc"
external u_arg : int -> string = "u_arg"
(*e: externals [[TinyLibSystem]] processes *)

(*s: externals [[TinyLibSystem]] network *)
external u_dial : string -> int -> int = "u_dial"
(*e: externals [[TinyLibSystem]] network *)

(*****************************************************************************)
(* System types *)
(*****************************************************************************)

(*s: types [[TinyLibSystem]] *)
(* See ../../TinyLibSystem.mli for what the types mean. *)
type pid = int
type fd = int
type status = string
type stat = { st_dir : bool; st_size : int }
type seconds = int
type milliseconds = int
(*e: types [[TinyLibSystem]] *)

(*****************************************************************************)
(* Helpers *)
(*****************************************************************************)

(*s: constant [[TinyLibSystem.n_stdin]] *)
(* A program's first descriptors (../../TinyLibSystem.mli says what
 * they are). They are here, not in Descriptors, because main(),
 * eprint() and exit() use fd_stderr: calling it, rather than writing 2,
 * shows that they use Cap.stderr (the analyzer's capabilities.dl reads
 * it so). n_stdin is stdin's number for read_line() and stdin(), which
 * need no Cap.keyboard. *)
let n_stdin = 0
(*e: constant [[TinyLibSystem.n_stdin]] *)
(*s: function [[TinyLibSystem.fd_stdin]] *)
let fd_stdin _caps = n_stdin
(*e: function [[TinyLibSystem.fd_stdin]] *)
(*s: function [[TinyLibSystem.fd_stdout]] *)
let fd_stdout _caps = 1
(*e: function [[TinyLibSystem.fd_stdout]] *)
(*s: function [[TinyLibSystem.fd_stderr]] *)
let fd_stderr _caps = 2
(*e: function [[TinyLibSystem.fd_stderr]] *)
(*s: function [[TinyLibSystem.fd_draw]] *)
let fd_draw _caps = 3
(*e: function [[TinyLibSystem.fd_draw]] *)
(*s: function [[TinyLibSystem.fd_mouse]] *)
let fd_mouse _caps = 4
(*e: function [[TinyLibSystem.fd_mouse]] *)

(*s: function [[TinyLibSystem.str]] *)
(* Turns a path into the string that the kernel's calls take. It is not
 * named !!, as on the host, because / is the integers' division in this
 * file. *)
let str = Fpath.to_string
(*e: function [[TinyLibSystem.str]] *)

(*s: constant [[TinyLibSystem.private_fds]] *)
(* The descriptors made here, which a program run is not to have. *)
let private_fds = ref []
(*e: constant [[TinyLibSystem.private_fds]] *)
(*s: function [[TinyLibSystem.keep]] *)
let keep fd = private_fds := fd :: !private_fds; fd
(*e: function [[TinyLibSystem.keep]] *)

(*s: function [[TinyLibSystem.hidden]] *)
(* The same descriptors as a mask for u_spawn: a spawned child does not
 * get them, as an exec closes them. Descriptors above 30 do not fit in
 * the mask. *)
let hidden () =
  List.fold_left (fun m d -> if d <= 30 then m lor (1 lsl d) else m)
    0 !private_fds
(*e: function [[TinyLibSystem.hidden]] *)

(*s: function [[TinyLibSystem.read_whole]] *)
(* Reads fd to its end (a pipe's, or what is left of a file: read_file
 * reads a whole file by its size).
 * opti: into one buffer, doubled when full, which the kernel reads into
 * as much as it can at a time, rather than 4 KB reads, each a new
 * string kept by the collector until the end, then joined.
 * old: let s = u_read fd 4096 in, the pieces' list joined at the end
 * (and before: acc ^ s, the file copied again at each 4 KB) *)
let read_whole fd =
  let rec go b n =
    if n = Bytes.length b then begin
      let b2 = Bytes.make (2 * n) '\000' in
      Bytes.blit b 0 b2 0 n;
      go b2 n
    end
    else
      let k = u_read_into fd b n (Bytes.length b - n) in
      if k = 0 then Bytes.sub_string b 0 n else go b (n + k)
  in
  go (Bytes.make 4096 '\000') 0
(*e: function [[TinyLibSystem.read_whole]] *)

(*s: function [[TinyLibSystem.write_or_fail]] *)
let write_or_fail fd s = if u_write fd s < 0 then failwith "cannot write"
(*e: function [[TinyLibSystem.write_or_fail]] *)

(*s: function [[TinyLibSystem.in_channel_of_descr]] *)
(* A channel is its descriptor (TinyLibCore's Stdlib.ml). *)
external in_channel_of_descr : int -> in_channel = "%identity"
(*e: function [[TinyLibSystem.in_channel_of_descr]] *)
(*s: function [[TinyLibSystem.out_channel_of_descr]] *)
external out_channel_of_descr : int -> out_channel = "%identity"
(*e: function [[TinyLibSystem.out_channel_of_descr]] *)

(*s: function [[TinyLibSystem.named]] *)
(* Names the file in g's Failure, as the host's Sys_error names it:
 * "f: cannot open" (old: "cannot open", the file named by no one). *)
let named file g =
  try g () with Failure m -> failwith (str file ^ ": " ^ m)
(*e: function [[TinyLibSystem.named]] *)

(*s: type [[TinyLibSystem.dirent]] *)
(* A directory entry has 80 bytes (user.h's dirent): a name of 64
 * bytes, ended by a 0 when shorter, then its type (1 for a directory),
 * its links, its size and its date, a word each, the low bytes first.
 * A directory is read as a file of entries, and the kernel's stat
 * gives one. *)
type dirent = { e_dir : bool; e_links : int; e_size : int; e_mtime : int }
(*e: type [[TinyLibSystem.dirent]] *)

(*s: constant [[TinyLibSystem.entry_size]] *)
let entry_size = 80
(*e: constant [[TinyLibSystem.entry_size]] *)
(*s: constant [[TinyLibSystem.name_size]] *)
let name_size = 64
(*e: constant [[TinyLibSystem.name_size]] *)

(*s: function [[TinyLibSystem.word]] *)
(* Returns the word at i in s. *)
let word s i =
  String.get_uint16_le s i + (String.get_uint16_le s (i + 2) lsl 16)
(*e: function [[TinyLibSystem.word]] *)

(*s: function [[TinyLibSystem.dirent]] *)
(* Returns the entry at i in s, all of it but its name. *)
let dirent s i =
  let w = i + name_size in
  { e_dir = Char.code s.[w] = 1; e_links = word s (w + 4);
    e_size = word s (w + 8); e_mtime = word s (w + 12) }
(*e: function [[TinyLibSystem.dirent]] *)

(*s: function [[TinyLibSystem.names]] *)
(* Returns the names in a directory, or [] when it cannot be read. *)
let names dir =
  let fd = u_open dir o_read in
  if fd < 0 then []
  else begin
    let s = read_whole fd in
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
(*e: function [[TinyLibSystem.names]] *)

(*s: function [[TinyLibSystem.path_names]] *)
(* Returns a path's names from the root, as the kernel finds them: the
 * current directory first for a relative path, "." and ".." taken
 * away. *)
let path_names file =
  let start =
    if String.length file > 0 && file.[0] = '/' then "" else u_getcwd () in
  let clean acc n =
    if n = "" || n = "." then acc
    else if n = ".." then (match acc with [] -> [] | _ :: r -> r)
    else n :: acc
  in
  List.rev
    (List.fold_left clean [] (String.split_on_char '/' (start ^ "/" ^ file)))
(*e: function [[TinyLibSystem.path_names]] *)

(*s: function [[TinyLibSystem.entry]] *)
(* Returns the file's entry, by the kernel's stat. *)
let entry file : dirent =
  let s = u_stat (str file) in
  if s = "" then failwith "not there" else dirent s 0
(*e: function [[TinyLibSystem.entry]] *)

(*s: function [[TinyLibSystem.ticks]] *)
(* The clock ticks 400 times a second, a tick every 2.5 ms. ticks turns
 * milliseconds into ticks, rounded up. *)
let ticks ms = ((ms * 2) + 4) / 5
(*e: function [[TinyLibSystem.ticks]] *)

(*****************************************************************************)
(* main() and the process *)
(*****************************************************************************)

(*s: function [[TinyLibSystem.main]] *)
let main name f =
  let said m =
    u_flush ();
    ignore (u_write (fd_stderr ()) (name ^ ": " ^ m ^ "\n"));
    1 in
  (* Logs' messages are printed as an error is. *)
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
(*e: function [[TinyLibSystem.main]] *)

(*s: function [[TinyLibSystem.logging]] *)
let logging args =
  List.filter (fun a ->
    match a with
    | "-v" -> Logs.set_level (Some Logs.Info); false
    | "-debug" -> Logs.set_level (Some Logs.Debug); false
    | "-quiet" -> Logs.set_level None; false
    | _ -> true) args
(*e: function [[TinyLibSystem.logging]] *)

(*s: function [[TinyLibSystem.environment]] *)
let environment _caps = [ "PATH", "/bin"; "HOME", "/" ]
(*e: function [[TinyLibSystem.environment]] *)
(*s: function [[TinyLibSystem.getpid]] *)
let getpid _caps = u_getpid ()
(*e: function [[TinyLibSystem.getpid]] *)
(*s: function [[TinyLibSystem.seed]] *)
let seed _caps = u_seed ()
(*e: function [[TinyLibSystem.seed]] *)

(*****************************************************************************)
(* The terminal *)
(*****************************************************************************)

(*s: function [[TinyLibSystem.print]] *)
let print _caps s = print_string s
(*e: function [[TinyLibSystem.print]] *)
(*s: function [[TinyLibSystem.eprint]] *)
let eprint caps s = ignore (u_write (fd_stderr caps) s)
(*e: function [[TinyLibSystem.eprint]] *)
(*s: function [[TinyLibSystem.flush]] *)
let flush _caps = u_flush ()
(*e: function [[TinyLibSystem.flush]] *)

(*s: constant [[TinyLibSystem.pending]] *)
(* What was read of the input and not yet given as a line. *)
let pending = ref ""
(*e: constant [[TinyLibSystem.pending]] *)

(*s: function [[TinyLibSystem.read_line]] *)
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
(*e: function [[TinyLibSystem.read_line]] *)

(*s: function [[TinyLibSystem.stdin]] *)
let stdin _caps : Chan.i = { ic = in_channel_of_descr n_stdin; origin = Stdin }
(*e: function [[TinyLibSystem.stdin]] *)
(*s: function [[TinyLibSystem.isatty]] *)
let isatty _caps = true
(*e: function [[TinyLibSystem.isatty]] *)
(*s: function [[TinyLibSystem.catch_interrupt]] *)
let catch_interrupt _caps = ignore (u_interrupted ())
(*e: function [[TinyLibSystem.catch_interrupt]] *)
(*s: function [[TinyLibSystem.interrupted]] *)
let interrupted _caps = u_interrupted () = 1
(*e: function [[TinyLibSystem.interrupted]] *)
(*s: function [[TinyLibSystem.raw_console]] *)
let raw_console _caps raw = ignore (u_rawcons (if raw then 1 else 0))
(*e: function [[TinyLibSystem.raw_console]] *)
(*s: function [[TinyLibSystem.microcpu]] *)
(* micro-cpu run by tiny-machine on mem, from the registers in regs
 * (runtime/c/user.h's microcpu): false when there is none *)
let microcpu _caps (regs : bytes) (mem : bytes) : bool =
  u_microcpu regs mem = 0
(*e: function [[TinyLibSystem.microcpu]] *)

(*****************************************************************************)
(* Files *)
(*****************************************************************************)

(*s: function [[TinyLibSystem.open_in]] *)
let open_in _caps file =
  let fd = u_open (str file) o_read in
  if fd < 0 then failwith "cannot open" else fd
(*e: function [[TinyLibSystem.open_in]] *)
(*s: function [[TinyLibSystem.open_out]] *)
let open_out _caps file =
  let fd = u_open (str file) o_anew in
  if fd < 0 then failwith "cannot create" else fd
(*e: function [[TinyLibSystem.open_out]] *)
(*s: function [[TinyLibSystem.open_append]] *)
let open_append _caps file =
  let fd = u_open (str file) o_write in
  if fd < 0 then failwith "cannot create"
  else if u_seek fd 0 from_end < 0 then (
    ignore (u_close fd);
    failwith "cannot seek")
  else fd
(*e: function [[TinyLibSystem.open_append]] *)
(*s: function [[TinyLibSystem.close]] *)
let close fd =
  ignore (u_close fd);
  private_fds := List.filter (fun d -> d <> fd) !private_fds
(*e: function [[TinyLibSystem.close]] *)

(*s: function [[TinyLibSystem.open_rw]] *)
let open_rw _caps file =
  let fd = u_open (str file) o_read_write in
  if fd < 0 then failwith "cannot open" else fd
(*e: function [[TinyLibSystem.open_rw]] *)
(*s: function [[TinyLibSystem.seek]] *)
let seek fd off = if u_seek fd off from_start < 0 then failwith "cannot seek"
(*e: function [[TinyLibSystem.seek]] *)
(*s: function [[TinyLibSystem.seek_end]] *)
let seek_end fd =
  let off = u_seek fd 0 from_end in
  if off < 0 then failwith "cannot seek" else off
(*e: function [[TinyLibSystem.seek_end]] *)

(*s: function [[TinyLibSystem.string_of_bytes]] *)
(* (a buffer read whole is the string: no copy) *)
external string_of_bytes : bytes -> string = "%identity"
(*e: function [[TinyLibSystem.string_of_bytes]] *)

(*s: function [[TinyLibSystem.read_file]] *)
(* A file read by its size: one string of that size, which the kernel
 * reads into, and what a file grown meanwhile has more.
 * opti: micro-machine resuming u-IX reads its state, 6 MB: by 4 KB
 * reads joined, about 110 M of t-IX's instructions of the 214 M of a
 * phrase resumed; and a buffer doubled as read_whole's, then copied,
 * was more than micro-machine's heap keeps for big strings.
 * old: read_whole fd, at its start *)
let read_file caps file =
  let fd = open_in caps file in
  let size = u_seek fd 0 from_end in
  let s =
    if size < 0 || u_seek fd 0 from_start < 0 then read_whole fd
    else begin
      let b = Bytes.make size '\000' in
      let rec fill n =
        let k = if n < size then u_read_into fd b n (size - n) else 0 in
        if k > 0 then fill (n + k) else n in
      let n = fill 0 in
      let rest = read_whole fd in
      if n = size && rest = "" then string_of_bytes b
      else Bytes.sub_string b 0 n ^ rest
    end in
  close fd;
  s
(*e: function [[TinyLibSystem.read_file]] *)
(*s: function [[TinyLibSystem.write_file]] *)
let write_file caps file s =
  let fd = open_out caps file in
  write_or_fail fd s;
  close fd
(*e: function [[TinyLibSystem.write_file]] *)

(*s: function [[TinyLibSystem.with_open_in]] *)
let with_open_in caps f file =
  let fd = named file (fun () -> open_in caps file) in
  let chan : Chan.i = { ic = in_channel_of_descr fd; origin = File file } in
  let r = try f chan with e -> close fd; raise e in
  close fd;
  r
(*e: function [[TinyLibSystem.with_open_in]] *)

(*s: function [[TinyLibSystem.with_out]] *)
(* Calls f on the file opened by opener to write, and closes it after. *)
let with_out opener caps f file =
  let fd = named file (fun () -> opener caps file) in
  let chan : Chan.o = { oc = out_channel_of_descr fd; dest = OutFile file } in
  let r = try f chan with e -> close fd; raise e in
  close fd;
  r
(*e: function [[TinyLibSystem.with_out]] *)
(*s: function [[TinyLibSystem.with_open_out]] *)
let with_open_out caps f file = with_out open_out caps f file
(*e: function [[TinyLibSystem.with_open_out]] *)
(*s: function [[TinyLibSystem.with_open_append]] *)
let with_open_append caps f file = with_out open_append caps f file
(*e: function [[TinyLibSystem.with_open_append]] *)

(*s: function [[TinyLibSystem.readdir]] *)
let readdir _caps dir = names (str dir)
(*e: function [[TinyLibSystem.readdir]] *)
(*s: function [[TinyLibSystem.is_directory]] *)
let is_directory _caps file =
  try (entry file).e_dir with Failure _ -> false
(*e: function [[TinyLibSystem.is_directory]] *)

(*s: function [[TinyLibSystem.chdir]] *)
let chdir _caps dir = if u_chdir (str dir) < 0 then failwith "cannot"
(*e: function [[TinyLibSystem.chdir]] *)
(*s: function [[TinyLibSystem.stat]] *)
let stat _caps file =
  let e = entry file in { st_dir = e.e_dir; st_size = e.e_size }
(*e: function [[TinyLibSystem.stat]] *)
(*s: function [[TinyLibSystem.exists]] *)
let exists _caps file = try ignore (entry file); true with Failure _ -> false
(*e: function [[TinyLibSystem.exists]] *)
(*s: function [[TinyLibSystem.links]] *)
let links _caps file = (entry file).e_links
(*e: function [[TinyLibSystem.links]] *)
(*s: function [[TinyLibSystem.mtime]] *)
let mtime _caps file = (entry file).e_mtime
(*e: function [[TinyLibSystem.mtime]] *)

(*s: function [[TinyLibSystem.mkdir]] *)
let mkdir _caps dir = if u_mkdir (str dir) < 0 then failwith "cannot"
(*e: function [[TinyLibSystem.mkdir]] *)
(*s: function [[TinyLibSystem.remove]] *)
let remove _caps file = if u_unlink (str file) < 0 then failwith "cannot"
(*e: function [[TinyLibSystem.remove]] *)
(*s: function [[TinyLibSystem.link]] *)
let link _caps a b = if u_link (str a) (str b) < 0 then failwith "cannot"
(*e: function [[TinyLibSystem.link]] *)

(*s: function [[TinyLibSystem.rename]] *)
(* A rename is a copy, a piece at a time as cp does, since a big file
 * does not fit in the heap, then a remove. *)
let rename caps a b =
  if path_names (str a) <> path_names (str b) then begin
    if (stat caps a).st_dir then
      failwith "a directory, which tiny-kernel cannot move";
    let src = open_in caps a in
    let fd = open_out caps b in
    let rec go () =
      let s = u_read src 4096 in
      if s <> "" then begin write_or_fail fd s; go () end
    in
    go ();
    close fd;
    close src;
    remove caps a
  end
(*e: function [[TinyLibSystem.rename]] *)

(*s: function [[TinyLibSystem.is_executable]] *)
let is_executable _caps _file = false
(*e: function [[TinyLibSystem.is_executable]] *)
(*s: function [[TinyLibSystem.set_executable]] *)
let set_executable _caps _file _x = ()
(*e: function [[TinyLibSystem.set_executable]] *)

(*s: function [[TinyLibSystem.touch]] *)
let touch caps file =
  if not (exists caps file) then
    close (open_out caps file)
(*e: function [[TinyLibSystem.touch]] *)

(*s: function [[TinyLibSystem.getcwd]] *)
let getcwd _caps = Fpath.v (u_getcwd ())
(*e: function [[TinyLibSystem.getcwd]] *)

(*****************************************************************************)
(* Time *)
(*****************************************************************************)

(*s: function [[TinyLibSystem.time]] *)
let time _caps = u_time ()
(*e: function [[TinyLibSystem.time]] *)

(*s: function [[TinyLibSystem.sleep]] *)
(* A sleep is a ready on no descriptor, until a tick. *)
let sleep _caps ms =
  if ms > 0 then ignore (u_ready (Array.make 0 0) 0 (u_ticks () + ticks ms))
(*e: function [[TinyLibSystem.sleep]] *)

(*s: function [[TinyLibSystem.millis]] *)
let millis _caps = u_ticks () * 5 / 2
(*e: function [[TinyLibSystem.millis]] *)

(*****************************************************************************)
(* Descriptors *)
(*****************************************************************************)

(*s: function [[TinyLibSystem.open_audio]] *)
(* fd_stdin, fd_draw, fd_mouse, fd_stdout and fd_stderr are in Helpers.
 * A voice of the speaker is an open of /dev/audio, a file like any
 * other for the kernel, under Cap.audio. *)
let open_audio _caps =
  let fd = u_open "/dev/audio" o_anew in
  if fd < 0 then failwith "no speaker" else fd
(*e: function [[TinyLibSystem.open_audio]] *)

(*s: function [[TinyLibSystem.ready]] *)
(* u_ready's until is in ticks, 0 for none: a deadline already passed
 * is the first tick, not none. *)
let ready fds until =
  let t = match until with None -> 0 | Some ms -> max 1 (ticks ms) in
  let r = u_ready (Array.of_list fds) (List.length fds) t in
  if r < 0 then None else Some r
(*e: function [[TinyLibSystem.ready]] *)

(*s: function [[TinyLibSystem.read]] *)
let read fd max = u_read fd max
(*e: function [[TinyLibSystem.read]] *)
(*s: function [[TinyLibSystem.read_all]] *)
let read_all = read_whole
(*e: function [[TinyLibSystem.read_all]] *)
(*s: function [[TinyLibSystem.write]] *)
let write = write_or_fail
(*e: function [[TinyLibSystem.write]] *)

(*s: function [[TinyLibSystem.save]] *)
let save n = let d = u_dup n in if d < 0 then None else Some (keep d)
(*e: function [[TinyLibSystem.save]] *)

(*s: function [[TinyLibSystem.dup2]] *)
let dup2 a b =
  (* (b is now what a program run is to have, even if it was one made
   * here: tiny-windows gives a desktop's program 5 and 6 so) *)
  private_fds := List.filter (fun d -> d <> b) !private_fds;
  if a <> b then begin
    ignore (u_close b);
    let rec go others =
      let d = u_dup a in
      if d = b || d < 0 then List.iter (fun o -> ignore (u_close o)) others
      else go (d :: others)
    in
    go []
  end
(*e: function [[TinyLibSystem.dup2]] *)

(*s: function [[TinyLibSystem.ends]] *)
(* u_pipe and u_box give their two ends in one number: where to read,
 * plus 256 times where to write. Each end is kept in its turn, since a
 * tuple's two would be kept in the compiler's order. *)
let ends what n =
  if n < 0 then failwith ("no " ^ what)
  else
    let r = keep (n mod 256) in
    let w = keep (n / 256) in
    r, w
(*e: function [[TinyLibSystem.ends]] *)
(*s: function [[TinyLibSystem.pipe]] *)
let pipe _caps = ends "pipe" (u_pipe ())
(*e: function [[TinyLibSystem.pipe]] *)
(*s: function [[TinyLibSystem.box]] *)
let box _caps = ends "box" (u_box ())
(*e: function [[TinyLibSystem.box]] *)

(*****************************************************************************)
(* Processes *)
(*****************************************************************************)

(*s: function [[TinyLibSystem.fork]] *)
(* u_fork's -1 means that the kernel's processes are all taken, which rc
 * says as "try again". *)
let fork _caps =
  match u_fork () with
  | -1 -> failwith "try again"
  | 0 -> None
  | p -> Some p
(*e: function [[TinyLibSystem.fork]] *)

(*s: function [[TinyLibSystem.kill]] *)
let kill _caps pid = u_kill pid >= 0
(*e: function [[TinyLibSystem.kill]] *)

(*s: function [[TinyLibSystem.exec]] *)
let exec _caps file argv _env =
  List.iter (fun d -> ignore (u_close d)) !private_fds;
  private_fds := [];
  if List.length argv > 63 then "more than 63 arguments"
  else if u_exec (str file) argv < 0 then "not found" else ""
(*e: function [[TinyLibSystem.exec]] *)

(*s: constant [[TinyLibSystem.ended]] *)
(* The children that ended while another was waited for: their pids and
 * statuses. *)
let ended = ref []
(*e: constant [[TinyLibSystem.ended]] *)

(*s: function [[TinyLibSystem.status]] *)
(* A status's low byte, as rc shows it. A process that the kernel ended
 * (a fault, a kill) has -1, which is 255 in the byte. *)
let status st =
  if st = 0 then "" else if st = 255 then "signal: kill" else string_of_int st
(*e: function [[TinyLibSystem.status]] *)

(*s: function [[TinyLibSystem.waits]] *)
(* Returns the next child that ends, its pid and its status's low byte,
 * or None when there is no child. u_waits's number is the pid times 256
 * plus that byte, mlsys.c's (old: decoded twice here, and its comment
 * "the child's pid, and 256 times it, its status's low byte"). *)
let waits () =
  let r = u_waits () in
  if r < 0 then None else Some (r / 256, r mod 256)
(*e: function [[TinyLibSystem.waits]] *)

(*s: function [[TinyLibSystem.wait]] *)
let rec wait caps pid =
  match List.assoc_opt pid !ended with
  | Some st -> ended := List.filter (fun (p, _) -> p <> pid) !ended; status st
  | None ->
      (match waits () with
       | None -> ""
       | Some ended_one -> ended := ended_one :: !ended; wait caps pid)
(*e: function [[TinyLibSystem.wait]] *)

(*s: function [[TinyLibSystem.wait_any]] *)
let wait_any _caps =
  match !ended with
  | (p, st) :: rest -> ended := rest; Some (p, status st)
  | [] -> Option.map (fun (p, st) -> (p, status st)) (waits ())
(*e: function [[TinyLibSystem.wait_any]] *)

(*s: function [[TinyLibSystem.quote]] *)
(* Quotes a word for rc, a quote inside written ''. *)
let quote w = "'" ^ String.concat "''" (String.split_on_char '\'' w) ^ "'"
(*e: function [[TinyLibSystem.quote]] *)

(*s: constant [[TinyLibSystem.scripts]] *)
(* How many scripts were written, to name their files. *)
let scripts = ref 0
(*e: constant [[TinyLibSystem.scripts]] *)

(*s: function [[TinyLibSystem.shell]] *)
(* Writes the script in a file that removes itself, and runs it by rc
 * in a child made by spawn. Nothing of this process is copied, where a
 * fork would copy it whole (tiny-build's 16 MB at each recipe) for rc's
 * exec to drop it. Returns the child's pid, or None. *)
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
(*e: function [[TinyLibSystem.shell]] *)

(*s: function [[TinyLibSystem.spawn]] *)
let spawn _caps file argv =
  let p = u_spawn (str file) argv (hidden ()) in
  if p < 0 then None else Some p
(*e: function [[TinyLibSystem.spawn]] *)

(*s: function [[TinyLibSystem.exit]] *)
let exit caps e =
  exit
    (match e with
     | Exit.OK -> 0
     | Exit.Err m -> ignore (u_write (fd_stderr caps) (m ^ "\n")); 1
     | Exit.Code n -> n)
(*e: function [[TinyLibSystem.exit]] *)

(*****************************************************************************)
(* The network *)
(*****************************************************************************)

(*s: function [[TinyLibSystem.dial]] *)
(* The connection is kept from a program run, as a pipe's ends are. *)
let dial _caps address port =
  let fd = u_dial address port in
  if fd < 0 then failwith "cannot dial" else keep fd
(*e: function [[TinyLibSystem.dial]] *)
(*e: tiny/TinyLibSystem/tinykernel/TinyLibSystem.ml *)
