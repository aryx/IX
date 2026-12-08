(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Heap.mli
 *)

let no_scan : int = 251

(* The colors in a header, at bit 8: white is 0. *)
let blue : int = 0x200
let black : int = 0x300

(* The mark stack's bytes. *)
let mark_bytes : int = 65536

let lo : int ref = ref 0
let hi : int ref = ref 0
let mark_lo : int ref = ref 0
let mark_hi : int ref = ref 0
let mark_top : int ref = ref 0
let overflow : bool ref = ref false

(* The first free block's header, 0 when there is none. *)
let free : int ref = ref 0

let collections : int ref = ref 0

(* The loops' variables: a local ref would allocate (Heap.mli). Each
 * function has its own. *)
let at : int ref = ref 0
let stop : int ref = ref 0
let walk : int ref = ref 0
let last : int ref = ref 0

(*****************************************************************************)
(* Headers *)
(*****************************************************************************)

let size_of (h : int) : int = h lsr 10

(* The header of a free block of size fields. *)
let free_header (size : int) : int = (size lsl 10) lor blue

(* The header of the block after the block b (b: a header's address). *)
let next_block (b : int) : int = b + (4 * (size_of (Mem.peek b) + 1))

(*****************************************************************************)
(* Marking *)
(*****************************************************************************)

(* A white block is blackened when it is pushed, so that it is pushed
 * once. When the mark stack is full, it stays black, unscanned, and
 * rescan() finds it. push and scan run once a field of the live
 * blocks, so, as sweep() below, they call no function where an
 * instruction does. *)
let push (v : int) : unit =
  if v land 1 = 0 && v > !lo && v < !hi then begin
    let h = Mem.peek (v - 4) in
    if h land black = 0 then begin
      Mem.poke (v - 4) (h lor black);
      if !mark_top < !mark_hi then begin
        Mem.poke !mark_top v;
        mark_top := !mark_top + 4
      end
      else overflow := true
    end
  end

(* The last field first: of a list's cell, the head is pushed last and
 * scanned next, so that a long list keeps one cell on the mark stack
 * instead of all its heads. *)
let scan (v : int) : unit =
  let h = Mem.peek (v - 4) in
  if h land 0xff < no_scan then
    for i = (h lsr 10) - 1 downto 0 do push (Mem.peek (v + (4 * i))) done

let drain () : unit =
  while !mark_top > !mark_lo do
    mark_top := !mark_top - 4;
    scan (Mem.peek !mark_top)
  done

let rescan () : unit =
  walk := !lo;
  while !walk < !hi do
    if Mem.peek !walk land black = black then scan (!walk + 4);
    walk := next_block !walk
  done

(* The words from a to stop pushed. *)
let push_range (a : int) : unit =
  at := a;
  while !at < !stop do
    push (Mem.peek !at);
    at := !at + 4
  done

let mark () : unit =
  mark_top := !mark_lo;
  overflow := false;
  stop := Mem.peek 16;
  push_range (Mem.peek 12);
  stop := Mem.size ();
  push_range (Mem.sp ());
  drain ();
  while !overflow do
    overflow := false;
    rescan ();
    drain ()
  done

(*****************************************************************************)
(* Sweeping *)
(*****************************************************************************)

(* The free run that starts at last, if any, put on the free list; a
 * block of no field has no room for the link, and stays off it. *)
let end_run () : unit =
  if !last <> 0 && size_of (Mem.peek !last) > 0 then begin
    Mem.poke (!last + 4) !free;
    free := !last
  end;
  last := 0

(* Black blocks become white; the others become free, a free block
 * after a free block joining it (last: the run's first block). The
 * loop runs once a block of the heap, so it calls no function where an
 * instruction does: h lsr 10 is the size, and adding (s + 1) lsl 10 to
 * a header adds s + 1 to its size. *)
let sweep () : unit =
  free := 0;
  last := 0;
  walk := !lo;
  while !walk < !hi do
    let h = Mem.peek !walk in
    let next = !walk + ((h lsr 10) lsl 2) + 4 in
    if h land black = black then begin
      Mem.poke !walk (h - black);
      if !last <> 0 then end_run ()
    end
    else if !last <> 0 then
      Mem.poke !last (Mem.peek !last + (((h lsr 10) + 1) lsl 10))
    else begin
      Mem.poke !walk (((h lsr 10) lsl 10) lor blue);
      last := !walk
    end;
    walk := next
  done;
  end_run ()

let collect () : unit =
  mark ();
  sweep ();
  incr collections

(*****************************************************************************)
(* The machine's ranges *)
(*****************************************************************************)

(* The rest of the range the machine was filling made a free block, so
 * that the heap can be walked. *)
let close_range () : unit =
  let hp = Mem.hp () in
  let hl = Mem.hl () in
  if hl > hp then Mem.poke hp (free_header (((hl - hp) lsr 2) - 1))

(* The first free block of at least words words taken off the list and
 * given to the machine; false if there is none. The blocks too small
 * on the way are dropped from the list, so that no later call walks
 * them again: they stay free in the heap, and the next sweep finds
 * them. *)
let take (words : int) : bool =
  while !free <> 0 && (Mem.peek !free lsr 10) + 1 < words do
    free := Mem.peek (!free + 4)
  done;
  if !free = 0 then false
  else begin
    let b = !free in
    free := Mem.peek (b + 4);
    Mem.set_hp b;
    Mem.set_hl (b + (4 * ((Mem.peek b lsr 10) + 1)));
    true
  end

let refill (words : int) : unit =
  close_range ();
  if not (take words) then begin
    collect ();
    if not (take words) then Mem.set_hp (Mem.hl ())
  end

(* The heap from the image's end to the mark stack, which takes the top
 * of the range the machine gave. What was allocated before, this
 * module's refs among them, is the heap's first blocks. *)
let init () : unit =
  lo := Mem.peek 0;
  mark_hi := Mem.limit ();
  mark_lo := !mark_hi - mark_bytes;
  hi := !mark_lo;
  Mem.set_hl !hi

let () = init ()
