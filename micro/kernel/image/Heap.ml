(*s: micro/kernel/image/Heap.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The collector: Cheney's copying collector, written in u-ML over Mem,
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
 * the stacks, each thread's (Thread) from its sp to its top. A stack
 * holds only words that were pushed, values or words outside the heap,
 * so the roots are exact, which a collector that moves blocks needs.
 *
 * The collector must not allocate: refill() stops the machine when it
 * is called again before it returns, which an allocation of the
 * collector's would do once past hl. In u-ML that rules out what
 * allocates without saying so: a local ref, a tuple, and a call with
 * two arguments of a function the compiler does not know, f a b being
 * (f a) b, the closure of f a made on the way. Its functions take one
 * argument all the same, which is safe whatever calls them, and its
 * loops are while and for loops. Nor can its variables be refs: a ref
 * is a block of the heap, which a collection moves while the collector
 * writes it. They are words at the start of the code area, read and
 * written by Mem.
 *
 * dropped:
 * Against tiny-ml's collector (runtime/ml/ml.c, Cheney's too, in C): a
 * heap that grows, ml.c doubling it when a collection leaves less than
 * half free, where the halves here are fixed at the boot; and the area
 * of big strings, marked and swept rather than copied, so a big string
 * here is copied at every collection. It costs little, a copy each: the
 * screen's 768 KB are 0.06 ms of a pause of some 200 (on a machine of 34
 * million instructions a second). The pause is the small blocks, most of
 * them the compiler's tables (Compile.forget()).
 *)

(*****************************************************************************)
(* The layout *)
(*****************************************************************************)

(*s: constant [[Heap.no_scan]] *)
(* The tag from which a block holds no values. *)
let no_scan : int = 251
(*e: constant [[Heap.no_scan]] *)

(*s: constant [[Heap.copied]] *)
(* A header whose color bits are set is a block already copied: its
 * field 0 is the copy. *)
let copied : int = 0x300
(*e: constant [[Heap.copied]] *)

(*s: constants [[Heap]] layout *)
(* The range the machine gave, from the image's end up: the heap's two
 * halves, then the code area (a fifth: the whole system's code takes
 * some 650 KB, more than an eighth of 7 MiB, the most t-IX's
 * micro-machine has, while its live heap is about as much). Ints, not
 * refs: computed once. *)
let lo : int = Mem.peek 0
let code_hi : int = Mem.limit ()
let code_lo : int = code_hi - ((((code_hi - lo) / 5) lsr 2) lsl 2)
let half : int = (((code_lo - lo) lsr 1) lsr 2) lsl 2
(*e: constants [[Heap]] layout *)

