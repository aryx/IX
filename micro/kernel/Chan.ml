(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Channels between threads (Thread), as Plan 9's libthread and
 * Newsqueak have them, unbuffered: send waits until a thread has
 * received the value, recv until one is sent. A wait is a loop of
 * yields: the threads that can go on, go on meanwhile.
 *
 *     sender                 the channel             receiver
 *     send c v:  v put  -->  | v |  -->  recv c: v taken, received + 1
 *       its number n          sent n
 *       waits until received >= n, then returns
 *
 * A wait with no other thread could never end: it fails instead, as a
 * deadlock (Plan 9's threads would hang).
 *
 * dropped:
 * Against libthread's: alt (several channels at once), buffered
 * channels, nbsend and nbrecv; and a waiting thread off the run queue,
 * where here it yields until its value comes.
 *)

type 'a t = {
  mutable item : 'a option;  (* sent, not received yet *)
  mutable sent : int;
  mutable received : int;
}

let create () : 'a t = { item = None; sent = 0; received = 0 }

let wait_ () : unit =
  if Thread.count () = 1 then failwith "a channel waits for no thread";
  Thread.yield ()

(* v to a thread that receives it, once it has. *)
let send (c : 'a t) (v : 'a) : unit =
  let rec free () : unit =
    match c.item with
    | Some _ -> wait_ (); free ()
    | None -> ()
  in
  free ();
  c.item <- Some v;
  c.sent <- c.sent + 1;
  let n = c.sent in
  while c.received < n do wait_ () done

(* The next value a thread sends. *)
let rec recv (c : 'a t) : 'a =
  match c.item with
  | Some v ->
      c.item <- None;
      c.received <- c.received + 1;
      v
  | None -> wait_ (); recv c
