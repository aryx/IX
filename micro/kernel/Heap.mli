(* The collector: Cheney's copying collector, written in u-ML over Mem,
 * with no C under it. micro-ml's code allocates by itself, a bump of hp
 * up to hl (micro/docs/machine.md); when a block does not fit, it calls
 * refill() below, which init() made the collector, and which collects.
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
 * The heap is two halves, from the image's end to the code area. The
 * machine allocates in one, from; a collection copies the blocks that
 * the roots reach into the other, to, one after the other, then the
 * halves swap and the machine allocates after the copies. So the free
 * space is always one range, however the live blocks were spread, and
 * a collection costs what is live, not the heap's size. The price is
 * half the heap, and that a block moves: an address that Mem.addr()
 * gives holds until the next allocation only.
 *
 *     from:  [ a | dead | b | dead dead | c |  ...  ]  hp
 *     to:    [ a | b | c ]  next                         after a collection
 *
 * A block copied keeps its old header marked (its color bits set) and
 * the copy's address in its field 0, so the other words that point to
 * it are given the same copy. The copies are scanned in turn, their
 * fields copied, until the scan reaches next: to is its own queue, and
 * nothing recurses.
 *
 * A word outside from is no block of the heap: the image's code and
 * static data, the code area, the stack's own words (a return address,
 * a frame's), so they need no special case. The roots are the image's
 * globals, the slots between the labels globals and globals_end
 * (Compile.finish()), the loaded modules' globals (add_roots()), and
 * the stack from Mem.sp() to its top. The stack holds only words that
 * were pushed, values or words outside the heap, so the roots are
 * exact, which a collector that moves blocks needs.
 *
 * The collector must not allocate: refill() stops the machine when it
 * is called again before it returns, which an allocation of the
 * collector's would do once past hl. In
 * u-ML that rules out what allocates without saying so: a local ref,
 * a tuple, and a call with two arguments, f a b being (f a) b, the
 * closure of f a made on the way. So its functions take one argument,
 * and its loops are while and for loops. Nor can its variables be
 * refs: a ref is a block of the heap, which a collection moves while
 * the collector writes it. They are words at the start of the code
 * area, read and written by Mem.
 *)

(* The tag from which a block holds no values. *)
val no_scan : int

(* refill bytes: called by micro-ml's code when a block of these bytes,
 * its header included, does not fit under hl. Collects; when the block
 * still does not fit, the machine stops, out of memory. *)
val refill : int -> unit

val collect : unit -> unit

(* The code area: where the loader writes the modules it loads, out of
 * the heap, since a code address is no block. A module, once loaded,
 * stays. code n: the address of n bytes of it. Code_full also when
 * there are more modules than add_roots() keeps. *)
exception Code_full

val code : int -> int

(* add_roots a b: the words from a to b are roots, a loaded module's
 * globals. *)
val add_roots : int -> int -> unit
