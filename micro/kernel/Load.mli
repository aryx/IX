(* The loader: a module's source compiled, linked to the modules loaded
 * before it by their names, written in the code area, and run. The
 * plan's loader read compiled modules from the disk; u-IX has no disk
 * yet (stage 5), and the toplevel, which is the shell (stage 6), must
 * compile what it is given anyway. So the loader is micro-ml kept
 * running: its checker's and its compiler's tables are those of the
 * modules loaded, a module's names are resolved against them, and its
 * code goes to the address the code area gives (Heap.code()), with its
 * globals made roots of the collector.
 *
 * The modules the loader loads are apart from those of the image that
 * runs it: a loaded List is not the image's List, and the image's
 * modules are not seen by the loaded ones. The image is the kernel and
 * micro-ml; the system is what it loads.
 *)

type t = { types : Types.state; code : Compile.state }

val create : unit -> t

(* load t file text: the module of file (Sources.module_name()), its
 * text compiled and loaded, then its initialization run; or, for an
 * X.mli, the interface of the module X just loaded checked, and what
 * the next modules see. Raises what the compiler raises (Lexer.Error,
 * Compile.Error), Heap.Code_full, and what the initialization
 * raises. *)
val load : t -> string -> string -> unit

(* run_checked t file m items: the module m's items, checked already
 * (the toplevel's phrases are, by Types.check_phrase()), compiled,
 * loaded and run. *)
val run_checked : t -> string -> string -> Tree.item list -> unit
