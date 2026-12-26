(*s: micro/kernel/Thread.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Threads: functions that run in turn in the one address space, each
 * on a stack of its own, as Plan 9's libthread runs its threads in a
 * proc. A thread runs until it gives the machine to the next, by
 * yield(), or ends; nothing gives the machine to another meanwhile, as
 * in Oberon, but a thread that never yields is ended by the machine's
 * timer (Trap). What a thread is waiting for (the network, another thread) it
 * waits for by yielding until it comes; a device's wait (wait()) lasts
 * 10 ms at most, the others running in between.
 *
 * A thread is a slot of Mem's table: its stack's sp while it sleeps,
 * and its top, which the collector reads to scan each stack. Slot 0 is
 * the first thread, on the machine's own stack, which never ends. The
 * others' stacks are cut from the lower half of the stack's area (the
 * memory's top quarter), above the table, the first thread keeping
 * the upper half:
 *
 *     limit                                 half                     size
 *     | table | 1 | 2 | ... | 15 |           | the first thread's stack |
 *               each slot's top at its right; a stack grows to the left
 *
 * A switch (Mem.switch, a few instructions) leaves the stack's sp, fp
 * and innermost handler on the stack left, and takes another's. The
 * code that resumes is the one after that other thread's own switch,
 * in go_ below, which a stack that never ran (spawn's) starts too: its
 * words are made as a switch would have left them, and go_ then sees
 * the slot is fresh and runs the thread's function. A stack that
 * passes its floor (Mem.floor_of) is caught by the machine, and its
 * thread ended by Stack_overflow (Trap).
 *
 * dropped:
 * Against libthread: procs (one here), and the channels, which no
 * part of u-IX needed: threads share the heap, and the one that waits
 * yields until its value is there; against Oberon's tasks, called by
 * the central loop, a thread keeps its place in a function, so a
 * protocol need not be written as a state machine.
 *)

(*****************************************************************************)
(* The slots *)
(*****************************************************************************)

(*s: variables [[Thread]] slots *)
(* The slots' functions, and whether each has started. *)
let bodies_ : (unit -> unit) array = Array.make Mem.max_threads (fun () -> ())
let fresh_ : bool array = Array.make Mem.max_threads false

(* The slot that switched to the one running: its sp is known only once
 * the switch returns, on the other stack. *)
let prev_ : int ref = ref 0
(*e: variables [[Thread]] slots *)

(*s: function [[Thread.after_]] *)
(* The stack left, on the one taken: its sp kept, unless its thread
 * ended. Nothing is allocated between the switch and this, so the
 * collector never reads a stale sp. *)
let after_ (sp : int) : unit =
  let i = !prev_ in
  if Mem.stack_top i <> 0 then Mem.set_stack i sp (Mem.stack_top i)
(*e: function [[Thread.after_]] *)

(*s: function [[Thread.next_]] *)
(* The next slot after i that has a thread, i itself if none. *)
let next_ (i : int) : int =
  let j = ref ((i + 1) mod Mem.max_threads) in
  while !j <> i && Mem.stack_top !j = 0 do
    j := (!j + 1) mod Mem.max_threads
  done;
  !j
(*e: function [[Thread.next_]] *)

(*****************************************************************************)
(* Switching *)
(*****************************************************************************)

(*s: function [[Thread.go_]] *)
(* [go_ j]: the machine given to slot j's thread. No trap comes
 * meanwhile: the timer is off, and the stack's floor (Mem.floor) the
 * lowest, until the thread that goes on has its own again. The budget
 * (Trap.give) is what was left of it for slot 0, whose command waited; a
 * whole one for the others, at each turn. *)
let rec go_ (j : int) : unit =
  let left = Trap.take () in
  let floor = Mem.floor 0 in
  prev_ := Mem.running ();
  Mem.set_running j;
  after_ (Mem.switch (Mem.stack_sp j));
  if fresh_.(Mem.running ()) then start_ ();
  ignore (Mem.floor floor);
  Trap.give (if Mem.running () = 0 then left else Trap.whole ())
(*e: function [[Thread.go_]] *)

(*s: function [[Thread.start_]] *)
(* A fresh thread's function run, on its stack; then its slot freed and
 * the next thread taken, for good. An exception its function lets out
 * is said, and ends the thread alone. The next is chosen before the
 * slot is freed: from then on, the collector no longer scans this
 * stack, and nothing may be allocated. *)
and start_ () : unit =
  let i = Mem.running () in
  fresh_.(i) <- false;
  ignore (Mem.floor (Mem.floor_of i));
  (try Trap.limited bodies_.(i)
   with e ->
     (* its name, field 0, as Stdlib's handler of last resort reads it *)
     print_string ("a thread's uncaught exception " ^ field_ e 0 ^ "\n"));
  bodies_.(i) <- (fun () -> ());
  let j = next_ i in
  Mem.set_stack i 0 0;
  go_ j
(*e: function [[Thread.start_]] *)

(*s: function [[Thread.yield]] *)
(* The machine given to the next thread, if there is one. *)
let yield () : unit =
  let i = Mem.running () in
  let j = next_ i in
  if j <> i then go_ j
(*e: function [[Thread.yield]] *)

(*****************************************************************************)
(* Spawning *)
(*****************************************************************************)

(*s: function [[Thread.spawn]] *)
(* [spawn f]: f made a thread, which runs at a yield: its stack's top words made
 * as Mem.switch leaves them (the handler none, fp four words of zeros
 * above, the sp taken a word of no use). Failure when there are
 * already Mem.max_threads. *)
let spawn (f : unit -> unit) : unit =
  let k = ref 1 in
  while !k < Mem.max_threads && Mem.stack_top !k <> 0 do incr k done;
  if !k = Mem.max_threads then failwith "too many threads";
  let top = Mem.top !k in
  for w = 1 to 7 do Mem.poke (top - (4 * w)) 0 done;
  Mem.poke (top - 24) (top - 16);
  Mem.set_stack !k (top - 28) top;
  bodies_.(!k) <- f;
  fresh_.(!k) <- true
(*e: function [[Thread.spawn]] *)

(*s: function [[Thread.count]] *)
(* The threads there are, the first one included. *)
let count () : int =
  let n = ref 0 in
  for i = 0 to Mem.max_threads - 1 do
    if Mem.stack_top i <> 0 then incr n
  done;
  !n
(*e: function [[Thread.count]] *)

(*****************************************************************************)
(* The clock and the waits *)
(*****************************************************************************)

(*s: constant [[Thread.clock_]] *)
(* u-IX's clock, in ms: the time the threads waited for the devices,
 * the waits that ended with nothing (wait() below), which a wait's
 * end is counted on. The waits come one after the other, so it follows
 * the time when u-IX waits more than it computes; it stops while a
 * thread computes, and goes as the events go under micro-machine
 * -events, whose waits take no time. *)
let clock_ : int ref = ref 0
(*e: constant [[Thread.clock_]] *)

(*s: function [[Thread.now]] *)
(* The clock read, by who holds its capability: the waits themselves
 * need none, as a thread may always give the others its time. *)
let now (_ : Cap.clock) : int = !clock_
(*e: function [[Thread.now]] *)

(*s: function [[Thread.waited_]] *)
(* [waited_ poll ms start]: wait's polls, from start on the clock. *)
let rec waited_ (poll : int -> bool) (ms : int) (start : int) : bool =
  let t =
    if count () > 1 then 10 else if ms = 0 then 0 else ms - (!clock_ - start)
  in
  let came = poll t in
  if not came then clock_ := !clock_ + t;
  Trap.check ();
  match () with
  | _ when came -> true
  | _ when ms > 0 && !clock_ - start >= ms -> false
  | _ -> yield (); waited_ poll ms start
(*e: function [[Thread.waited_]] *)

(*s: function [[Thread.wait]] *)
(* [wait poll ms]: poll t asks a device whether something came within t
 * ms (0: as long as it takes), until it does, or ms passed on the
 * clock (0: never). With other threads, poll waits 10 ms at most, and
 * they run between two polls; alone, it waits the whole time. Whether
 * something came. ^C ends the wait of a command (Trap.check). *)
let wait (poll : int -> bool) (ms : int) : bool = waited_ poll ms !clock_
(*e: function [[Thread.wait]] *)
(*e: micro/kernel/Thread.ml *)
