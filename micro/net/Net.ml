(*s: micro/net/Net.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The network's driver: u-IX's stack (Tcp), at the address 10.0.0.2,
 * over the machine's device 5 (micro/docs/machine.md), to the host's
 * end of the wire, 10.0.0.1. A kernel's module, as Disk, though it
 * lives beside the layers it drives: analyze.dl's rules let it reach
 * the device and the memory.
 *
 * u-IX has no interrupts, so a thread that waits for the network runs
 * it meanwhile: poll() waits a tenth of a second at most for a packet
 * and hands it to the stack, or, when none came, gives the stack a
 * tick of its clock (what was not acknowledged is sent again); the
 * other threads run during the wait (Thread.wait). dial, read, address
 * and ping all poll until they have their answer: a command that uses
 * the network blocks its thread, and nobody answers a packet while no
 * thread waits for one. Two threads that ask a name at once may take
 * each other's answer: the other's query, sent again a second later,
 * gets its own.
 *
 * A name's address is asked of the host's end by DNS (Dns), in a
 * datagram to 10.0.0.1's port 53, from port 1053; the host asks its own
 * resolver.
 *
 * dropped:
 * Against t-IX's driver (KNetwork's side in tiny-kernel): listen, so
 * u-IX only dials, and serves nothing; dial's descriptor of messages, a
 * connection here being Tcp's value, handed to the command that dialed;
 * and the stack run by the kernel's timer, here only while a thread
 * polls.
 *)

(*****************************************************************************)
(* The device *)
(*****************************************************************************)

(*s: constants [[Net]] addresses *)
let me : string = Ip.address "10.0.0.2"
let host : string = Ip.address "10.0.0.1"
(*e: constants [[Net]] addresses *)

(*s: constant [[Net.buffer_]] *)
let buffer_ : bytes = Bytes.make 2048 '\000'
(*e: constant [[Net.buffer_]] *)

(*s: constant [[Net.stack_]] *)
(* The packet's address is a string's, which holds since a device's call
 * does not allocate (as Disk's). *)
let stack_ : Tcp.stack =
  Tcp.create me (fun (p : string) ->
      ignore (io_ 5 0 (Mem.addr p + 4) (String.length p)))
(*e: constant [[Net.stack_]] *)

(*s: function [[Net.poll]] *)
let poll (_ : Cap.net) : unit =
  let n = ref 0 in
  if Thread.wait
       (fun (t : int) -> n := io_ 5 1 (Mem.addr buffer_ + 4) t; !n > 0) 100
  then Tcp.receive stack_ (String.sub (Bytes.to_string buffer_) 0 !n)
  else Tcp.ticks stack_
(*e: function [[Net.poll]] *)

(*****************************************************************************)
(* Connections *)
(*****************************************************************************)

(*s: function [[Net.dial]] *)
(* [dial n addr port]: a connection to the address (its 4 bytes) and
 * port, opened; Failure when the other end refuses or never answers. *)
let dial (n : Cap.net) (addr : string) (port : int) : Tcp.conn =
  let c = Tcp.connect stack_ addr port in
  while c.state <> Tcp.Open && not c.failed do poll n done;
  if c.failed then
    failwith ("cannot reach " ^ Ip.dotted addr ^ ":" ^ string_of_int port);
  c
(*e: function [[Net.dial]] *)

(*s: function [[Net.until_]] *)
(* [until_ n k f]: f () once it is true, or after k polls. *)
let until_ (n : Cap.net) (k : int) (f : unit -> bool) : bool =
  let tries = ref 0 in
  while not (f ()) && !tries < k do incr tries; poll n done;
  f ()
(*e: function [[Net.until_]] *)

(*s: function [[Net.read]] *)
(* [read n c]: what comes next on c, "" at its end; Failure after a
 * minute with nothing. *)
let read (n : Cap.net) (c : Tcp.conn) : string =
  if not (until_ n 600 (fun () -> c.inbox <> "" || Tcp.at_end c)) then
    failwith "no answer for a minute";
  Tcp.read c
(*e: function [[Net.read]] *)

(*****************************************************************************)
(* Names and echoes *)
(*****************************************************************************)

(*s: constant [[Net.queries_]] *)
let queries_ : int ref = ref 0
(*e: constant [[Net.queries_]] *)

(*s: function [[Net.address]] *)
(* [address n name]: a dotted address's own bytes, or a name's address:
 * a query sent again each second, three times. *)
let address (n : Cap.net) (name : string) : string =
  try Ip.address name with Failure _ ->
    incr queries_;
    let id = !queries_ land 0xffff in
    let q = Udp.make me host 1053 53 (Dns.query id name) in
    let r = ref None and tries = ref 0 in
    while !r = None && !tries < 30 do
      if !tries mod 10 = 0 then stack_.send q;
      incr tries;
      poll n;
      Udp.take stack_ 1053 |> List.iter (fun (g : Udp.datagram) ->
        if !r = None && g.src = host && g.sport = 53 then
          r := Dns.answer id g.data
      )
    done;
    match !r with
    | None -> failwith ("no answer for " ^ name)
    | Some "" -> failwith ("no address for " ^ name)
    | Some a -> a
(*e: function [[Net.address]] *)

(*s: constant [[Net.pings_]] *)
let pings_ : int ref = ref 0
(*e: constant [[Net.pings_]] *)

(*s: function [[Net.ping]] *)
(* [ping n addr]: whether the address answers an echo within a second. *)
let ping (n : Cap.net) (addr : string) : bool =
  incr pings_;
  let seq = !pings_ in
  Tcp.ping stack_ addr 1 seq;
  until_ n 10 (fun () -> List.mem (1, seq) stack_.echoes)
(*e: function [[Net.ping]] *)
(*e: micro/net/Net.ml *)
