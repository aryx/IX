(* What the builder and the shell both do with children and pipes. These
 * are the loops around Unix's calls that would otherwise break on an
 * interrupt (EINTR) or on a reader that quit (EPIPE). *)

(* Writes all of the string to the descriptor. If the reader quits,
 * what it left unread is dropped. *)
val write_all : Unix.file_descr -> string -> unit

(* Reads all that the descriptor gives, up to its end *)
val read_all : Unix.file_descr -> string

(* Waits for the child to end *)
val waitpid : < Cap.wait; .. > -> int -> Unix.process_status

(* Waits for any child to end; None when there is no child *)
val wait_any : < Cap.wait; .. > -> (int * Unix.process_status) option

(* Splits an environment's NAME=value entries at the first =. The
 * entries without one are dropped. *)
val split_env : string array -> (string * string) list

(* Starts a child running [prog] (looked up in $PATH when it has no '/')
 * with [args] after it, and returns its pid. Its standard input and
 * output are the descriptors given, and its standard error is ours. The
 * command is said with Logs.info (-v), as FS says a file read.
 *
 * It is Unix.create_process, which each system implements its own way:
 * the host's OCaml with posix_spawn (CreateProcess on Windows), and
 * ix's own Unix with fork and exec. The host's never forks the calling
 * program, so a program that has started a domain can spawn too (OCaml
 * 5's Unix.fork fails after one: mini-netscape's worker, tiny-machine's
 * -cores-parallel). A program that cannot be run raises Unix_error in
 * the caller on the host; on ix, the child exits 127. *)
val spawn : < Cap.exec; .. > -> string -> string list -> stdin:Unix.file_descr -> stdout:Unix.file_descr -> int

(* The same, its standard error the descriptor given (dune's, read by
 * Dune_manifest for another dune holding the build directory) *)
val spawn_stderr :
  < Cap.exec; .. > -> string -> string list -> stdin:Unix.file_descr ->
  stdout:Unix.file_descr -> stderr:Unix.file_descr -> int
