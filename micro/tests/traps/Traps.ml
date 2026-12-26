(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The machine's traps, made exceptions by the kernel (Trap): a line for
 * each thing that must hold (traps.sh, traps.expected). The hard part is
 * that the timer's may come between any two instructions, so work() is
 * stopped after 1 instruction, then 2, and so on, each time run again
 * whole to see that nothing it stands on is broken.
 *)

let said (what : string) (ok : bool) : unit =
  print_string ((if ok then "ok    " else "FAIL  ") ^ what ^ "\n")

(* What f raised, "" for nothing. *)
let raised (f : unit -> unit) : string =
  try f (); "" with e -> exn_name e

let rec forever () : unit = forever ()
let rec deep (n : int) : int = 1 + deep (n + 1)

(* Strings, lists, a table, exceptions caught: some 6,000 instructions,
 * which allocate. *)
let work () : string =
  let h : (string, int) Hashtbl.t = Hashtbl.create 8 in
  for i = 0 to 9 do Hashtbl.replace h (string_of_int (i * 7919)) i done;
  let l = List.map (fun i -> i * i) [ 1; 2; 3; 4; 5 ] in
  let n = List.fold_left (fun a b -> a + b) 0 l in
  let missing = try Hashtbl.find h "none" with Not_found -> 1 in
  String.concat "," (List.map string_of_int (n :: missing :: l))
  ^ string_of_int (Hashtbl.find h "7919")

let good : string = work ()

(* work() stopped after n instructions: what it gave, or Too_long. *)
let stopped (n : int) : string =
  Trap.slice := n;
  try Trap.limited work with Trap.Too_long -> "stopped"

let every_place () : unit =
  let stops = ref 0 and n = ref 1 and wrong = ref 0 in
  while (match stopped !n with
         | "stopped" -> true
         | s -> if s <> good then incr wrong; false) do
    incr stops;
    if work () <> good then incr wrong;
    incr n
  done;
  said "work stopped after each number of instructions, then whole again"
    (!wrong = 0 && !stops > 1000)

(* Stopped at places farther and farther, over several collections. *)
let collections () : unit =
  let wrong = ref 0 and stops = ref 0 in
  for i = 1 to 400 do
    Trap.slice := 20_000 + (i * 37);
    (try Trap.limited (fun () -> while true do ignore (work ()) done)
     with Trap.Too_long -> incr stops);
    if work () <> good then incr wrong
  done;
  said "an endless allocation stopped 400 times" (!wrong = 0 && !stops = 400)

(* The ticks: the budget runs out over many of them, the work goes on
 * after each, wherever it came, and the budget is the same whatever
 * their length. *)
let ticks () : unit =
  let wrong = ref 0 and whole = !Trap.tick in
  Trap.slice := 0;
  for t = 1 to 400 do
    Trap.tick := 500 + t;
    if Trap.limited work <> good then incr wrong
  done;
  Trap.tick := 1000;
  Trap.slice := 50_000;
  let turns (tick : int) : int =
    Trap.tick := tick;
    let n = ref 0 in
    let e = raised (fun () -> Trap.limited (fun () ->
        while true do incr n done)) in
    if e <> "Trap.Too_long" then incr wrong;
    !n
  in
  let few = turns 50_000 and many = turns 1000 in
  (* (the handler's own instructions, at each tick, are not counted) *)
  if few < 1000 || abs (few - many) > few / 20 then incr wrong;
  Trap.tick := whole;
  said "work goes on after each tick, and the budget is the same" (!wrong = 0)

(* In a critical section the trap waits for its end, wherever it comes:
 * one entered is ended, and its command stopped after it. *)
let critical () : unit =
  let wrong = ref 0 and entered = ref 0 in
  for n = 1 to 600 do
    Trap.slice := n;
    let inside = ref false and ended = ref false in
    let e =
      raised (fun () ->
          Trap.limited (fun () ->
              Trap.critical (fun () ->
                  inside := true;
                  ignore (work ());
                  ended := true);
              forever ()))
    in
    if !inside then incr entered;
    if !inside <> !ended || e <> "Trap.Too_long" then incr wrong
  done;
  said "a critical section entered is ended, then its command stopped"
    (!wrong = 0 && !entered > 100)

let threads () : unit =
  Trap.slice := 50_000;
  let turns = ref 0 in
  Thread.spawn forever;
  Thread.spawn (fun () -> ignore (deep 0));
  Thread.spawn (fun () ->
      for _i = 1 to 20 do incr turns; ignore (work ()); Thread.yield () done);
  while Thread.count () > 1 do Thread.yield () done;
  said "an endless thread and a deep one end, the third does its 20 turns"
    (!turns = 20)

let () =
  Trap.start ();
  every_place ();
  collections ();
  ticks ();
  critical ();
  Trap.slice := 0;
  said "a stack filled"
    (raised (fun () -> ignore (deep 0)) = "Stack_overflow"
     && raised (fun () -> ignore (deep 0)) = "Stack_overflow");
  said "a bad address"
    (raised (fun () -> ignore (Mem.peek (-8))) = "Trap.Bad_address");
  Trap.slice := 1000;
  said "a limit in a limit"
    (raised (fun () ->
         Trap.limited (fun () ->
             ignore (raised (fun () -> Trap.limited forever));
             forever ()))
     = "Trap.Too_long");
  threads ();
  said "and the work is still right" (work () = good)
