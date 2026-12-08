(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Heap.mli
 *)

let no_scan : int = 251

exception Full

let white : int = 0
let blue : int = 2
let black : int = 3

let lo : int ref = ref 0
let hi : int ref = ref 0
let mark_lo : int ref = ref 0
let mark_hi : int ref = ref 0
let mark_top : int ref = ref 0
let overflow : bool ref = ref false
let stack_top : int ref = ref 0
let roots : int list ref = ref []

(* The first free block's header, 0 when there is none. *)
let free : int ref = ref 0

(*****************************************************************************)
(* Headers *)
(*****************************************************************************)

let header (size : int) (color : int) (tag : int) : int =
  (size lsl 10) lor (color lsl 8) lor tag

let size_of (h : int) : int = h lsr 10
let color_of (h : int) : int = (h lsr 8) land 3
let tag_of (h : int) : int = h land 0xff

(* The header of the block b (b: a header's address) after it, blocks
 * being one after the other. *)
let next_block (b : int) : int = b + 4 * (size_of (Mem.peek b) + 1)

(*****************************************************************************)
(* Allocation *)
(*****************************************************************************)

let init (l : int) (h : int) (ml : int) (mh : int) (top : int) : unit =
  lo := l;
  hi := h;
  mark_lo := ml;
  mark_hi := mh;
  stack_top := top;
  Mem.poke l (header ((h - l) / 4 - 1) blue 0);
  Mem.poke (l + 4) 0;
  free := l

let add_root (a : int) : unit = roots := a :: !roots

let unlink (prev : int) (next : int) : unit =
  if prev = 0 then free := next else Mem.poke (prev + 4) next

(* First fit, from the free block b (prev: the one before it, 0 if b is
 * the first). A block of exactly n fields is taken whole; a bigger one
 * is split, its tail staying free, if that tail has a field for its
 * link; a block of n + 1 fields is too small for both. *)
let rec take (prev : int) (b : int) (n : int) (tag : int) : int =
  if b = 0 then 0
  else
    let size = size_of (Mem.peek b) in
    let next = Mem.peek (b + 4) in
    if size = n || size >= n + 2 then begin
      if size = n then unlink prev next
      else begin
        let rest = b + 4 * (n + 1) in
        Mem.poke rest (header (size - n - 1) blue 0);
        Mem.poke (rest + 4) next;
        unlink prev rest
      end;
      Mem.poke b (header n white tag);
      for i = 1 to n do Mem.poke (b + 4 * i) 1 done;
      b + 4
    end
    else take b next n tag

(*****************************************************************************)
(* Marking *)
(*****************************************************************************)

let is_block (v : int) : bool = v land 1 = 0 && v > !lo && v < !hi

(* A white block is blackened when it is pushed, so that it is pushed
 * once. When the mark stack is full, it stays black, unscanned, and
 * rescan() finds it. *)
let push (v : int) : unit =
  if is_block v then begin
    let h = Mem.peek (v - 4) in
    if color_of h = white then begin
      Mem.poke (v - 4) (header (size_of h) black (tag_of h));
      if !mark_top < !mark_hi then begin
        Mem.poke !mark_top v;
        mark_top := !mark_top + 4
      end
      else overflow := true
    end
  end

let scan (v : int) : unit =
  let h = Mem.peek (v - 4) in
  if tag_of h < no_scan then
    for i = 0 to size_of h - 1 do push (Mem.peek (v + 4 * i)) done

let drain () : unit =
  while !mark_top > !mark_lo do
    mark_top := !mark_top - 4;
    scan (Mem.peek !mark_top)
  done

let rescan () : unit =
  let b = ref !lo in
  while !b < !hi do
    if color_of (Mem.peek !b) = black then scan (!b + 4);
    b := next_block !b
  done

let mark () : unit =
  mark_top := !mark_lo;
  overflow := false;
  List.iter (fun (r : int) -> push (Mem.peek r)) !roots;
  let a = ref (Mem.sp ()) in
  while !a < !stack_top do
    push (Mem.peek !a);
    a := !a + 4
  done;
  drain ();
  while !overflow do
    overflow := false;
    rescan ();
    drain ()
  done

(*****************************************************************************)
(* Sweeping *)
(*****************************************************************************)

(* Black blocks become white; the others become free, a free block
 * after a free block joining it (last: the free block that a free
 * block would join, 0 after a live block). *)
let sweep () : unit =
  free := 0;
  let last = ref 0 in
  let b = ref !lo in
  while !b < !hi do
    let h = Mem.peek !b in
    let next = next_block !b in
    if color_of h = black then begin
      Mem.poke !b (header (size_of h) white (tag_of h));
      last := 0
    end
    else if !last <> 0 then
      Mem.poke !last
        (header (size_of (Mem.peek !last) + size_of h + 1) blue 0)
    else begin
      Mem.poke !b (header (size_of h) blue 0);
      Mem.poke (!b + 4) !free;
      free := !b;
      last := !b
    end;
    b := next
  done

let collect () : unit =
  mark ();
  sweep ()

let alloc (n : int) (tag : int) : int =
  let v = take 0 !free n tag in
  if v <> 0 then v
  else begin
    collect ();
    let v = take 0 !free n tag in
    if v <> 0 then v else raise Full
  end

let free_words () : int =
  let total = ref 0 in
  let b = ref !free in
  while !b <> 0 do
    total := !total + size_of (Mem.peek !b) + 1;
    b := Mem.peek (!b + 4)
  done;
  !total
