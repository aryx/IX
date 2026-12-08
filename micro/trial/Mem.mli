(* The machine's memory, word by word and byte by byte: the one module
 * through which u-IX reads and writes memory without the types' help.
 * Only the kernel's modules use it: the collector (Heap), the drivers
 * (Disk), the loader.
 *
 * In u-IX each function is one instruction of the machine. On the host
 * (this directory's Mem.ml), the memory is a Bytes, so that the
 * collector and the drivers can be tested there.
 *
 * A word has 32 bits and an int 31 (one bit is the int's tag). So
 * peek() gives the word's low 31 bits, read as a signed int (the top
 * bit is lost), and poke() writes an int sign-extended to 32 bits. That
 * is enough for the collector: an address is under 1 GiB, a header is
 * built to fit in 30 bits, and of a word that is not an address only
 * bit 0 is looked at. A word of 32 bits that must be kept whole (an
 * instruction, a pixel) goes byte by byte.
 *
 * Part of stage 1's trial (notes_language_choice.md, section 7).
 *)

(* The memory's size in bytes. *)
val size : int

(* peek a: the word at the address a, a multiple of 4. *)
val peek : int -> int

(* poke a w: w written at a. *)
val poke : int -> int -> unit

val peek_byte : int -> int
val poke_byte : int -> int -> unit

(* The stack pointer, for the collector's scan of the stack. On the
 * host there is no u-IX stack, and it is Mem.size. *)
val sp : unit -> int
