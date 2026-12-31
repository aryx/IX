(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The laws of micro/kernel/net/ (Ip, Tcp, Udp, Dns), with no machine and no
 * host: two stacks over a wire in memory, which loses packets as a
 * seeded generator says; a DNS query, and an answer written as a
 * resolver writes it. A u-ML program, run by OCaml and by
 * micro-machine (micro/tests/net.sh): only the machine's ints have 30
 * bits, as TCP's numbers of 32 need checking against. Prints a line
 * per law, then the packets of a ping, of a conversation with nothing
 * lost and of the DNS exchange, a line "packet <hex>" each, for
 * tcpdump.
 *)

let law (what : string) (ok : bool) : unit =
  print_string ((if ok then "ok   " else "FAIL ") ^ what ^ "\n")

let hex (s : string) : string =
  let digits = "0123456789abcdef" in
  String.init (2 * String.length s) (fun i ->
      let c = Char.code (String.get s (i / 2)) in
      String.get digits (if i mod 2 = 0 then c lsr 4 else c land 15))

let capture : string list ref = ref []

(*****************************************************************************)
(* Ip *)
(*****************************************************************************)

let ip_laws () : unit =
  let a = Ip.address "10.0.0.2" in
  law "an address read and written back" (Ip.dotted a = "10.0.0.2");
  law "a wrong address refused"
    (try ignore (Ip.address "10.0.0.256"); false with Failure _ -> true);
  (* RFC 1071's example: 00 01 f2 03 f4 f5 f6 f7 adds up to ddf2 *)
  let s = "\000\001\242\003\244\245\246\247" in
  law "RFC 1071's sum" (Ip.sum 0 s 0 8 = 0xddf2 && Ip.checksum 0 s 0 8 = 0x220d);
  let p = Ip.make a (Ip.address "10.0.0.1") 6 "hello" in
  law "a packet made and read back"
    (match Ip.read p with
     | Some q -> q.data = "hello" && q.proto = 6 && Ip.dotted q.dst = "10.0.0.1"
     | None -> false);
  let damaged = Ip.set16 p 8 0x4106 in
  law "a damaged packet refused" (Ip.read damaged = None);
  law "a cut packet refused" (Ip.read (String.sub p 0 22) = None)

(*****************************************************************************)
(* Tcp's numbers *)
(*****************************************************************************)

let number_laws () : unit =
  let base = (0xffff, 0xff00) in
  law "32 bits: past 0xffff, then past 2^32"
    (Tcp.add32 base 0x100 = (0, 0) && Tcp.add32 base 0x1ff = (0, 0xff)
     && Tcp.add32 (0x1234, 0x5678) 0x10000 = (0x1235, 0x5678));
  law "32 bits: the difference, ahead and behind"
    (Tcp.diff32 (Tcp.add32 base 70000) base = 70000
     && Tcp.diff32 base (Tcp.add32 base 5) = -5
     && Tcp.diff32 (0x8000, 0) (0, 0) < -70000)

(*****************************************************************************)
(* Two stacks and a wire *)
(*****************************************************************************)

let seed : int ref = ref 1

(* ZX81's generator: its products stay under 2^23, so OCaml and the
 * machine draw the same numbers. *)
let lost (percent : int) : bool =
  seed := ((!seed * 75) + 74) mod 65537;
  !seed mod 100 < percent

type wire = {
  mutable queue : (int * string) list;  (* to a (0) or b (1) *)
  mutable count : int;
}

let wire_send (w : wire) (loss : int) (keep : bool) (to_ : int) (p : string)
    : unit =
  w.count <- w.count + 1;
  if keep then capture := p :: !capture;
  if not (lost loss) then w.queue <- w.queue @ [ (to_, p) ]

(* Delivers what is on the wire; what that sends waits for the next. *)
let deliver (w : wire) (a : Tcp.stack) (b : Tcp.stack) : unit =
  let q = w.queue in
  w.queue <- [];
  List.iter
    (fun (x : int * string) ->
      Tcp.receive (if fst x = 0 then a else b) (snd x))
    q

let page (n : int) : string = String.init n (fun i -> Char.chr (65 + (i mod 26)))

(* a asks b, at any address (b is the host's end), for n bytes, as
 * HTTP/1.0 would: a writes its request, b reads it, writes the page
 * and closes; a reads to the end and closes. (what a read, a's and b's
 * connections, the steps taken). *)
let conversation (loss : int) (s : int) (n : int) (keep : bool) (port : int)
    : string * Tcp.conn * Tcp.conn option * int =
  seed := s;
  let w = { queue = []; count = 0 } in
  let a = Tcp.create (Ip.address "10.0.0.2") (fun p -> wire_send w loss keep 1 p) in
  let b = Tcp.create "" (fun p -> wire_send w loss keep 0 p) in
  Tcp.listen b (-1);
  let c = Tcp.connect a (Ip.address "93.184.216.34") port in
  let request = "GET / HTTP/1.0\r\n\r\n" in
  Tcp.write c request;
  let got = Buffer.create n and asked = Buffer.create 32 in
  let server : Tcp.conn option ref = ref None in
  let step = ref 0 in
  while !step < 4000 && not (Tcp.at_end c && w.queue = []) do
    incr step;
    deliver w a b;
    (match Tcp.accept b with Some d -> server := Some d | None -> ());
    (match !server with
     | Some d ->
         Buffer.add_string asked (Tcp.read d);
         if Buffer.length asked = String.length request && not d.closing then begin
           Tcp.write d (page n);
           Tcp.close d
         end
     | None -> ());
    Buffer.add_string got (Tcp.read c);
    if Tcp.at_end c && not c.closing then Tcp.close c;
    Tcp.ticks a;
    Tcp.ticks b
  done;
  (Buffer.contents got, c, !server, !step)

let tcp_laws () : unit =
  let w = { queue = []; count = 0 } in
  let a = Tcp.create (Ip.address "10.0.0.2") (fun p -> wire_send w 0 true 1 p) in
  let b = Tcp.create "" (fun p -> wire_send w 0 true 0 p) in
  Tcp.ping a (Ip.address "10.0.0.1") 7 1;
  deliver w a b;
  deliver w a b;
  law "a ping answered by the other end" (a.echoes = [ (7, 1) ]);
  let r = conversation 0 1 3000 true 80 in
  let text, c, d, steps = r in
  law ("nothing lost: 3000 bytes, both ends closed, in "
       ^ string_of_int steps ^ " steps")
    (text = page 3000 && c.state = Tcp.Closed && not c.failed
     && (match d with Some d -> d.state = Tcp.Closed | None -> false));
  List.iter
    (fun (loss : int) ->
      let good = ref 0 in
      List.iter
        (fun (s : int) ->
          let r = conversation loss s 20000 false 80 in
          let text, c, _, _ = r in
          if text = page 20000 && not c.failed then incr good)
        [ 1; 2; 3; 4; 5 ];
      law (string_of_int loss ^ " lost in 100: 20000 bytes in order, by "
           ^ string_of_int !good ^ " seeds of 5")
        (!good = 5))
    [ 2; 10; 30 ];
  (* 60 lost in 100: every byte or a failure, never a wrong byte *)
  let r = conversation 60 9 20000 false 80 in
  let text, c, _, _ = r in
  law "60 lost in 100: the bytes right, or the connection failed"
    (text = page 20000 || (c.failed && text = String.sub (page 20000) 0 (String.length text)));
  let w = { queue = []; count = 0 } in
  let a = Tcp.create (Ip.address "10.0.0.2") (fun p -> wire_send w 0 false 1 p) in
  let b = Tcp.create "" (fun p -> wire_send w 0 false 0 p) in
  let c = Tcp.connect a (Ip.address "10.0.0.1") 79 in
  deliver w a b;
  deliver w a b;
  law "a port nobody listens on: a reset" (c.failed && Tcp.at_end c);
  let w = { queue = []; count = 0 } in
  let a = Tcp.create (Ip.address "10.0.0.2") (fun p -> wire_send w 100 false 1 p) in
  let c = Tcp.connect a (Ip.address "10.0.0.1") 80 in
  let steps = ref 0 in
  while not c.failed && !steps < 10000 do
    incr steps;
    Tcp.ticks a
  done;
  law ("nobody there: given up after " ^ string_of_int !steps ^ " ticks, "
       ^ string_of_int w.count ^ " SYNs")
    (c.failed && w.count = 9)

(*****************************************************************************)
(* Udp and Dns *)
(*****************************************************************************)

(* An answer as a resolver gives it for en.wikipedia.org: an alias (a
 * CNAME, dyna.wikimedia.org) and then its address, whose name points
 * to the alias's (offset 46). *)
let wikipedia (id : int) : string =
  let b = Buffer.create 100 in
  let name (labels : string list) : unit =
    List.iter
      (fun (l : string) ->
        Buffer.add_char b (Char.chr (String.length l));
        Buffer.add_string b l)
      labels;
    Buffer.add_char b '\000' in
  List.iter (fun (v : int) -> Ip.add16 b v) [ id; 0x8180; 1; 2; 0; 0 ];
  name [ "en"; "wikipedia"; "org" ];
  List.iter (fun (v : int) -> Ip.add16 b v) [ 1; 1; 0xc00c; 5; 1; 0; 300; 20 ];
  name [ "dyna"; "wikimedia"; "org" ];
  List.iter (fun (v : int) -> Ip.add16 b v) [ 0xc02e; 1; 1; 0; 300; 4 ];
  Buffer.add_string b (Ip.address "198.35.26.96");
  Buffer.contents b

let udp_laws () : unit =
  let a = Ip.address "10.0.0.2" and h = Ip.address "10.0.0.1" in
  let q = Dns.query 7 "en.wikipedia.org" in
  let p = Udp.make a h 1053 53 q in
  let r = Udp.make h a 53 1053 (wikipedia 7) in
  capture := r :: p :: !capture;
  let st = Tcp.create a (fun (_ : string) -> ()) in
  Tcp.receive st r;
  Tcp.receive st (Ip.set16 r 26 0);
  Tcp.receive st (Ip.set16 r 30 0x1234);
  let got = Udp.take st 1053 in
  law "a datagram made and read back; one without a checksum taken, a damaged one not"
    (List.length got = 2 && st.datagrams = []
     && List.for_all (fun (g : Udp.datagram) -> g.sport = 53 && g.data = wikipedia 7) got);
  law "a query: its name's labels, type A"
    (String.sub q 12 (String.length q - 12) = "\002en\009wikipedia\003org\000\000\001\000\001");
  law "an answer: the alias skipped, the address read"
    (Dns.answer 7 (wikipedia 7) = Some (Ip.address "198.35.26.96"));
  law "another query's answer, a cut one, no such name"
    (Dns.answer 8 (wikipedia 7) = None
     && Dns.answer 7 (String.sub (wikipedia 7) 0 60) = Some ""
     && Dns.answer 7 (Ip.set16 (Ip.set16 (wikipedia 7) 2 0x8183) 6 0) = Some "")

let () =
  ip_laws ();
  number_laws ();
  tcp_laws ();
  udp_laws ();
  List.iter (fun (p : string) -> print_string ("packet " ^ hex p ^ "\n"))
    (List.rev !capture)
