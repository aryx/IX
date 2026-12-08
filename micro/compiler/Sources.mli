(* The source files on the console's input, for the programs that run
 * on micro-machine before there is a disk: Self, micro-ml compiling
 * itself, and Boot, the loader. Each file is a line with its name, a
 * line with its number of lines, then its lines; an empty line ends
 * them (micro/tests/self.sh and load.sh write them). *)

(* The next file, its name and its text; None at the end. *)
val next : unit -> (string * string) option

(* lib/List.ml is the module List: micro/'s files have their module's
 * name. *)
val module_name : string -> string
