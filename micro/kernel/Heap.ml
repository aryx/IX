(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Heap.mli
 *)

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
 * - at, stop: a loop's range (a local ref would allocate, Heap.mli);
 * - code_top: the code area's next free byte;
 * - busy: 1 while refill() runs;
 * - nroots, then the roots' ranges, two words each. *)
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
let nroots : int = 40
let roots : int = 44
let max_roots : int = 256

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
      Mem.blit x c (h lsr 10);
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

let collect () : unit =
  Mem.poke (v + next) (get to_lo);
  Mem.poke (v + stop) (Mem.peek 16);
  copy_range (Mem.peek 12);
  copy_roots ();
  Mem.poke (v + stop) (Mem.size ());
  copy_range (Mem.sp ());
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

exception Code_full

let code (bytes : int) : int =
  let a = get code_top in
  if a + bytes > code_hi then raise Code_full;
  Mem.poke (v + code_top) (a + (((bytes + 3) lsr 2) lsl 2));
  a

let add_roots (a : int) (b : int) : unit =
  let n = get nroots in
  if n = max_roots then raise Code_full;
  Mem.poke (v + roots + (8 * n)) a;
  Mem.poke (v + roots + (8 * n) + 4) b;
  Mem.poke (v + nroots) (n + 1)

(* What was allocated before, the module's toplevel values above among
 * them, is in the first half. *)
let init () : unit =
  Mem.poke (v + from_lo) lo;
  Mem.poke (v + from_hi) (lo + half);
  Mem.poke (v + to_lo) (lo + half);
  Mem.poke (v + to_hi) (lo + half + half);
  Mem.poke (v + code_top) (v + roots + (8 * max_roots));
  Mem.poke (v + nroots) 0;
  Mem.poke (v + busy) 0;
  Mem.set_hl (get from_hi);
  Mem.set_collector refill

let () = init ()
