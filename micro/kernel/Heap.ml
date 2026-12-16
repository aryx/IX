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
 * collector's would do once past hl. In
 * u-ML that rules out what allocates without saying so: a local ref,
 * a tuple, and a call with two arguments of a function the compiler
 * does not know, f a b being (f a) b, the closure of f a made on the
 * way. Its functions take one argument all the same, which is safe
 * whatever calls them, and its loops are while and for loops. Nor can its variables be
 * refs: a ref is a block of the heap, which a collection moves while
 * the collector writes it. They are words at the start of the code
 * area, read and written by Mem.
 *
 * dropped:
 * Against tiny-ml's collector (runtime/ml/ml.c, Cheney's too, in C): a
 * heap that grows, ml.c doubling it when a collection leaves less than
 * half free, where the halves here are fixed at the boot; and the area
 * of big strings, marked and swept rather than copied, so a big string
 * here is copied at every collection.
 *)

(* The tag from which a block holds no values. *)
let no_scan : int = 251

(* A header whose color bits are set is a block already copied: its
 * field 0 is the copy. *)
let copied : int = 0x300

(* The range the machine gave, from the image's end up: the heap's two
 * halves, then the code area (a sixteenth: the library and the corpus
 * take a few hundred KB). Ints, not refs: computed once. *)
let lo : int = Mem.peek 0
let code_hi : int = Mem.limit ()
let code_lo : int = code_hi - ((((code_hi - lo) lsr 4) lsr 2) lsl 2)
let half : int = (((code_lo - lo) lsr 1) lsr 2) lsl 2

(* The collector's variables are words at the code area's start, read
 * and written by Mem: a ref would be a block of the heap, which the
 * collector would move under its own feet. v is their address, each
 * name below a variable's offset:
 * - from_lo, from_hi: the half the machine allocates in; to_lo,
 *   to_hi: the other;
 * - next: where the next copy goes; scanned: the next copy to scan;
 * - at, stop: a loop's range (a local ref would allocate, above);
 * - code_top: the code area's next free byte;
 * - busy: 1 while refill() runs;
 * - current: the slot of the thread that runs (Thread);
 * - nroots, then the roots' ranges, two words each;
 * - threads: the threads' stacks, two words a slot, its sp when it
 *   sleeps and its top, 0 for a free slot; slot 0 is the first
 *   thread's, the machine's own stack. *)
let v : int = code_lo
let from_lo : int = 0
let from_hi : int = 4
let to_lo : int = 8
let to_hi : int = 12
let next : int = 16
let scanned : int = 20
let at : int = 24
let stop : int = 28
let code_top : int = 32
let busy : int = 36
let current : int = 40
let nroots : int = 44
let roots : int = 48
let max_roots : int = 256
let threads : int = roots + (8 * max_roots)
let max_threads : int = 16

let get (var : int) : int = Mem.peek (v + var)

(*****************************************************************************)
(* Copying *)
(*****************************************************************************)

(* The block x once copied: the block is copied to next the first
 * time, its header marked and its field 0 the copy's address; a word
 * out of from is itself. A block of no
 * field has no room for the copy's address, so each word that points
 * to it gets its own copy: only == on empty arrays tells. copy runs
 * once a field of the live blocks, so it calls no function where an
 * instruction does: h lsr 10 is the size. *)
let copy (x : int) : int =
  if x <= Mem.peek (v + from_lo) || x >= Mem.peek (v + from_hi) then x
  else begin
    let h = Mem.peek (x - 4) in
    if h land copied = copied then Mem.peek x
    else begin
      let n = Mem.peek (v + next) in
      let c = n + 4 in
      Mem.poke n h;
      Mem.blit x c (4 * (h lsr 10));
      Mem.poke (v + next) (c + (4 * (h lsr 10)));
      if h lsr 10 > 0 then begin
        Mem.poke (x - 4) (h lor copied);
        Mem.poke x c
      end;
      c
    end
  end

(* The words from a to the variable stop, each replaced by its copy.
 * Only a block's address is written back: Mem.peek() gives an int's
 * word without its bit 30, and Mem.poke() would not give it back. *)
let copy_range (a : int) : unit =
  Mem.poke (v + at) a;
  while get at < get stop do
    let w = Mem.peek (get at) in
    if w land 1 = 0 then Mem.poke (get at) (copy w);
    Mem.poke (v + at) (get at + 4)
  done

