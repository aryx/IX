(* The toplevel, as the modules the boot loads reach it. They do not see
 * the image's modules (Load.mli), and the toplevel is the image's: its
 * compiler's tables are those of every module loaded. So the boot
 * leaves its toplevel, a function, in a word of the code area that the
 * collector keeps up to date (a root), and gives that word's address
 * to the machine, as the kernel's entry (Mem.entry()). run() reads it
 * there and calls it: a system call, made by an ordinary call.
 *)

(* run phrase: the phrase, an expression of u-ML in which env is the
 * capabilities (Cap.t), compiled, run and printed as OCaml's toplevel
 * does: "- : int = 3"; or what went wrong. Failure when there is no
 * toplevel. *)
val run : string -> string
