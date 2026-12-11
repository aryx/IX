(* The machine's instructions, shared by micro-ml, which emits them,
 * and micro-machine, which runs them. What each one does is in
 * micro/docs/machine.md.
 *
 * In an image an instruction is two words: its opcode's number, then
 * its operand. The number is the opcode's rank in the type, which all
 * lists in the same order, with its name in the assembly text.
 *)

type t =
  | Halt | Const | Local | Setlocal | Arg | Clo | Env | Global | Setglobal
  | Pop | Dup | Field | Setfield | Getidx | Setidx | Getbyte | Setbyte
  | Alloc | Make | Makestr | Tag | Size | Isint
  | Add | Sub | Mul | Div | Mod | Neg | And | Or | Xor | Lsl | Lsr | Asr
  | Eq | Ne | Lt | Le | Gt | Ge
  | Jump | Jumpz | Jumpnz | Call | Tailcall | Ret
  | Pushtrap | Poptrap | Raise | Io | Peek | Poke | Peekb | Pokeb | Sp
  | Obj | Addr | Blit | Fill

val all : (t * string) list

val code : t -> int
val of_code : int -> t
val name : t -> string

(* of_name s: the opcode named s in the assembly text; raises
 * Not_found. *)
val of_name : string -> t
