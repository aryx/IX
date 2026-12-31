(*s: micro/kernel/Trap.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The traps: what the machine does by itself when a command runs too
 * long, reads a bad address or fills its stack; and ^C. It calls the kernel's
 * handler, below, which makes an exception of it, raised by the command
 * where it was: so it ends the command, and is said where the command's
 * other exceptions are (the Log, an application's box), and u-IX goes
 * on.
 *
 *     Utils.forever ()          the machine          here
 *     jumps, jumps, jumps...    timer: 3, 2, 1, 0 -> handler: ^C typed?
 *     jumps, jumps, jumps... <---------------------- no: another tick
 *     jumps, jumps, jumps...    timer: 3, 2, 1, 0 -> handler: ^C typed?
 *     (Command's handler) <------------------------- yes: Interrupted
 *
 * The timer comes at each tick, a million instructions, and there the
 * input is asked for a ^C (Interrupted); after a slice, some 200 ticks,
 * the command ends without one (Too_long).
 *
 * The timer counts instructions, not time, so that a run is the same
 * each time. It is on only while a command, an application's function or
 * a thread runs (limited), where an exception has somewhere to go.
 *
 * design:
 * - An exception can come between any two instructions, so what must be
 *   done whole is a critical section: the collector, a file written, the
 *   compiler's tables. The timer's trap there is put off: the handler
 *   sets the timer again, for a little, and returns; a ^C stays in the
 *   input meanwhile. A switch of
 *   threads turns the timer off instead (Thread.go_).
 * - A fault in a critical section stops the machine, since what it was
 *   changing is broken.
 * - A command's own data is not protected: one stopped in the middle of
 *   a change leaves it there, as with OCaml's Sys.Break.
 *
 * - The input is asked at the timer's trap, and has no trap of its own:
 *   the machine stays simpler, its JITs know the timer alone, and a test
 *   where ^C comes is the same at each run.
 *
 * dropped:
 * Against tiny-kernel, whose clock's interrupt takes the processor from
 * a process and gives it to another: here it only ends what runs too
 * long. The threads still give the machine to each other themselves.
 * The code of a program that catches every exception in a loop is not
 * stopped, only disturbed.
 *)

(*s: exceptions [[Trap]] *)
exception Interrupted
exception Too_long
exception Bad_address
(* The machine's other faults: a bad opcode, a device it has not. *)
exception Bad_instruction
(*e: exceptions [[Trap]] *)

(*****************************************************************************)
(* The timer *)
(*****************************************************************************)

(*s: function [[Trap.timer]] *)
(* [timer n]: the trap in n instructions, never when n is 0; the answer,
 * how many were left before it, 0 when it was off. *)
let timer (n : int) : int = io_ 6 3 n 0
(*e: function [[Trap.timer]] *)

(*s: variables [[Trap]] tick and slice *)
(* The instructions between two looks at the input: 25 ms by
 * micro-machine's interpreter. (Changed by the traps' test alone.) *)
let tick : int ref = ref 1_000_000

(* The instructions a command may run: some 5 s by micro-machine's
 * interpreter. A phrase may change it: Trap.slice := 0 is no limit,
 * and ^C alone stops it. *)
let slice : int ref = ref 200_000_000
(*e: variables [[Trap]] tick and slice *)

(*s: functions [[Trap]] take and give *)
(* What a command may still run, its budget, is the timer's and what is
 * left after this tick, here. 0 is no budget, the timer off (no command
 * runs); endless is no limit. *)
let endless : int = -1
let after_ : int ref = ref 0

(* [take ()]: the budget taken away, the timer off; [give n]: the budget
 * n given. No trap can come between the two, nor see after_ half
 * done: give sets the timer last. *)
let take () : int =
  let left = timer 0 in
  if left = 0 then 0
  else if !after_ = endless then endless
  else left + !after_

let give (n : int) : unit =
  let now = if n = endless || n > !tick then !tick else n in
  after_ := (if n = endless then endless else n - now);
  ignore (timer now)

(* A command's whole budget. *)
let whole () : int = if !slice = 0 then endless else !slice
(*e: functions [[Trap]] take and give *)

(*s: function [[Trap.limited]] *)
(* [limited f]: f (), stopped by Too_long after a slice, or by ^C. The
 * budget it found goes on after it: one limited function may call
 * another.
 *
 * The budget is given and put back inside the try, since the trap may
 * come at any instruction before it is put back. It may even come in the
 * inner handler, when f raised an exception of its own just before: the
 * outer one then puts the budget back, and has the time to, since the
 * trap's handler leaves 10,000 instructions at least. *)
let limited (f : unit -> 'a) : 'a =
  let left = take () in
  let restore () : unit = ignore (take ()); give left in
  try
    try
      give (whole ());
      let v = f () in
      restore ();
      v
    with e -> restore (); raise e
  with e -> restore (); raise e
(*e: function [[Trap.limited]] *)

(*s: function [[Trap.typed_]] *)
(* Whether ^C was typed, which is then taken from the input: device 4's
 * operation 5, as Input's others. *)
let typed_ () : bool = io_ 4 5 0 0 = 1
(*e: function [[Trap.typed_]] *)

(*s: function [[Trap.check]] *)
(* [check ()]: for who waits, and so runs too few instructions for a tick
 * to come soon (Thread.wait): Interrupted raised if ^C was typed, and a
 * command runs. *)
let check () : unit =
  let left = take () in
  give left;
  if left <> 0 && Mem.held () = 0 && typed_ () then raise Interrupted
(*e: function [[Trap.check]] *)

(*****************************************************************************)
(* The critical sections *)
(*****************************************************************************)

(*s: function [[Trap.with_held_]] *)
(* f () with so many critical sections around it. *)
let with_held_ (n : int) (f : unit -> 'a) : 'a =
  let before = Mem.held () in
  Mem.set_held n;
  let v = try f () with e -> Mem.set_held before; raise e in
  Mem.set_held before;
  v
(*e: function [[Trap.with_held_]] *)

(*s: functions [[Trap]] critical and free *)
(* [critical f]: f (), which no trap stops; [free f]: f (), which traps
 * may stop, called from a critical section (the loader's, which runs
 * the module it loaded). *)
let critical (f : unit -> 'a) : 'a = with_held_ (Mem.held () + 1) f
let free (f : unit -> 'a) : 'a = with_held_ 0 f
(*e: functions [[Trap]] critical and free *)

(*****************************************************************************)
(* The handler *)
(*****************************************************************************)

(*s: variables [[Trap]] samples *)
(* The profile (Profile): the pcs that the timer's traps left, when it
 * is on, up to the array's length; nothing is allocated to keep one. *)
let samples : int array ref = ref (Array.make 0 0)
let sampled : int ref = ref 0
(*e: variables [[Trap]] samples *)

(*s: variable [[Trap.broken]] *)
(* What a breakpoint's trap calls, given its pc and sp (Trace): in a
 * critical section, so that a breakpoint reached meanwhile is passed. *)
let broken : (int -> int -> unit) ref = ref (fun (_ : int) (_ : int) -> ())
(*e: variable [[Trap.broken]] *)

(*s: function [[Trap.renew_]] *)
let renew_ () : unit =
  give (if !slice = 0 then endless else !slice + 10_000)
(*e: function [[Trap.renew_]] *)

(*s: function [[Trap.handler]] *)
(* The machine's causes are 1 the timer, 2 a bad address, 3 the stack's
 * overflow, 4 a division by zero, 5 any other, 6 a breakpoint. Nothing
 * is allocated before the raise: the stack of the code interrupted may
 * hold words that the collector must not see. The timer's trap is the
 * profile's sample, but not in a critical section, where the collector
 * may be moving the array of the samples. A breakpoint is at a
 * function's entry or at a call's return, where the code stopped may
 * allocate itself, so broken may. *)
let handler (cause : 'a) : unit =
  let c = Mem.addr cause in
  if c = 6 then begin
    let pc = Mem.trapped () and sp = Mem.trapped_sp () in
    if Mem.held () = 0 then
      (try critical (fun () -> !broken pc sp) with _ -> ());
    Mem.pass pc;
    Mem.resume ()
  end
  else if Mem.held () > 0 then
    if c = 1 then begin
      ignore (timer 10_000);
      Mem.resume ()
    end else begin
      print_string "a fault in the kernel\n";
      exit 3
    end
  else begin
    if c = 1 && !sampled < Array.length !samples then begin
      (!samples).(!sampled) <- Mem.trapped ();
      incr sampled
    end;
    match c with
    (* a command that catches the exception and goes on has a budget
     * again, whose first trap does not come before the raise is done *)
    | 1 when typed_ () -> renew_ (); raise Interrupted
    | 1 when !after_ = 0 -> renew_ (); raise Too_long
    | 1 -> give !after_; Mem.resume ()
    | 2 -> raise Bad_address
    | 3 -> raise Stack_overflow
    | 4 -> raise Division_by_zero
    | _ -> raise Bad_instruction
  end
(*e: function [[Trap.handler]] *)

(*s: function [[Trap.start]] *)
(* The machine's traps given to the handler, by the system's last module
 * (Desktop, Console): before, a fault stops the machine, as it does the
 * programs that run without a kernel. *)
let start () : unit =
  Mem.set_held 0;
  ignore (Mem.floor (Mem.floor_of (Mem.running ())));
  Mem.set_handler handler
(*e: function [[Trap.start]] *)
(*e: micro/kernel/Trap.ml *)
