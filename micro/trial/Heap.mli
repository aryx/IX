(* The collector: allocation from a free list, and mark and sweep. It is
 * written in u-ML over Mem, with no C under it, which is what stage 1's
 * trial wants to see read (notes_language_choice.md, section 7).
 *
 * A value is a word. An int has its bit 0 set (n is 2n+1); any other
 * word is the address of a block's first field, its header one word
 * before, as in OCaml:
 *
 *     a - 4     a         a + 4           a + 4 (n-1)
 *     +-------+---------+---------+ ... +---------+
 *     | header| field 0 | field 1 |     | field n |      a: the value
 *     +-------+---------+---------+ ... +---------+
 *
 *     header:  size (n, 20 bits) | color (2 bits) | tag (8 bits)
 *
 * A block whose tag is no_scan or more (a string, bytes) holds no
 * values, and the collector does not look inside it.
 *
 * The heap is one range [lo, hi) of the memory, cut into blocks one
 * after the other; a free block has the color blue, and its field 0 is
 * the next free block's header (0 at the end). A word that points
 * outside [lo, hi) is not a block of the heap: code, the boot's own
 * data, the stack. So a closure's code address needs no special case.
 *
 * The roots are the slots of the modules' globals, which the loader
 * registers (add_root()), and the stack from Mem.sp() to its top.
 * Marking pushes on a mark stack, a fixed range of the memory; when it
 * overflows, the heap is scanned again for the marked blocks whose
 * fields may not have been seen. So marking never recurses, and the
 * u-ML stack it runs on stays small.
 *
 * The collector's own globals (the refs below its module's toplevel)
 * are allocated before there is a heap: by the boot, outside [lo, hi),
 * so they are never collected. They hold addresses as ints, never a
 * block of the heap.
 *)

(* The tag from which a block holds no values. *)
val no_scan : int

(* No free block is big enough, even after a collection. *)
exception Full

(* init lo hi mark_lo mark_hi stack_top: the heap is [lo, hi), the mark
 * stack [mark_lo, mark_hi), and the u-IX stack ends at stack_top. *)
val init : int -> int -> int -> int -> int -> unit

(* add_root a: the slot at the address a holds a value to keep. *)
val add_root : int -> unit

(* alloc n tag: a block of n fields (n >= 1), each the int 0; the
 * value, the address of its field 0. Collects when no free block is
 * big enough; raises Full if that was not enough. *)
val alloc : int -> int -> int

val collect : unit -> unit

(* The words in free blocks, headers included. *)
val free_words : unit -> int
