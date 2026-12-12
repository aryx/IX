(* The machine's memory, word by word and byte by byte, and its heap's
 * words: the one module through which u-IX reads and writes memory
 * without the types' help. Only the kernel's modules use it: the
 * collector (Heap), the loader (Load), later the drivers.
 *
 * peek, poke, peek_byte, poke_byte, sp, obj, addr and blit are
 * primitives micro-ml compiles to the machine's loads and stores, its
 * SP and BLIT (Stdlib.mli says what an external is). The heap's words
 * are the image's header's, its limit IO's device 1
 * (micro/docs/machine.md). Each of those functions takes one argument,
 * so that the collector can call them without allocating (Heap.mli).
 *
 * A word has 31 bits and an int 30 (one bit is the int's tag). So
 * peek() gives the word's low 30 bits, read as a signed int, and
 * poke() writes an int sign-extended. That is enough for the collector:
 * an address is under 512 MiB, a header's 30 bits are read with lsr
 * and land, and of a word that is not an address only bit 0 is looked
 * at.
 *
 * Stage 1's trial wrote the same module for the host, its memory a
 * Bytes (micro/trial/Mem.ml).
 *)

(* peek a: the word at the address a, a multiple of 4. *)
external peek : int -> int = "peek"

(* poke a w: w written at a. *)
external poke : int -> int -> unit = "poke"

external peek_byte : int -> int = "peekb"
external poke_byte : int -> int -> unit = "pokeb"

(* The stack pointer: the stack's words are from there to size(). *)
external sp : unit -> int = "sp"

(* obj a: the value at the address a, a block's first field; addr v:
 * the address of the block v. The loader calls a module it has just
 * written by obj; nothing checks that a block is there. *)
external obj : int -> 'a = "obj"
external addr : 'a -> int = "addr"

(* blit a b n: the n words at a copied to b, whole: a copy by peek
 * and poke would lose each word's bit 30. *)
external blit : int -> int -> int -> unit = "blit"

(* The memory's size in bytes. *)
val size : unit -> int

(* The heap's words, in the image's header: micro-ml's code allocates
 * at hp, up to hl, and past hl calls the collector, a closure of the
 * bytes wanted (micro/docs/machine.md). limit, the machine's, is the
 * end of the range the heap may use, and the stack's bottom. *)
val hp : unit -> int
val hl : unit -> int
val limit : unit -> int
val set_hp : int -> unit
val set_hl : int -> unit
val set_collector : (int -> unit) -> unit

(* The kernel's entry: a word the machine keeps for the kernel, the
 * address where the boot left what the modules it loads must reach,
 * since they do not see the image's (Command). 0 until set. *)
val entry : unit -> int
val set_entry : int -> unit
