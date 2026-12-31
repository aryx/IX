(*s: micro/debugger/Trace.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The calls of a function, as they happen: Trace.on "M.f" says in the
 * Log each call of f with its arguments, and what it returns, by their
 * types, an inner call indented; Trace.off "M.f" stops. Lisp's and
 * Smalltalk's trace, of any function of the modules loaded.
 *
 *     Trace.on "Calc.apply"
 *     Calc.view                   (keys pressed in the calculator)
 *     Calc.apply 7 Some '+' 5
 *     Calc.apply = 12
 *
 * In a module's pane, the right button's Trace does the same for the
 * function under the mouse, and stops it the second time.
 *
 * A call of a known function goes to its code, not through its global,
 * so the function cannot be wrapped: the machine stops at a breakpoint
 * there (machine.md), and Trap calls broken. At the function's entry,
 * the arguments are on the stack, above the return address; a second
 * breakpoint, at that address, sees the result on top of the stack
 * when the call returns.
 *
 *     sp + 8 + 4 i   argument i          at the entry
 *     sp + 4         the closure
 *     sp             the return address: a breakpoint, until it returns
 *
 * A tail call takes its caller's place, and returns for it, so a tail
 * recursion is said flat, its result once. A call left by an exception
 * never comes back: it is said as raised when another call is made at
 * its place on the stack or above it, or returns above it, and is taken
 * out without a word when a tail call takes its place.
 *
 * dropped:
 * t-IX has no such program, its programs being processes that a
 * debugger would reach through the kernel.
 *)

(*s: types [[Trace]] *)
type traced = {
  name : string;
  code : int;  (* where its calls go, the breakpoint *)
  arity : int;
  print : int -> int -> string;  (* argument i's word, i = arity the result *)
}

(* A call that has not returned yet. *)
type call = {
  who : traced;
  at : int;  (* the sp at its entry, its return address there *)
  back : int;  (* its return address, a breakpoint meanwhile *)
}
(*e: types [[Trace]] *)

(*s: function [[Trace.after]] *)
(* The sp once c has returned, its result on top, its arguments and
 * closure dropped but the deepest argument's word (Emit.return). *)
let after (c : call) : int = c.at + 4 + (4 * c.who.arity)
(*e: function [[Trace.after]] *)

(*s: variables [[Trace]] *)
let traced_ : traced list ref = ref []
let calls_ : call list ref = ref []  (* the innermost first *)
(*e: variables [[Trace]] *)

(*s: function [[Trace.say]] *)
(* A line in the Log, indented by the calls still open. *)
let say (s : string) : unit =
  Command.say (String.make (2 * List.length !calls_) ' ' ^ s)
(*e: function [[Trace.say]] *)

(*s: function [[Trace.release]] *)
(* The return addresses of the calls before that no call waits for now
 * are no longer breakpoints. *)
let release (before : call list) : unit =
  before |> List.iter (fun (c : call) ->
      if not (List.exists (fun (d : call) -> d.back = c.back) !calls_) then
        Mem.unbreak c.back)
(*e: function [[Trace.release]] *)

(*s: function [[Trace.forget]] *)
(* The innermost calls that are gone, left by an exception, said so. *)
let rec forget (gone : call -> bool) : unit =
  match !calls_ with
  | c :: rest when gone c ->
      calls_ := rest;
      say (c.who.name ^ " raised");
      forget gone
  | _ -> ()
(*e: function [[Trace.forget]] *)

(*s: function [[Trace.entered]] *)
(* A call of t, the stack at sp, made by the instruction at came: its
 * arguments said, its return address a breakpoint. A CALL came just
 * before the return address, and the calls at its place or deeper are
 * gone. A tail call's jump took its caller's place, and returns where it
 * does: the calls deeper are gone, and the one it replaces, said at the
 * same depth, is taken out without a word. *)
let entered (t : traced) (sp : int) (came : int) : unit =
  let back = Mem.peek sp in
  let last = sp + 4 + (4 * t.arity) in
  if back = came + 4 then forget (fun (c : call) -> c.at <= sp)
  else begin
    forget (fun (c : call) -> after c < last);
    match !calls_ with
    | c :: rest when after c = last -> calls_ := rest
    | _ -> ()
  end;
  let rec args (i : int) : string list =
    if i = t.arity then []
    else t.print i (Mem.peek (sp + 8 + (4 * i))) :: args (i + 1)
  in
  say (String.concat " " (t.name :: args 0));
  calls_ := { who = t; at = sp; back = back } :: !calls_;
  Mem.break back
(*e: function [[Trace.entered]] *)

(*s: function [[Trace.returned]] *)
(* A return to pc, the stack at sp: the calls deeper than it are gone,
 * and the one it returns for says the result, on top. *)
let returned (pc : int) (sp : int) : unit =
  let returns (c : call) : bool = c.back = pc && after c = sp in
  forget (fun (c : call) -> c.at < sp && not (returns c));
  let rec pop () : unit =
    match !calls_ with
    | c :: rest when returns c ->
        calls_ := rest;
        say (c.who.name ^ " = " ^ c.who.print c.who.arity (Mem.peek sp));
        pop ()
    | _ -> ()
  in
  pop ()
(*e: function [[Trace.returned]] *)

(*s: function [[Trace.broken]] *)
(* A breakpoint at pc, the stack at sp: a traced function's entry, or
 * the return of one of its calls. Mem.came is read first, before a
 * breakpoint passed in this critical section changes it. *)
let broken (pc : int) (sp : int) : unit =
  let came = Mem.came () and before = !calls_ in
  (match List.filter (fun (t : traced) -> t.code = pc) !traced_ with
   | t :: _ -> entered t sp came
   | [] -> returned pc sp);
  release before
(*e: function [[Trace.broken]] *)

(*s: functions [[Trace]] on and off *)
(* [on name]: the calls of the function name said, from now on. *)
let on (name : string) : unit =
  let code, arity, print = Command.trace name in
  let print i w = print i (Mem.obj w) in
  traced_ :=
    { name = name; code = code; arity = arity; print = print } :: !traced_;
  Trap.broken := broken;
  Mem.break code

(* [off name]: no longer. *)
let off (name : string) : unit =
  let gone = List.filter (fun (t : traced) -> t.name = name) !traced_ in
  traced_ := List.filter (fun (t : traced) -> t.name <> name) !traced_;
  List.iter (fun (t : traced) -> Mem.unbreak t.code) gone

(* [toggle name]: on when name is not traced, else off; whether it is
 * now (the IDE's menu, Desktop.trace). *)
let toggle (name : string) : bool =
  if List.exists (fun (t : traced) -> t.name = name) !traced_ then begin
    off name;
    false
  end
  else begin
    on name;
    true
  end
(*e: functions [[Trace]] on and off *)
(*e: micro/debugger/Trace.ml *)
