(*s: micro/debugger/Usage.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * What the heap is used for, for a module that shows it (Memory): how
 * much of it, and by which kinds of blocks. Only sizes and kinds are
 * given, never a value nor an address, so no capability is asked for.
 *
 * The allocator only goes up, so the blocks lie one after the other from
 * the half's start to hp, and the size in each header leads to the
 * next (Heap): the heap can be read as a list, dead blocks included.
 *
 *     [h|a a][h|b][h|c c c]...            hp
 *      0      12   20      36              where they are: offsets
 *)

(*****************************************************************************)
(* Sizes *)
(*****************************************************************************)

(*s: functions [[Usage]] sizes *)
(* The heap's two halves follow each other from lo, and the machine
 * allocates in the first until a collection, then in the second, and so
 * on: the parity of their number says which. *)
let side () : int = Mem.collections () land 1

(* In bytes: a half, and what is used of the one in use. *)
let half () : int = (Mem.hl () - Mem.peek 0) / (side () + 1)
let used () : int = Mem.hp () - (Mem.hl () - half ())
(*e: functions [[Usage]] sizes *)

(*****************************************************************************)
(* Kinds *)
(*****************************************************************************)

(*s: type [[Usage.kind]] *)
(* What a block is, by its tag (micro/docs/language.md, "Values"). Data
 * is a tuple, a record, a list's cell, an array or a constructor; Raw is
 * bytes that the collector does not look into, a string's or a
 * picture's. *)
type kind = Data | Function | Raw
(*e: type [[Usage.kind]] *)

(*s: function [[Usage.kind]] *)
let kind (header : int) : kind =
  match header land 0xff with
  | 252 -> Raw
  | 247 -> Function
  | _ -> Data
(*e: function [[Usage.kind]] *)

(*s: function [[Usage.cells]] *)
(* The half in use as cells of size bytes: [cells from most size each]
 * reads the blocks from the offset from, 0 or a block's, up to hp but
 * most of them at most, and calls each c k for each cell c whose first
 * byte is in a block of the kind k. The result is the offset after the
 * last block, to go on from.
 *
 * opti: each is not called for each block, since a call of an unknown
 * function with two arguments allocates (Heap): the reader would fill
 * the heap that it reads. The refs are three blocks for all the walk.
 *
 * A collection may still come in the middle, after which the offsets are
 * those of the half left behind. Its blocks are still there, so the walk
 * ends as it would have; the caller sees that collections() changed, and
 * starts again from 0. *)
let cells (from : int) (most : int) (size : int) (each : int -> kind -> unit)
    : int =
  let start = Mem.hl () - half () and til = used () in
  let at = ref from and n = ref most in
  let cell = ref ((from + size - 1) / size) in
  while !at < til && !n > 0 do
    let header = Mem.peek (start + !at) in
    let after = !at + 4 + ((header lsr 10) * 4) in
    while !cell * size < after do
      each !cell (kind header);
      cell := !cell + 1
    done;
    at := after;
    n := !n - 1
  done;
  !at
(*e: function [[Usage.cells]] *)

(*s: function [[Usage.collections]] *)
let collections () : int = Mem.collections ()
(*e: function [[Usage.collections]] *)
(*e: micro/debugger/Usage.ml *)