(*****************************************************************************)
(* The collector's variables *)
(*****************************************************************************)

(*s: constants [[Heap]] variables *)
(* The collector's variables are words at the code area's start, read
 * and written by Mem: a ref would be a block of the heap, which the
 * collector would move under its own feet. v is the first's address,
 * each name below a variable's (opti: addresses, not offsets from v
 * added at each use: a collection takes 13% fewer instructions):
 * - from_lo, from_hi: the half the machine allocates in; to_lo,
 *   to_hi: the other;
 * - next: where the next copy goes; scanned: the next copy to scan;
 * - stop: the end of copy_range()'s words;
 * - code_top: the code area's next free byte;
 * - busy: 1 while refill() runs;
 * - nroots, then the roots' ranges, two words each. *)
let v : int = code_lo
let from_lo : int = v
let from_hi : int = v + 4
let to_lo : int = v + 8
let to_hi : int = v + 12
let next : int = v + 16
let scanned : int = v + 20
let stop : int = v + 24
let code_top : int = v + 28
let busy : int = v + 32
let nroots : int = v + 36
let roots : int = v + 40
let max_roots : int = 256
(*e: constants [[Heap]] variables *)

(*****************************************************************************)
(* Copying *)
(*****************************************************************************)

(*s: function [[Heap.copy]] *)
(* [copy x]: the copy of the block x of from, x being between from_lo
 * and from_hi: the block is copied to next the first time, its header
 * marked and its field 0 the copy's address. A block of no field has no
 * room for the copy's address, so each word that points to it gets its
 * own copy: only == on empty arrays tells. *)
let copy (x : int) : int =
  let h = Mem.peek (x - 4) in
  if h land copied = copied then Mem.peek x
  else begin
    let bytes = (h lsr 10) * 4 in
    let c = Mem.peek next + 4 in
    Mem.poke (c - 4) h;
    (*s: [[Heap.copy()]] copy the fields *)
    (* a string's bytes may be any; the words of the others, values, are
     * copied here when they are few, sooner than by the copier *)
    if h land 0xff >= no_scan then
      blit_bytes_ (Mem.obj (x - 4)) 0 (Mem.obj (c - 4)) 0 bytes
    else if bytes > 128 then Mem.blit x c bytes
    else
      for i = 0 to (bytes lsr 2) - 1 do
        set_field_ (Mem.obj c) i (field_ (Mem.obj x) i)
      done;
    (*e: [[Heap.copy()]] copy the fields *)
    Mem.poke next (c + bytes);
    if bytes > 0 then begin
      Mem.poke (x - 4) (h lor copied);
      Mem.poke x c
    end;
    c
  end
(*e: function [[Heap.copy]] *)

(*s: function [[Heap.copy_range]] *)
(* [copy_range a]: the words from a to the variable stop, each that is
 * the address of a block of from replaced by its copy's. The others are
 * left alone: Mem.peek() gives an int's word without its bit 30, and
 * Mem.poke() would not give it back.
 *
 * opti: this loop runs for each word of the live blocks, so what it
 * reads at each turn is in locals, which allocate nothing (a let of an
 * int, a for's variable), not in the collector's variables, and copy()
 * is called only for a block of from. *)
let copy_range (a : int) : unit =
  let lo = Mem.peek from_lo in
  let hi = Mem.peek from_hi in
  for k = a lsr 2 to (Mem.peek stop lsr 2) - 1 do
    let w = Mem.peek (k * 4) in
    if w land 1 = 0 && w > lo && w < hi then Mem.poke (k * 4) (copy w)
  done
(*e: function [[Heap.copy_range]] *)

(*s: function [[Heap.scan]] *)
(* The copies' fields copied in turn, until the copies are all scanned
 * (Cheney's): to is its own queue, and nothing recurses. *)
let scan () : unit =
  Mem.poke scanned (Mem.peek to_lo);
  while Mem.peek scanned < Mem.peek next do
    let a = Mem.peek scanned + 4 in
    let h = Mem.peek (a - 4) in
    let after = a + ((h lsr 10) * 4) in
    if h land 0xff < no_scan then begin
      Mem.poke stop after;
      copy_range a
    end;
    Mem.poke scanned after
  done
(*e: function [[Heap.scan]] *)

(*s: function [[Heap.copy_roots]] *)
let copy_roots () : unit =
  for i = 0 to Mem.peek nroots - 1 do
    Mem.poke stop (Mem.peek (roots + (i * 8) + 4));
    copy_range (Mem.peek (roots + (i * 8)))
  done
(*e: function [[Heap.copy_roots]] *)

(*s: function [[Heap.copy_stacks]] *)
(* The threads' stacks (Mem's table), each from its sp to its top:
 * the one that runs from the machine's sp, a sleeping one's from where
 * its switch left it (Mem.switch). *)
let copy_stacks () : unit =
  for i = 0 to Mem.max_threads - 1 do
    let top = Mem.stack_top i in
    if top <> 0 then begin
      Mem.poke stop top;
      if i = Mem.running () then copy_range (Mem.sp ())
      else copy_range (Mem.stack_sp i)
    end
  done
(*e: function [[Heap.copy_stacks]] *)

(*s: function [[Heap.collect]] *)
let collect () : unit =
  (*s: [[Heap.collect()]] copy from the roots *)
  Mem.poke next (Mem.peek to_lo);
  Mem.poke stop (Mem.peek 16);
  copy_range (Mem.peek 12);
  copy_roots ();
  copy_stacks ();
  (*e: [[Heap.collect()]] copy from the roots *)
  scan ();
  (*s: [[Heap.collect()]] swap the halves *)
  (* The halves swap: the machine allocates after the copies. *)
  let old_lo = Mem.peek from_lo in
  let old_hi = Mem.peek from_hi in
  Mem.poke from_lo (Mem.peek to_lo);
  Mem.poke from_hi (Mem.peek to_hi);
  Mem.poke to_lo old_lo;
  Mem.poke to_hi old_hi;
  Mem.set_collections (Mem.collections () + 1);
  Mem.set_hp (Mem.peek next);
  Mem.set_hl (Mem.peek from_hi)
  (*e: [[Heap.collect()]] swap the halves *)
(*e: function [[Heap.collect]] *)

(*s: function [[Heap.refill]] *)
(* [refill bytes]: called by micro-ml's code when a block of these bytes,
 * its header included, does not fit under hl. Collects; when the block
 * still does not fit, the machine stops, out of memory. *)
let refill (bytes : int) : unit =
  (*s: [[Heap.refill()]] stop if the collector allocated *)
  if Mem.peek busy = 1 then begin
    print_string "the collector allocated\n";
    exit 3
  end;
  (*e: [[Heap.refill()]] stop if the collector allocated *)
  (*s: [[Heap.refill()]] enter a critical section *)
  (* a critical section (Trap), which may need the stack's reserve *)
  Mem.set_held (Mem.held () + 1);
  let floor = Mem.floor 0 in
  ignore (Mem.floor (floor - Mem.reserve));
  (*e: [[Heap.refill()]] enter a critical section *)
  Mem.poke busy 1;
  collect ();
  Mem.poke busy 0;
  (*s: [[Heap.refill()]] leave the critical section *)
  ignore (Mem.floor floor);
  Mem.set_held (Mem.held () - 1);
  (*e: [[Heap.refill()]] leave the critical section *)
  if Mem.hp () + bytes > Mem.hl () then out_of_memory_ bytes
(*e: function [[Heap.refill]] *)

(*****************************************************************************)
(* The code area *)
(*****************************************************************************)

(*s: exception [[Heap.Code_full]] *)
(* Raised by code() when the area is full, and by add_roots() when there
 * are more modules than it keeps. *)
exception Code_full
(*e: exception [[Heap.Code_full]] *)

(*s: function [[Heap.code]] *)
(* The address of so many bytes of the code area: where the loader
 * writes the modules it loads, out of the heap, since a code address is
 * no block. A module, once loaded, stays. *)
let code (bytes : int) : int =
  let a = Mem.peek code_top in
  if a + bytes > code_hi then raise Code_full;
  Mem.poke code_top (a + (((bytes + 3) lsr 2) lsl 2));
  a
(*e: function [[Heap.code]] *)

(*s: function [[Heap.add_roots]] *)
(* [add_roots a b]: the words from a to b are roots, a loaded module's
 * globals. *)
let add_roots (a : int) (b : int) : unit =
  let n = Mem.peek nroots in
  if n = max_roots then raise Code_full;
  Mem.poke (roots + (n * 8)) a;
  Mem.poke (roots + (n * 8) + 4) b;
  Mem.poke nroots (n + 1)
(*e: function [[Heap.add_roots]] *)

(*****************************************************************************)
(* The start *)
(*****************************************************************************)

(*s: function [[Heap.init]] *)
(* The heap's halves and the code area set, and the collector made
 * micro-ml's: what was allocated before, the module's toplevel values
 * above among them, is in the first half. *)
let init () : unit =
  (*s: [[Heap.init()]] set the halves *)
  Mem.poke from_lo lo;
  Mem.poke from_hi (lo + half);
  Mem.poke to_lo (lo + half);
  Mem.poke to_hi (lo + half + half);
  (*e: [[Heap.init()]] set the halves *)
  (*s: [[Heap.init()]] set the code area *)
  Mem.poke code_top (roots + (max_roots * 8));
  Mem.poke nroots 0;
  (*e: [[Heap.init()]] set the code area *)
  (*s: [[Heap.init()]] set the threads table *)
  for i = 1 to Mem.max_threads - 1 do Mem.set_stack i 0 0 done;
  Mem.set_stack 0 0 (Mem.size ());
  Mem.set_running 0;
  Mem.set_collections 0;
  (*e: [[Heap.init()]] set the threads table *)
  Mem.poke busy 0;
  Mem.set_hl (Mem.peek from_hi);
  Mem.set_collector refill
(*e: function [[Heap.init]] *)

(*s: toplevel [[Heap._1]] *)
let () = init ()
(*e: toplevel [[Heap._1]] *)
(*e: micro/kernel/image/Heap.ml *)
