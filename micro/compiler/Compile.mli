(* The code generator: a module's items to the machine's instructions,
 * whole program (the modules one after the other, the library's first,
 * in one state), then the image. It reads the items Types checked: no
 * type is needed, every global name, constructor and field being
 * qualified.
 *
 * The scheme, with micro/docs/machine.md:
 * - a local is a slot of the frame, found by the words the frame has
 *   pushed (env's depth); a let pushes its value and, the body done,
 *   slides the result into its slot (SETLOCAL);
 * - a function of one argument is a closure: its code's label, then
 *   its free variables; fun a b -> e is two;
 * - a toplevel function is a static closure in the image; any other
 *   toplevel value is a slot that the module's code fills;
 * - a call pushes the arguments, the last first, then the function,
 *   then one CALL an argument; TAILCALL in tail position;
 * - a match keeps the value in a slot and tries the cases in order,
 *   each pattern tests then loads its names; none: Match_failure;
 * - a primitive (an external) is its instructions, inline.
 *)

(* A word: a number, an int (its word 2n+1), up to four bytes of a
 * string, a label's address. *)
type operand = Num of int | Int of int | Chars of string | Lab of string

type item =
  | Label of string
  | Ins of Opcode.t * operand
  | Word of operand

type state

(* An error: the file, what is wrong. *)
exception Error of string * string

val create : unit -> state

(* compile_module st file name items *)
val compile_module : state -> string -> string -> Tree.item list -> unit

(* The whole program's items: its code (main first), then its data,
 * then its globals' slots, between the labels globals and
 * globals_end: the collector's roots. *)
val finish : state -> item list

(* The image's bytes, micro/docs/machine.md's words. *)
val assemble : item list -> string

(* Separate loading, for the loader (Load): link st gives the items
 * compiled since the last link, as a module to load: its code, its
 * initialization a function of unit whose closure is at the first
 * label returned, then its globals' slots, between the two others.
 * place st at items: their bytes, to be written at the address at, the
 * labels of the modules placed before resolved. *)
val link : state -> item list * string * string * string
val place : state -> int -> item list -> string

(* The items' size in bytes. *)
val size : item list -> int

(* A label's address, once placed. *)
val address : state -> string -> int

(* The items as micro-machine's text. *)
val text : item list -> string

(* global st name: the address of the slot of the toplevel name
 * (qualified, "M.x"), once placed. *)
val global : state -> string -> int
