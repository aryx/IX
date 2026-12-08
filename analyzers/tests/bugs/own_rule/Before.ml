(* Not a fix of ix's: a program's own rule (its analyze.dl) on its own.
 * A unit declares its own external of the machine's memory, which the
 * program allows in one unit alone, After: no type stops it, the rule
 * does (tiny/TinyKernel/analyze.dl's) *)
external peek : int -> int = "peek"

let first () : int = peek 0