(* The copies' fields copied in turn, until the copies are all scanned
 * (Cheney's): to is its own queue, and nothing recurses. *)
let scan () : unit =
  Mem.poke (v + scanned) (get to_lo);
  while get scanned < get next do
    let h = Mem.peek (get scanned) in
    let after = get scanned + 4 + (4 * (h lsr 10)) in
    if h land 0xff < no_scan then begin
      Mem.poke (v + stop) after;
      copy_range (get scanned + 4)
    end;
    Mem.poke (v + scanned) after
  done

let copy_roots () : unit =
  for i = 0 to get nroots - 1 do
    Mem.poke (v + stop) (Mem.peek (v + roots + (8 * i) + 4));
    copy_range (Mem.peek (v + roots + (8 * i)))
  done

(* The threads' stacks, each from its sp to its top: the current
 * one's from the machine's sp, a sleeping one's from where its
 * switch left it (Mem.switch). *)
let copy_stacks () : unit =
  for i = 0 to max_threads - 1 do
    let top = Mem.peek (v + threads + (8 * i) + 4) in
    if top <> 0 then begin
      Mem.poke (v + stop) top;
      if i = get current then copy_range (Mem.sp ())
      else copy_range (Mem.peek (v + threads + (8 * i)))
    end
  done

let collect () : unit =
  Mem.poke (v + next) (get to_lo);
  Mem.poke (v + stop) (Mem.peek 16);
  copy_range (Mem.peek 12);
  copy_roots ();
  copy_stacks ();
  scan ();
  (* The halves swap: the machine allocates after the copies. *)
  let old_lo = get from_lo in
  let old_hi = get from_hi in
  Mem.poke (v + from_lo) (get to_lo);
  Mem.poke (v + from_hi) (get to_hi);
  Mem.poke (v + to_lo) old_lo;
  Mem.poke (v + to_hi) old_hi;
  Mem.set_hp (get next);
  Mem.set_hl (get from_hi)

(* refill bytes: called by micro-ml's code when a block of these bytes,
 * its header included, does not fit under hl. Collects; when the block
 * still does not fit, the machine stops, out of memory. *)
let refill (bytes : int) : unit =
  if get busy = 1 then begin
    print_string "the collector allocated\n";
    exit 3
  end;
  Mem.poke (v + busy) 1;
  collect ();
  Mem.poke (v + busy) 0;
  if Mem.hp () + bytes > Mem.hl () then out_of_memory_ bytes

(*****************************************************************************)
(* The code area *)
(*****************************************************************************)

(* Raised by code() when the area is full, and by add_roots() when there
 * are more modules than it keeps. *)
exception Code_full

(* The address of so many bytes of the code area: where the loader
 * writes the modules it loads, out of the heap, since a code address is
 * no block. A module, once loaded, stays. *)
let code (bytes : int) : int =
  let a = get code_top in
  if a + bytes > code_hi then raise Code_full;
  Mem.poke (v + code_top) (a + (((bytes + 3) lsr 2) lsl 2));
  a

(* add_roots a b: the words from a to b are roots, a loaded module's
 * globals. *)
let add_roots (a : int) (b : int) : unit =
  let n = get nroots in
  if n = max_roots then raise Code_full;
  Mem.poke (v + roots + (8 * n)) a;
  Mem.poke (v + roots + (8 * n) + 4) b;
  Mem.poke (v + nroots) (n + 1)

(* The threads' stacks, for Thread: slot i's sp, as its last switch
 * left it, and its top (0: the slot is free); the slot that runs. *)
let stack_sp (i : int) : int = Mem.peek (v + threads + (8 * i))
let stack_top (i : int) : int = Mem.peek (v + threads + (8 * i) + 4)
let set_stack (i : int) (sp : int) (top : int) : unit =
  Mem.poke (v + threads + (8 * i)) sp;
  Mem.poke (v + threads + (8 * i) + 4) top
let running () : int = get current
let set_running (i : int) : unit = Mem.poke (v + current) i

(* What was allocated before, the module's toplevel values above among
 * them, is in the first half. *)
let init () : unit =
  Mem.poke (v + from_lo) lo;
  Mem.poke (v + from_hi) (lo + half);
  Mem.poke (v + to_lo) (lo + half);
  Mem.poke (v + to_hi) (lo + half + half);
  Mem.poke (v + code_top) (v + threads + (8 * max_threads));
  Mem.poke (v + nroots) 0;
  for i = 0 to max_threads - 1 do Mem.poke (v + threads + (8 * i) + 4) 0 done;
  Mem.poke (v + threads + 4) (Mem.size ());
  Mem.poke (v + current) 0;
  Mem.poke (v + busy) 0;
  Mem.set_hl (get from_hi);
  Mem.set_collector refill

let () = init ()
