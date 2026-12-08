(* The collector: mark and sweep, written in u-ML over Mem, with no C
 * under it. The machine allocates by itself, a bump of hp up to hl
 * (micro/docs/machine.md); when a block does not fit, it calls refill()
 * below, the image's hook. refill gives the machine the next free
 * range, and collects when there is none left.
 *
 * A value is a word. An int has its bit 0 set (n is 2n+1); any other
 * word is the address of a block's first field, its header one word
 * before:
 *
 *     a - 4     a         a + 4           a + 4 (n-1)
 *     +-------+---------+---------+ ... +---------+
 *     | header| field 0 | field 1 |     | field n |      a: the value
 *     +-------+---------+---------+ ... +---------+
 *
 *     header:  size (n, 20 bits) | color (2 bits) | tag (8 bits)
 *
 * A block whose tag is no_scan or more (a string) holds no values, and
 * the collector does not look inside it.
 *
 * The heap is [lo, hi): from the image's end to the mark stack, below
 * the stack. Its blocks are one after the other, live, dead or free (a
 * free one is blue), so that the sweep can walk them; only the range
 * the machine is filling, [hp, hl), has none yet, and refill makes it
 * one free block first. A word outside [lo, hi) is no block of the
 * heap: the image's code and static data, the stack's own words (a
 * return address, a frame's), so they need no special case.
 *
 * The roots are the image's globals, the slots between the labels
 * globals and globals_end (Compile.finish()), and the stack from
 * Mem.sp() to its top. The stack holds only words that were pushed, so
 * no stale word points into a block since freed. Marking pushes on a
 * mark stack, a fixed range of the memory; when it overflows, the heap
 * is walked again for the marked blocks not yet scanned. So marking
 * never recurses.
 *
 * The collector must not allocate: the machine stops if it does. In
 * u-ML that rules out what allocates without saying so: a local ref,
 * a tuple, and a call with two arguments, f a b being (f a) b, the
 * closure of f a made on the way. So its functions take one argument,
 * its loops are while loops over toplevel refs, and Mem's are
 * instructions or one-argument functions. Its refs are allocated
 * before any collection, as the module starts, and reached from its
 * globals.
 *)

(* The tag from which a block holds no values. *)
val no_scan : int

(* refill words: called by the machine when a block of words words, its
 * header included, does not fit under hl. Gives the machine a free
 * range of at least that many words, collecting if needed; when even
 * that fails, it leaves hp at hl, and the machine stops, out of
 * memory. *)
val refill : int -> unit

val collect : unit -> unit

(* The collections so far. *)
val collections : int ref
