(* The source files on the console's input, for the programs that run
 * on micro-machine before there is a disk: Self, micro-ml compiling
 * itself, and Boot, the loader. Each file is a line with its name, a
 * line with its number of lines, then its lines; an empty line ends
 * them (micro/tests/self.sh and load.sh write them). A module's
 * interface comes right after it. *)

(* The next file, its name and its text; None at the end, an empty
 * line or the input's. *)
val next : unit -> (string * string) option

(* Whether the file is an interface, X.mli: it comes right after its
 * X.ml. *)
val is_interface : string -> bool

(* lib/List.ml is the module List: micro/'s files have their module's
 * name. *)
val module_name : string -> string
