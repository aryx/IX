(*s: micro/kernel/net/Tcp.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * TCP (RFC 793, 9293), small: a stream of bytes each way, each byte
 * arriving once and in order, over a wire that loses packets. And the
 * stack around it: the connections of an address, the packets that
 * come in handed to theirs, ping's echo answered, UDP's datagrams kept
 * for their reader (Udp, which has no state of its own). The host's end of
 * the wire is this same file (micro/docs/plans/plan_micro_ix.md, "The
 * network"), which listens on every address and port.
 *
 * A segment, after IP's header:
 *
 *     0                   1                   2                   3
 *     0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |          Source Port          |       Destination Port        |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |                        Sequence Number                        |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |                    Acknowledgment Number                      |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |  Data |           |U|A|P|R|S|F|                               |
 *    | Offset| Reserved  |R|C|S|S|Y|I|            Window             |
 *    |       |           |G|K|H|T|N|N|                               |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |           Checksum            |         Urgent Pointer        |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |  2 (MSS)  |  4  |   Maximum Segment Size (in a SYN only)      |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |                             data                              |
 *
 * The checksum covers the segment and a pseudo-header: IP's two
 * addresses, the protocol (6) and the segment's length.
 *
 * A connection, as this file runs it:
 *
 *     connect                                   listen (or every port)
 *     Syn_sent    --- SYN, seq 0 ------------->  Syn_received
 *                 <-- SYN ACK, seq 0, ack 1 ---
 *     Open        --- ACK 1 ------------------>  Open
 *                 --- data, seq 1.. --------->
 *                 <-- ACK -------------------
 *     close       --- FIN --------------------->  (read: the end)
 *                 <-- ACK, then FIN, when its program closes too
 *     Closed      --- ACK --------------------->  Closed
 *
 * The numbers above are relative: the sequence numbers are kept as
 * offsets from the first one (the ISS), as Wireshark shows them,
 * because they are 32 bits and u-ML's int has 30. Only a header's
 * reading and writing add the first number back, in halves of 16 bits
 * (add32, diff32). A connection carries up to 256 MiB each way.
 *
 * The sender keeps what was written and not yet acknowledged
 * (pending), sends up to the peer's window, four segments at most, and
 * when no ack comes for some ticks of the loop's clock, goes back to
 * the oldest byte not acknowledged and sends everything again from
 * there (go-back-n), waiting twice as long each time, giving up after
 * 8 tries. The receiver takes only the segment that comes next in
 * order, and acknowledges every segment: one that comes early is
 * dropped, to come again (uIP's way: no list of segments to put back
 * in order). A window that is shut is probed by one byte, sent again
 * by the same timer.
 *
 * dropped:
 * Against t-IX's KNetwork, whose IL is Plan 9's protocol of messages:
 * nothing of IL, TCP being what the Internet speaks. Against a real
 * TCP: TIME_WAIT (a lost last ack makes the peer's FIN answered by a
 * reset, after every byte has arrived), the measure of the round trip
 * (a fixed first timeout instead), congestion control (the window of
 * four segments is the only limit), options but the MSS, urgent data,
 * a SYN with data.
 *)

(*s: constants [[Tcp]] flags and sizes *)
let fin : int = 1
let syn : int = 2
let rst : int = 4
let psh : int = 8
let ack : int = 16

let mss : int = 1400  (* mine: a segment fits in a packet of 1,440 *)
let capacity : int = 16384  (* the bytes received a reader may leave unread *)
let rto0 : int = 3  (* ticks before the first time a segment is sent again *)
(*e: constants [[Tcp]] flags and sizes *)

(*s: type [[Tcp.state]] *)
type state = Syn_sent | Syn_received | Open | Closed
(*e: type [[Tcp.state]] *)

(*s: type [[Tcp.conn]] *)
type conn = {
  me : Ip.addr;
  mport : int;
  peer : Ip.addr;
  pport : int;
  out : string -> unit;  (* a packet to the wire *)
  mutable state : state;
  (*s: [[Tcp.conn]] first numbers fields *)
  iss : int * int;  (* my first sequence number, its two halves *)
  mutable irs : int * int;  (* the peer's *)
  (*e: [[Tcp.conn]] first numbers fields *)
  (*s: [[Tcp.conn]] sending fields *)
  (* what I send, relative to iss: SYN is 0, the data from 1 *)
  mutable una : int;  (* the first not acknowledged *)
  mutable nxt : int;  (* the next to send *)
  mutable high : int;  (* the next after all ever sent: an ack goes up to it *)
  mutable pending : string;  (* the data from max una 1, not acknowledged *)
  mutable total : int;  (* the bytes written *)
  (*e: [[Tcp.conn]] sending fields *)
  (*s: [[Tcp.conn]] receiving fields *)
  (* what I receive, relative to irs *)
  mutable rcv : int;  (* the next expected *)
  mutable inbox : string;  (* received, not read yet *)
  mutable ack_now : bool;  (* an ack is due *)
  (*e: [[Tcp.conn]] receiving fields *)
  (*s: [[Tcp.conn]] peer's limits fields *)
  mutable wnd : int;  (* the peer's window *)
  mutable pmss : int;  (* the peer's MSS *)
  (*e: [[Tcp.conn]] peer's limits fields *)
  (*s: [[Tcp.conn]] end fields *)
  mutable closing : bool;  (* close was called: a FIN after the data *)
  mutable got_fin : bool;  (* the peer's *)
  mutable failed : bool;  (* a reset, or no answer *)
  (*e: [[Tcp.conn]] end fields *)
  (*s: [[Tcp.conn]] timer fields *)
  mutable idle : int;  (* the ticks without an ack of what was sent *)
  mutable rto : int;  (* how many before it is sent again *)
  mutable tries : int;  (* the times that it was *)
  (*e: [[Tcp.conn]] timer fields *)
}
(*e: type [[Tcp.conn]] *)

(*s: type [[Tcp.seg]] *)
(* A segment, as it came. *)
type seg = {
  flags : int;
  seq : int * int;
  ackn : int * int;
  swnd : int;
  sdata : string;
  smss : int;
}
(*e: type [[Tcp.seg]] *)

(*s: type [[Tcp.stack]] *)
type stack = {
  addr : Ip.addr;  (* "": every address is mine (the host's end) *)
  send : string -> unit;
  mutable conns : conn list;
  mutable serial : int;  (* for a port and an ISS of one's own *)
  (*s: [[Tcp.stack]] server fields *)
  mutable fresh : conn list;  (* opened by peers, not accepted yet *)
  mutable ports : int list;  (* where it listens; -1: every port *)
  (*e: [[Tcp.stack]] server fields *)
  (*s: [[Tcp.stack]] other protocols fields *)
  mutable echoes : (int * int) list;  (* the echoes' replies heard *)
  mutable datagrams : Ip.packet list;  (* UDP's for Udp.take, oldest first *)
  (*e: [[Tcp.stack]] other protocols fields *)
}
(*e: type [[Tcp.stack]] *)

(*****************************************************************************)
(* Numbers of 32 bits as two halves *)
(*****************************************************************************)

(*s: function [[Tcp.add32]] *)
let add32 (base : int * int) (rel : int) : int * int =
  let lo = snd base + (rel land 0xffff) in
  ((fst base + (rel lsr 16) + (lo lsr 16)) land 0xffff, lo land 0xffff)
(*e: function [[Tcp.add32]] *)

(*s: function [[Tcp.diff32]] *)
(* [diff32 n base]: n - base, when it is near (within 2^28); else a
 * number lower than any: a segment of no use. *)
let diff32 (n : int * int) (base : int * int) : int =
  let dl = snd n - snd base in
  let dh = (fst n - fst base - (if dl < 0 then 1 else 0)) land 0xffff in
  let dl = dl land 0xffff in
  if dh < 0x1000 then (dh * 65536) + dl
  else if dh >= 0xf000 then ((dh - 0x10000) * 65536) + dl
  else -0x10000001
(*e: function [[Tcp.diff32]] *)

(*****************************************************************************)
(* Segments *)
(*****************************************************************************)

(*s: function [[Tcp.window]] *)
let window (c : conn) : int = max 0 (capacity - String.length c.inbox)
(*e: function [[Tcp.window]] *)

(*s: function [[Tcp.segment]] *)
(* [segment c flags seq data]: the packet of a segment of c's: its
 * flags, its sequence number (relative) and its data. Every segment
 * but the first SYN acks. *)
let segment (c : conn) (flags : int) (seq : int) (data : string) : string =
  let flags = if c.state = Syn_sent then flags else flags lor ack in
  let s = add32 c.iss seq and a = add32 c.irs c.rcv in
  (* a SYN says the most it takes, an option of a word more *)
  let opts = if flags land syn <> 0 then [ 0x0204; mss ] else [] in
  let t =
    Ip.words
      ([ c.mport; c.pport; fst s; snd s; fst a; snd a;
         (if opts = [] then 0x5000 else 0x6000) lor flags; window c; 0; 0 ]
       @ opts)
      data
  in
  Ip.make c.me c.peer Ip.tcp
    (Ip.seal (Ip.pseudo Ip.tcp c.me c.peer (String.length t)) t 16)
(*e: function [[Tcp.segment]] *)

(*s: function [[Tcp.put]] *)
(* [put c flags seq data]: the segment sent, the next to send after it;
 * it acks what came, so no ack is due any more. *)
let put (c : conn) (flags : int) (seq : int) (data : string) : unit =
  c.out (segment c flags seq data);
  let n =
    String.length data + (if flags land (syn lor fin) <> 0 then 1 else 0) in
  c.nxt <- seq + n;
  c.ack_now <- false;
  (*s: [[Tcp.put()]] start the timer *)
  if seq + n > c.high then c.idle <- 0;
  (*e: [[Tcp.put()]] start the timer *)
  c.high <- max c.high (seq + n)
(*e: function [[Tcp.put]] *)

(*s: function [[Tcp.output]] *)
(* [output c]: what c has to send: its SYN, its data up to the window,
 * its FIN, or at least an ack when one is due. *)
let output (c : conn) : unit =
  (match c.state with
   | Syn_sent | Syn_received when c.nxt = 0 -> put c syn 0 ""
   | Open ->
       let limit = c.una + max 1 (min c.wnd (4 * c.pmss)) in
       while c.nxt <= c.total && c.nxt < limit do
         let n = min (min c.pmss (c.total + 1 - c.nxt)) (limit - c.nxt) in
         put c psh c.nxt (String.sub c.pending (c.nxt - max c.una 1) n)
       done;
       (*s: [[Tcp.output()]] the end *)
       if c.closing && c.nxt = c.total + 1 then put c fin c.nxt "";
       if c.got_fin && c.closing && c.una = c.total + 2 then c.state <- Closed;
       (*e: [[Tcp.output()]] the end *)
       if c.ack_now then put c 0 c.nxt ""
   | _ -> ());
  c.ack_now <- false
(*e: function [[Tcp.output]] *)

(*****************************************************************************)
(* A segment that came *)
(*****************************************************************************)

(*s: function [[Tcp.fail]] *)
let fail (c : conn) : unit =
  c.state <- Closed;
  c.failed <- true
(*e: function [[Tcp.fail]] *)

(*s: function [[Tcp.established]] *)
(* [established c s]: what s acknowledges, and its data, on c open. *)
let established (c : conn) (s : seg) : unit =
  let a = diff32 s.ackn c.iss in
  if s.flags land ack <> 0 && a > c.una && a <= c.high then begin
    let drop = min a (c.total + 1) - max c.una 1 in
    if drop > 0 then
      c.pending <- String.sub c.pending drop (String.length c.pending - drop);
    c.una <- a;
    c.nxt <- max c.nxt a;
    (*s: [[Tcp.established()]] reset the timer *)
    c.idle <- 0;
    c.tries <- 0;
    c.rto <- rto0
    (*e: [[Tcp.established()]] reset the timer *)
  end;
  if s.flags land ack <> 0 then c.wnd <- s.swnd;
  let n = String.length s.sdata in
  if n > 0 || s.flags land (syn lor fin) <> 0 then begin
    let next =
      diff32 s.seq c.irs = c.rcv && String.length c.inbox + n <= capacity
    in
    (*s: [[Tcp.established()]] nothing after the end *)
    let next = next && not c.got_fin in
    (*e: [[Tcp.established()]] nothing after the end *)
    if next then begin
      c.inbox <- c.inbox ^ s.sdata;
      c.rcv <- c.rcv + n;
      (*s: [[Tcp.established()]] the end *)
      if s.flags land fin <> 0 then begin
        c.got_fin <- true;
        c.rcv <- c.rcv + 1
      end
      (*e: [[Tcp.established()]] the end *)
    end;
    c.ack_now <- true
  end
(*e: function [[Tcp.established]] *)

(*s: function [[Tcp.input]] *)
(* [input c s]: the segment s, come for c. *)
let input (c : conn) (s : seg) : unit =
  let acks_syn = s.flags land ack <> 0 && diff32 s.ackn c.iss = 1 in
  match c.state with
  (*s: [[Tcp.input()]] case of a reset *)
  | _ when s.flags land rst <> 0 ->
      if c.state = Syn_sent || diff32 s.seq c.irs = c.rcv then fail c
  (*e: [[Tcp.input()]] case of a reset *)
  | Syn_sent when acks_syn && s.flags land syn <> 0 ->
      c.irs <- s.seq;
      c.rcv <- 1;
      c.pmss <- s.smss;
      c.state <- Open;
      established c s
  | Syn_received when s.flags land syn <> 0 ->
      c.nxt <- 0  (* our SYN ACK was lost *)
  | Syn_received when acks_syn ->
      c.state <- Open;
      established c s
  | Open -> established c s
  | _ -> ()
(*e: function [[Tcp.input]] *)

(*s: function [[Tcp.tick]] *)
(* [tick c]: a tick of the clock: what was not acknowledged in time is
 * sent again, from its oldest byte. *)
let tick (c : conn) : unit =
  let late = c.state <> Closed && c.una < c.high in
  if late then c.idle <- c.idle + 1;
  (match () with
   | () when not late || c.idle < c.rto -> ()
   | () when c.tries >= 8 -> fail c
   | () ->
       c.tries <- c.tries + 1;
       c.nxt <- c.una;
       c.rto <- min (2 * c.rto) 40;
       c.idle <- 0);
  output c
(*e: function [[Tcp.tick]] *)

(*****************************************************************************)
(* The stack *)
(*****************************************************************************)

(*s: function [[Tcp.create]] *)
let create (addr : Ip.addr) (send : string -> unit) : stack =
  {
    addr = addr; send = send; conns = []; serial = 0;
    (*s: [[Tcp.create()]] server *)
    fresh = []; ports = [];
    (*e: [[Tcp.create()]] server *)
    (*s: [[Tcp.create()]] other protocols *)
    echoes = []; datagrams = [];
    (*e: [[Tcp.create()]] other protocols *)
  }
(*e: function [[Tcp.create]] *)

(*s: function [[Tcp.conn]] *)
let conn (st : stack) (me : Ip.addr) (mport : int) (peer : Ip.addr)
    (pport : int) (state : state) : conn =
  st.serial <- st.serial + 1;
  {
    me = me; mport = mport; peer = peer; pport = pport; out = st.send;
    state = state;
    (*s: [[Tcp.conn()]] first numbers *)
    iss = ((st.serial * 4099) land 0xffff, 0xff00); irs = (0, 0);
    (*e: [[Tcp.conn()]] first numbers *)
    (*s: [[Tcp.conn()]] sending *)
    una = 0; nxt = 0; high = 0; pending = ""; total = 0;
    (*e: [[Tcp.conn()]] sending *)
    (*s: [[Tcp.conn()]] receiving *)
    rcv = 0; inbox = ""; ack_now = false;
    (*e: [[Tcp.conn()]] receiving *)
    (*s: [[Tcp.conn()]] peer's limits *)
    wnd = 1; pmss = 536;
    (*e: [[Tcp.conn()]] peer's limits *)
    (*s: [[Tcp.conn()]] end *)
    closing = false; got_fin = false; failed = false;
    (*e: [[Tcp.conn()]] end *)
    (*s: [[Tcp.conn()]] timer *)
    idle = 0; rto = rto0; tries = 0;
    (*e: [[Tcp.conn()]] timer *)
  }
(*e: function [[Tcp.conn]] *)

(*s: function [[Tcp.segment_in]] *)
(* [segment_in st p]: the segment in p, a packet for one of st's
 * addresses. *)
let segment_in (st : stack) (p : Ip.packet) : unit =
  let d = p.data in
  let n = String.length d in
  let off = if n < 20 then 0 else (Char.code (String.get d 12) lsr 4) * 4 in
  if off < 20 || off > n
     || Ip.sum (Ip.pseudo Ip.tcp p.src p.dst n) d 0 n <> 0xffff
  then ()
  else
    let s = { flags = Char.code (String.get d 13) land 0x3f;
              seq = (Ip.get16 d 4, Ip.get16 d 6);
              ackn = (Ip.get16 d 8, Ip.get16 d 10);
              swnd = Ip.get16 d 14; sdata = String.sub d off (n - off);
              smss = (if off >= 24 && Char.code (String.get d 20) = 2
                      then Ip.get16 d 22 else 536) } in
    let sport = Ip.get16 d 0 and dport = Ip.get16 d 2 in
    let mine (c : conn) : bool =
      c.mport = dport && c.pport = sport && c.peer = p.src && c.me = p.dst in
    match List.filter mine st.conns with
    | c :: _ ->
        input c s;
        output c
    | [] when s.flags land (syn lor ack) = syn
              && (List.mem dport st.ports || List.mem (-1) st.ports) ->
        let c = conn st p.dst dport p.src sport Syn_received in
        c.irs <- s.seq;
        c.rcv <- 1;
        c.pmss <- s.smss;
        c.wnd <- s.swnd;
        st.conns <- c :: st.conns;
        st.fresh <- st.fresh @ [ c ];
        output c
    | [] when s.flags land rst = 0 ->
        (* nobody here: a reset, its numbers the segment's own *)
        let c = conn st p.dst dport p.src sport Closed in
        let c = { c with iss = s.ackn; irs = s.seq } in
        c.rcv <- String.length s.sdata
                 + (if s.flags land (syn lor fin) <> 0 then 1 else 0);
        put c rst 0 ""
    | [] -> ()
(*e: function [[Tcp.segment_in]] *)

(*s: function [[Tcp.receive]] *)
(* [receive st raw]: a packet from the wire. *)
let receive (st : stack) (raw : string) : unit =
  match Ip.read raw with
  | Some (p : Ip.packet) when st.addr <> "" && p.dst <> st.addr -> ()
  | Some p when p.proto = Ip.tcp -> segment_in st p
  | Some p when p.proto = Ip.udp -> st.datagrams <- st.datagrams @ [ p ]
  | Some p ->
      (match Ip.answer p.dst p with Some r -> st.send r | None -> ());
      (match Ip.reply p with
       | Some r -> st.echoes <- r :: st.echoes
       | None -> ())
  | None -> ()
(*e: function [[Tcp.receive]] *)

(*s: function [[Tcp.ticks]] *)
(* [ticks st]: a tick of the loop's clock, about a tenth of a second;
 * the connections that are done are forgotten (their programs keep
 * them, to read what is left). *)
let ticks (st : stack) : unit =
  List.iter tick st.conns;
  st.conns <- List.filter (fun (c : conn) -> c.state <> Closed) st.conns
(*e: function [[Tcp.ticks]] *)

(*****************************************************************************)
(* For programs *)
(*****************************************************************************)

(*s: function [[Tcp.listen]] *)
let listen (st : stack) (port : int) : unit = st.ports <- port :: st.ports
(*e: function [[Tcp.listen]] *)

(*s: function [[Tcp.accept]] *)
let accept (st : stack) : conn option =
  match st.fresh with
  | [] -> None
  | c :: rest ->
      st.fresh <- rest;
      Some c
(*e: function [[Tcp.accept]] *)

(*s: function [[Tcp.connect]] *)
let connect (st : stack) (peer : Ip.addr) (port : int) : conn =
  let mport = 40000 + (st.serial mod 20000) in
  let c = conn st st.addr mport peer port Syn_sent in
  st.conns <- c :: st.conns;
  output c;
  c
(*e: function [[Tcp.connect]] *)

(*s: function [[Tcp.write]] *)
let write (c : conn) (s : string) : unit =
  if c.closing || c.failed then failwith "Tcp.write: closed";
  c.pending <- c.pending ^ s;
  c.total <- c.total + String.length s;
  output c
(*e: function [[Tcp.write]] *)

(*s: function [[Tcp.read]] *)
(* [read c]: what has come, "" when nothing has. Reading frees the
 * window: the peer is told when it was filling. *)
let read (c : conn) : string =
  let s = c.inbox in
  c.inbox <- "";
  if String.length s >= capacity / 2 then begin
    c.ack_now <- true;
    output c
  end;
  s
(*e: function [[Tcp.read]] *)

(*s: function [[Tcp.close]] *)
let close (c : conn) : unit =
  c.closing <- true;
  output c
(*e: function [[Tcp.close]] *)

(*s: function [[Tcp.at_end]] *)
(* [at_end c]: nothing more will come: the peer closed, or the
 * connection failed. *)
let at_end (c : conn) : bool = c.inbox = "" && (c.got_fin || c.failed)
(*e: function [[Tcp.at_end]] *)

(*s: function [[Tcp.ping]] *)
let ping (st : stack) (dst : Ip.addr) (id : int) (seq : int) : unit =
  st.send (Ip.make st.addr dst Ip.icmp (Ip.echo 8 id seq "u-IX"))
(*e: function [[Tcp.ping]] *)
(*e: micro/kernel/net/Tcp.ml *)
