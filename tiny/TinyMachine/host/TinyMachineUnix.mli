(* What tiny-machine and tiny-machine-socket do with Unix, each call by
 * the capability it needs. Both are Unix programs on the host: they
 * wait on descriptors (select), read and write the disks' files and
 * the helpers' pipes and fifos, and run the helpers. Plan 9's
 * tiny-machine (TinyMachinePlan9) uses it too, through mini-9pi's Unix
 * library, for its disks' files and its console's reader. A tiny program
 * reaches its system through TinyLibSystem, whose descriptors are
 * numbers on both of its systems; these two need Unix's own, so they
 * have this unit, a system unit as TinyLibSystem is
 * (analyzers/datalog/capabilities.dl's system_unit).
 *
 * old: m-ix's lib_core, its Console, FS and Procs, which tied tiny/ to
 * m-ix's library. *)

(* the terminal's descriptors *)
val stdin_fd : < Cap.stdin; .. > -> Unix.file_descr
val stdout_fd : < Cap.stdout; .. > -> Unix.file_descr

(* a file opened to be read, or written as it goes (a disk, a fifo);
 * Unix_error when it cannot *)
val open_in_fd : < Cap.open_in; .. > -> string -> Unix.file_descr
val open_out_fd : < Cap.open_out; .. > -> string -> Unix.file_descr

(* all of a string written, again when a signal interrupts; a reader
 * gone (EPIPE) ends it *)
val write_all : Unix.file_descr -> string -> unit

(* all read, up to the end *)
val read_all : Unix.file_descr -> string
(* [read_pieces fd put] reads all too, giving each piece to put with
 * its offset in the file and its length: a file past a string's 16 MB
 * on 32 bits (a disk of make run's) goes elsewhere, piece by piece.
 * [size fd] is a file's size, read from its start after. *)
val read_pieces : Unix.file_descr -> (Bytes.t -> int -> int -> unit) -> unit
val size : Unix.file_descr -> int

(* [spawn caps prog args ~stdin ~stdout] runs a helper on the
 * descriptors given, its errors on ours, and returns its pid; -v says
 * the command *)
val spawn :
  < Cap.exec; Cap.stdout; Cap.stderr; .. > -> string -> string list ->
  stdin:Unix.file_descr -> stdout:Unix.file_descr -> int
