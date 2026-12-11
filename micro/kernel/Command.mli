(* The toplevel, as the modules the boot loads reach it. They do not see
 * the image's modules (Load.mli), and the toplevel is the image's: its
 * compiler's tables are those of every module loaded. So the boot
 * leaves its toplevel, a function, in a word of the code area that the
 * collector keeps up to date (a root), and gives that word's address
 * to the machine, as the kernel's entry (Mem.entry()). Command reads it
 * there and calls it: a system call, made by an ordinary call.
 *)

(* run phrase: the phrase, an expression of u-ML in which env is the
 * capabilities (Cap.t), compiled, run and printed as OCaml's toplevel
 * does: "- : int = 3"; or what went wrong. Failure when there is no
 * toplevel. *)
val run : string -> string

(* value phrase ty: the phrase's value, when its type is ty, as the
 * toplevel prints it ("Texts.element"); an exception when not, or when
 * the phrase is wrong. As Mem.obj, the caller says the type it wants:
 * ty is checked, the result's type is the caller's word. *)
val value : string -> string -> 'a

(* answer phrase: run, the value as a shell prints it (Toplevel.answer). *)
val answer : string -> string

(* names prefix: the values loaded whose name starts with prefix, with
 * their types (Toplevel.names). *)
val names : string -> (string * string) list
