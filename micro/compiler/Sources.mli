(* The source files: those on the console's input, which Boot writes
 * to the disk, and the names of the files that the programs on u-IX
 * read from there (Boot, Self). On the input, each file is a line with
 * its name, a line with its number of lines, then its lines; an empty
 * line ends them (micro/tests/boot.sh and self.sh write them). A
 * module's interface comes right after it. *)

(* The next file, its name and its text; None at the end, an empty
 * line or the input's. *)
val next : unit -> (string * string) option

(* Whether the file is an interface, X.mli: it comes right after its
 * X.ml. *)
val is_interface : string -> bool

(* The lines of a text, the empty ones dropped: the files init and
 * build list files so. *)
val lines : string -> string list

(* lib/List.ml is the module List: micro/'s files have their module's
 * name. *)
val module_name : string -> string
