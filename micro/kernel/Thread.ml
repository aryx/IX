(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Threads: functions that run in turn in the one address space, each
 * on a stack of its own, as Plan 9's libthread runs its threads in a
 * proc. A thread runs until it gives the machine to the next, by
 * yield(), or ends; nothing takes the machine from it (there is no
 * clock's interrupt), so a loop that never yields still holds u-IX, as
 * in Oberon. What a thread is waiting for (the network, a channel) it
 * waits for by yielding until it comes.
 *
 * A thread is a slot of Heap's table: its stack's sp while it sleeps,
 * and its top, which the collector reads to scan each stack. Slot 0 is
 * the first thread, on the machine's own stack, which never ends. The
 * others' stacks are cut from the lower half of the stack's area (the
 * memory's top quarter), the first thread keeping the upper half:
 *
 *     limit                         half                        size
 *     | 1 | 2 | ... | 15 |           | the first thread's stack   |
 *       each slot's top at its right; a stack grows to the left
 *
 * A switch (Mem.switch, a few instructions) leaves the stack's sp, fp
 * and innermost handler on the stack left, and takes another's. The
 * code that resumes is the one after that other thread's own switch,
 * in go_ below, which a stack that never ran (spawn's) starts too: its
 * words are made as a switch would have left them, and go_ then sees
 * the slot is fresh and runs the thread's function. A stack that
 * overflows into the one under it is not caught: the machine checks
 * only the area's bottom.
 *
 * dropped:
 * Against libthread: procs (one here), and the channels, Chan, over
 * yield; against Oberon's tasks, called by the central loop, a thread
 * keeps its place in a function, so a protocol need not be written as
 * a state machine.
 *)

(* An exception's field: its name is field 0, as
 * Stdlib's handler of last resort reads it. *)
external field_ : 'a -> int -> 'b = "getidx"

(* The slots' functions, and whether each has started. *)
let bodies_ : (unit -> unit) array = Array.make Heap.max_threads (fun () -> ())
let fresh_ : bool array = Array.make Heap.max_threads false

(* The slot that switched to the one running: its sp is known only once
 * the switch returns, on the other stack. *)
let prev_ : int ref = ref 0

(* Slot i's stack's top, for i from 1. *)
let top_ (i : int) : int =
  let half = Mem.limit () + ((Mem.size () - Mem.limit ()) / 2) in
  let each = (((half - Mem.limit ()) / (Heap.max_threads - 1)) / 4) * 4 in
  Mem.limit () + (i * each)

(* The stack left, on the one taken: its sp kept, unless its thread
 * ended. Nothing is allocated between the switch and this, so the
 * collector never reads a stale sp. *)
let after_ (sp : int) : unit =
  let i = !prev_ in
  if Heap.stack_top i <> 0 then Heap.set_stack i sp (Heap.stack_top i)

(* The next slot after i that has a thread, i itself if none. *)
let next_ (i : int) : int =
  let j = ref ((i + 1) mod Heap.max_threads) in
  while !j <> i && Heap.stack_top !j = 0 do
    j := (!j + 1) mod Heap.max_threads
  done;
  !j

let rec go_ (j : int) : unit =
  prev_ := Heap.running ();
  Heap.set_running j;
  after_ (Mem.switch (Heap.stack_sp j));
  if fresh_.(Heap.running ()) then start_ ()

(* A fresh thread's function run, on its stack; then its slot freed and
 * the next thread taken, for good. An exception its function lets out
 * is said, and ends the thread alone. The next is chosen before the
 * slot is freed: from then on, the collector no longer scans this
 * stack, and nothing may be allocated. *)
and start_ () : unit =
  let i = Heap.running () in
  fresh_.(i) <- false;
  (try bodies_.(i) ()
   with e ->
     print_string ("a thread's uncaught exception " ^ field_ e 0 ^ "\n"));
  bodies_.(i) <- (fun () -> ());
  let j = next_ i in
  Heap.set_stack i 0 0;
  go_ j

(* The machine given to the next thread, if there is one. *)
let yield () : unit =
  let i = Heap.running () in
  let j = next_ i in
  if j <> i then go_ j

(* f made a thread, which runs at a yield: its stack's top words made
 * as Mem.switch leaves them (the handler none, fp four words of zeros
 * above, the sp taken a word of no use). Failure when there are
 * already Heap.max_threads. *)
let spawn (f : unit -> unit) : unit =
  let k = ref 1 in
  while !k < Heap.max_threads && Heap.stack_top !k <> 0 do incr k done;
  if !k = Heap.max_threads then failwith "too many threads";
  let top = top_ !k in
  for w = 1 to 7 do Mem.poke (top - (4 * w)) 0 done;
  Mem.poke (top - 24) (top - 16);
  Heap.set_stack !k (top - 28) top;
  bodies_.(!k) <- f;
  fresh_.(!k) <- true

(* The threads there are, the first one included. *)
let count () : int =
  let n = ref 0 in
  for i = 0 to Heap.max_threads - 1 do
    if Heap.stack_top i <> 0 then incr n
  done;
  !n
