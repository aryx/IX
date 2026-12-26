(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The traps: what the machine does by itself when a command runs too
 * long, reads a bad address or fills its stack. It calls the kernel's
 * handler, below, which makes an exception of it, raised by the command
 * where it was: so it ends the command, and is said where the command's
 * other exceptions are (the Log, an application's box), and u-IX goes
 * on.
 *
 *     Utils.forever ()          the machine          here
 *     jumps, jumps, jumps...    timer: 3, 2, 1, 0 -> handler: raise
 *     (Command's handler) <------------------------- Too_long
 *
 * The timer counts instructions, not time, so that a run is the same
 * each time. It is on only while a command, an application's function or
 * a thread runs (limited), where an exception has somewhere to go.
 *
 * design:
 * - An exception can come between any two instructions, so what must be
 *   done whole is a critical section: the collector, a file written, the
 *   compiler's tables. The timer's trap there is put off: the handler
 *   sets the timer again, for a little, and returns. A switch of
 *   threads turns the timer off instead (Thread.go_).
 * - A fault in a critical section stops the machine, since what it was
 *   changing is broken.
 * - A command's own data is not protected: one stopped in the middle of
 *   a change leaves it there, as with OCaml's Sys.Break.
 *
 * dropped:
 * Against tiny-kernel, whose clock's interrupt takes the processor from
 * a process and gives it to another: here it only ends what runs too
 * long. The threads still give the machine to each other themselves.
 * The code of a program that catches every exception in a loop is not
 * stopped, only disturbed.
 *)

exception Too_long
exception Bad_address
(* The machine's other faults: a bad opcode, a device it has not. *)
exception Bad_instruction

(*****************************************************************************)
(* The timer *)
(*****************************************************************************)

(* [timer n]: the trap in n instructions, never when n is 0; the answer,
 * how many were left before it, 0 when it was off. *)
let timer (n : int) : int = io_ 6 3 n 0

(* The instructions a command may run: some 5 s by micro-machine's
 * interpreter. A phrase may change it: Trap.slice := 0 is no limit. *)
let slice : int ref = ref 200_000_000

(* [limited f]: f (), stopped by Too_long after a slice. The timer it
 * found goes on after it: one limited function may call another.
 *
 * The timer is set and put back inside the try, since the trap may come
 * at any instruction before it is put back. It may even come in the
 * inner handler, when f raised an exception of its own just before: the
 * outer one then puts the timer back, and has the time to, since the
 * trap's handler leaves 10,000 instructions at least. *)
let limited (f : unit -> 'a) : 'a =
  let left = timer 0 in
  let restore (e : exn) : 'a = ignore (timer left); raise e in
  try
    try
      ignore (timer !slice);
      let v = f () in
      ignore (timer left);
      v
    with e -> restore e
  with e -> restore e

(*****************************************************************************)
(* The critical sections *)
(*****************************************************************************)

(* f () with so many critical sections around it. *)
let with_held_ (n : int) (f : unit -> 'a) : 'a =
  let before = Mem.held () in
  Mem.set_held n;
  let v = try f () with e -> Mem.set_held before; raise e in
  Mem.set_held before;
  v

(* [critical f]: f (), which no trap stops; [free f]: f (), which traps
 * may stop, called from a critical section (the loader's, which runs
 * the module it loaded). *)
let critical (f : unit -> 'a) : 'a = with_held_ (Mem.held () + 1) f
let free (f : unit -> 'a) : 'a = with_held_ 0 f

(*****************************************************************************)
(* The handler *)
(*****************************************************************************)

(* The machine's causes are 1 the timer, 2 a bad address, 3 the stack's
 * overflow, 4 a division by zero, 5 any other. Nothing is allocated
 * before the raise: the stack of the code interrupted may hold words that
 * the collector must not see. *)
let handler (cause : 'a) : unit =
  let c = Mem.addr cause in
  if Mem.held () > 0 then
    if c = 1 then begin
      ignore (timer 10_000);
      Mem.resume ()
    end else begin
      print_string "a fault in the kernel\n";
      exit 3
    end
  else
    match c with
    (* on again, for a command that catches it and goes on, but not
     * before the raise is done *)
    | 1 -> ignore (timer (!slice + 10_000)); raise Too_long
    | 2 -> raise Bad_address
    | 3 -> raise Stack_overflow
    | 4 -> raise Division_by_zero
    | _ -> raise Bad_instruction

(* The machine's traps given to the handler, by the system's last module
 * (Desktop, Console): before, a fault stops the machine, as it does the
 * programs that run without a kernel. *)
let start () : unit =
  Mem.set_held 0;
  ignore (Mem.floor (Mem.floor_of (Mem.running ())));
  Mem.set_handler handler
