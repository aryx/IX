(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The laws of Thread (micro/kernel/Thread.ml), a line each: threads
 * taking turns; lists built by three threads at once, the collector
 * running while two of them sleep with theirs on their stacks; each
 * thread's exception caught by its own handler, though the others
 * entered theirs in between; an exception no handler of a thread
 * catches, which ends that thread alone; slots used again; the
 * threads' limit; channels (Chan): values in order, a send that waits
 * until its value is received, a wait no thread can end; a device's
 * wait, the others running meanwhile. Run by micro-machine alone (tests/threads.sh): OCaml
 * has no Mem.switch.
 *)

let said : string ref = ref ""

let law (what : string) (ok : bool) : unit =
  print_string ((if ok then "ok   " else "FAIL ") ^ what ^ "\n")

(* Until every thread but the first has ended. *)
let rec drain () : unit =
  if Thread.count () > 1 then begin
    Thread.yield ();
    drain ()
  end

let turns () : unit =
  said := "";
  let letters (c : string) (n : int) : unit -> unit =
    fun () ->
      for k = 1 to n do
        said := !said ^ c;
        Thread.yield ()
      done in
  Thread.spawn (letters "a" 3);
  Thread.spawn (letters "b" 2);
  for k = 1 to 3 do
    said := !said ^ "m";
    Thread.yield ()
  done;
  drain ();
  law ("in turn: " ^ !said) (!said = "mabmabma");
  law "the threads ended" (Thread.count () = 1)

(* A list of n ints built by consing, a yield every 500, its sum
 * checked at the end: the list lives on the thread's stack while it
 * sleeps. The first thread, at each of its turns, allocates more than
 * the heap's two halves (strings of 400 KB): two collections at least
 * while each builder sleeps, so a list the collector did not copy
 * would be written over before its thread wakes. *)
let sums : int list ref = ref []

let builder (n : int) : unit -> unit =
  fun () ->
    let rec build (i : int) (acc : int list) : int list =
      if i = 0 then acc
      else begin
        if i mod 500 = 0 then Thread.yield ();
        build (i - 1) (i :: acc)
      end in
    sums := List.fold_left ( + ) 0 (build n []) :: !sums

let rec churn () : unit =
  if Thread.count () > 1 then begin
    for k = 1 to 8 do ignore (String.make 400000 (Char.chr (65 + k))) done;
    Thread.yield ();
    churn ()
  end

let garbage () : unit =
  sums := [];
  Thread.spawn (builder 6000);
  Thread.spawn (builder 4000);
  Thread.spawn (builder 2000);
  churn ();
  law "three lists built at once, the collector between: their sums"
    (List.sort compare !sums = [ 2001000; 8002000; 18003000 ])

exception Mine of string

let catcher (name : string) : unit -> unit =
  fun () ->
    try
      Thread.yield ();
      Thread.yield ();
      raise (Mine name)
    with Mine n -> said := !said ^ (name ^ "=" ^ n ^ " ")

let exceptions () : unit =
  said := "";
  Thread.spawn (catcher "x");
  Thread.spawn (catcher "y");
  (try
     Thread.yield ();
     raise (Mine "main")
   with Mine n -> said := !said ^ ("m=" ^ n ^ " "));
  drain ();
  law ("each its own handler: " ^ !said)
    (!said = "m=main x=x y=y ");
  said := "";
  Thread.spawn (fun () -> Thread.yield (); raise Not_found);
  Thread.spawn (fun () -> Thread.yield (); Thread.yield (); said := !said ^ "after");
  drain ();
  law "an exception uncaught ends its thread, the others go on"
    (!said = "after")

let slots () : unit =
  let n = ref 0 in
  for k = 1 to 40 do
    Thread.spawn (fun () -> incr n);
    drain ()
  done;
  law "40 threads in turn, their slots used again" (!n = 40);
  for k = 1 to 15 do Thread.spawn (fun () -> incr n) done;
  law "the limit: 15 threads and the first"
    (Thread.count () = 16
     && (try Thread.spawn (fun () -> ()); false with Failure _ -> true));
  drain ();
  law "and their functions ran" (!n = 55)

let channels () : unit =
  let c : int Chan.t = Chan.create () in
  said := "";
  Thread.spawn (fun () ->
      for k = 1 to 3 do
        Chan.send c k;
        said := !said ^ "s" ^ string_of_int k
      done);
  for k = 1 to 3 do said := !said ^ "r" ^ string_of_int (Chan.recv c) done;
  drain ();
  law ("in order, each send done once received: " ^ !said)
    (!said = "r1s1r2s2r3s3");
  let replies : string Chan.t = Chan.create () in
  let squares (n : int) : unit -> unit =
    fun () -> Chan.send replies (string_of_int (n * n)) in
  Thread.spawn (squares 3);
  Thread.spawn (squares 4);
  let a = Chan.recv replies in
  let b = Chan.recv replies in
  law ("two senders, one receiver: " ^ a ^ " " ^ b) (a ^ b = "916");
  law "a receive no thread can answer fails"
    (try ignore (Chan.recv c); false with Failure _ -> true)

let waits () : unit =
  let polls = ref [] and turns = ref 0 and stop = ref false in
  Thread.spawn (fun () ->
      while not !stop do incr turns; Thread.yield () done);
  let got = Thread.wait (fun (t : int) -> polls := t :: !polls; false) 100 in
  stop := true;
  drain ();
  law "a wait of 100 ms beside a thread: ten polls of 10, the thread between"
    ((not got) && !polls = [ 10; 10; 10; 10; 10; 10; 10; 10; 10; 10 ]
     && !turns = 9);
  polls := [];
  let got = Thread.wait (fun (t : int) -> polls := t :: !polls; t = 30) 30 in
  law "alone: one poll of the whole time" (got && !polls = [ 30 ])

let () =
  turns ();
  garbage ();
  exceptions ();
  slots ();
  channels ();
  waits ()
