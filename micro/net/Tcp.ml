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

let fin : int = 1
let syn : int = 2
let rst : int = 4
let psh : int = 8
let ack : int = 16

let mss : int = 1400  (* mine: a segment fits in a packet of 1,440 *)
let capacity : int = 16384  (* the bytes received a reader may leave unread *)
let rto0 : int = 3  (* ticks before the first time a segment is sent again *)

type state = Syn_sent | Syn_received | Open | Closed

type conn = {
  me : string;
  mport : int;
  peer : string;
  pport : int;
  out : string -> unit;  (* a packet to the wire *)
  mutable state : state;
  iss : int * int;  (* my first sequence number, its two halves *)
  mutable irs : int * int;  (* the peer's *)
  (* what I send, relative to iss: SYN is 0, the data from 1 *)
  mutable una : int;  (* the first not acknowledged *)
  mutable nxt : int;  (* the next to send *)
  mutable high : int;  (* the next after all ever sent: an ack goes up to it *)
  mutable pending : string;  (* the data from max una 1, not acknowledged *)
  mutable total : int;  (* the bytes written *)
  mutable closing : bool;  (* close was called: a FIN after them *)
  mutable wnd : int;  (* the peer's window *)
  mutable pmss : int;  (* the peer's MSS *)
  (* what I receive, relative to irs *)
  mutable rcv : int;  (* the next expected *)
  mutable inbox : string;  (* received, not read yet *)
  mutable got_fin : bool;
  mutable ack_now : bool;
  (* the timer *)
  mutable idle : int;
  mutable rto : int;
  mutable tries : int;
  mutable failed : bool;  (* a reset, or no answer *)
}

(* A segment, as it came. *)
type seg = {
  flags : int;
  seq : int * int;
  ackn : int * int;
  swnd : int;
  sdata : string;
  smss : int;
}

type stack = {
  addr : string;  (* "": every address is mine (the host's end) *)
  send : string -> unit;
  mutable conns : conn list;
  mutable fresh : conn list;  (* opened by peers, not accepted yet *)
  mutable ports : int list;  (* where it listens; -1: every port *)
  mutable serial : int;  (* for a port and an ISS of one's own *)
  mutable echoes : (int * int) list;  (* the echoes' replies heard *)
  mutable datagrams : Ip.packet list;  (* UDP's, for Udp.read, the first first *)
}

(*****************************************************************************)
(* Numbers of 32 bits as two halves *)
(*****************************************************************************)

let add32 (base : int * int) (rel : int) : int * int =
  let lo = snd base + (rel land 0xffff) in
  ((fst base + (rel lsr 16) + (lo lsr 16)) land 0xffff, lo land 0xffff)

(* n - base, when it is near (within 2^28); else a number lower than
 * any: a segment of no use. *)
let diff32 (n : int * int) (base : int * int) : int =
  let dl = snd n - snd base in
  let dh = (fst n - fst base - (if dl < 0 then 1 else 0)) land 0xffff in
  let dl = dl land 0xffff in
  if dh < 0x1000 then (dh * 65536) + dl
  else if dh >= 0xf000 then ((dh - 0x10000) * 65536) + dl
  else -0x10000001

(*****************************************************************************)
(* Segments *)
(*****************************************************************************)

let pseudo (src : string) (dst : string) (n : int) : int =
  Ip.sum (Ip.tcp + n) (src ^ dst) 0 8

let window (c : conn) : int = max 0 (capacity - String.length c.inbox)

(* The packet of a segment of c's: its flags, its sequence number
 * (relative) and its data. Every segment but the first SYN acks. *)
let segment (c : conn) (flags : int) (seq : int) (data : string) : string =
  let b = Buffer.create (24 + String.length data) in
  let flags = if c.state = Syn_sent then flags else flags lor ack in
  let s = add32 c.iss seq and a = add32 c.irs c.rcv in
  Ip.add16 b c.mport;
  Ip.add16 b c.pport;
  Ip.add16 b (fst s);
  Ip.add16 b (snd s);
  Ip.add16 b (fst a);
  Ip.add16 b (snd a);
  Ip.add16 b ((if flags land syn <> 0 then 0x6000 else 0x5000) lor flags);
  Ip.add16 b (window c);
  Ip.add16 b 0;
  Ip.add16 b 0;
  if flags land syn <> 0 then begin
    Ip.add16 b 0x0204;
    Ip.add16 b mss
  end;
  Buffer.add_string b data;
  let t = Buffer.contents b in
  let n = String.length t in
  Ip.make c.me c.peer Ip.tcp
    (Ip.set16 t 16 (Ip.checksum (pseudo c.me c.peer n) t 0 n))

let put (c : conn) (flags : int) (seq : int) (data : string) : unit =
  c.out (segment c flags seq data);
  let n = String.length data + (if flags land (syn lor fin) <> 0 then 1 else 0) in
  c.high <- max c.high (seq + n)

(* What c has to send: its SYN, its data up to the window, its FIN, or
 * at least an ack when one is due. *)
let output (c : conn) : unit =
  let before = c.high in
  let sent = ref false in
  if c.state = Syn_sent || c.state = Syn_received then begin
    if c.nxt = 0 then begin
      put c syn 0 "";
      c.nxt <- 1;
      sent := true
    end
  end
  else if c.state = Open then begin
    let limit = c.una + max 1 (min c.wnd (4 * c.pmss)) in
    while c.nxt <= c.total && c.nxt < limit do
      let n = min (min c.pmss (c.total + 1 - c.nxt)) (limit - c.nxt) in
      put c psh c.nxt (String.sub c.pending (c.nxt - max c.una 1) n);
      c.nxt <- c.nxt + n;
      sent := true
    done;
    if c.closing && c.nxt = c.total + 1 then begin
      put c fin c.nxt "";
      c.nxt <- c.nxt + 1;
      sent := true
    end;
    if c.ack_now && not !sent then put c 0 c.nxt "";
    if c.got_fin && c.closing && c.una = c.total + 2 then c.state <- Closed
  end;
  c.ack_now <- false;
  if c.high > before then c.idle <- 0

(*****************************************************************************)
(* A segment that came *)
(*****************************************************************************)

let fail (c : conn) : unit =
  c.state <- Closed;
  c.failed <- true

let input (c : conn) (s : seg) : unit =
  if s.flags land rst <> 0 then begin
    if c.state = Syn_sent || diff32 s.seq c.irs = c.rcv then fail c
  end
  else begin
    if c.state = Syn_sent then begin
      if s.flags land (syn lor ack) = syn lor ack && diff32 s.ackn c.iss = 1 then begin
        c.irs <- s.seq;
        c.rcv <- 1;
        c.pmss <- s.smss;
        c.state <- Open
      end
    end
    else if c.state = Syn_received then begin
      if s.flags land syn <> 0 then c.nxt <- 0  (* our SYN ACK was lost *)
      else if s.flags land ack <> 0 && diff32 s.ackn c.iss = 1 then
        c.state <- Open
    end;
    if c.state = Open then begin
      let a = diff32 s.ackn c.iss in
      if s.flags land ack <> 0 && a > c.una && a <= c.high then begin
        let drop = min a (c.total + 1) - max c.una 1 in
        if drop > 0 then
          c.pending <- String.sub c.pending drop (String.length c.pending - drop);
        c.una <- a;
        c.nxt <- max c.nxt a;
        c.idle <- 0;
        c.tries <- 0;
        c.rto <- rto0
      end;
      if s.flags land ack <> 0 then c.wnd <- s.swnd;
      let n = String.length s.sdata in
      let ends = s.flags land fin <> 0 in
      if n > 0 || ends || s.flags land syn <> 0 then begin
        if diff32 s.seq c.irs = c.rcv && not c.got_fin
           && String.length c.inbox + n <= capacity
        then begin
          c.inbox <- c.inbox ^ s.sdata;
          c.rcv <- c.rcv + n;
          if ends then begin
            c.got_fin <- true;
            c.rcv <- c.rcv + 1
          end
        end;
        c.ack_now <- true
      end
    end
  end

(* A tick of the clock: what was not acknowledged in time is sent
 * again, from its oldest byte. *)
let tick (c : conn) : unit =
  if c.state <> Closed && c.una < c.high then begin
    c.idle <- c.idle + 1;
    if c.idle >= c.rto then begin
      c.tries <- c.tries + 1;
      if c.tries > 8 then fail c
      else begin
        c.nxt <- c.una;
        c.rto <- min (2 * c.rto) 40;
        c.idle <- 0
      end
    end
  end;
  output c

(*****************************************************************************)
(* The stack *)
(*****************************************************************************)

let create (addr : string) (send : string -> unit) : stack =
  { addr = addr; send = send; conns = []; fresh = []; ports = [];
    serial = 0; echoes = []; datagrams = [] }

let conn (st : stack) (me : string) (mport : int) (peer : string)
    (pport : int) (state : state) : conn =
  st.serial <- st.serial + 1;
  { me = me; mport = mport; peer = peer; pport = pport; out = st.send;
    state = state; iss = ((st.serial * 4099) land 0xffff, 0xff00);
    irs = (0, 0); una = 0; nxt = 0; high = 0; pending = ""; total = 0;
    closing = false; wnd = 1; pmss = 536; rcv = 0; inbox = "";
    got_fin = false; ack_now = false; idle = 0; rto = rto0; tries = 0;
    failed = false }

(* The segment in p, a packet for one of st's addresses. *)
let segment_in (st : stack) (p : Ip.packet) : unit =
  let d = p.data in
  let n = String.length d in
  let off = if n < 20 then 0 else (Char.code (String.get d 12) lsr 4) * 4 in
  if off >= 20 && off <= n && Ip.sum (pseudo p.src p.dst n) d 0 n = 0xffff then begin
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
    | [] ->
        if s.flags land (syn lor ack) = syn
           && (List.mem dport st.ports || List.mem (-1) st.ports)
        then begin
          let c = conn st p.dst dport p.src sport Syn_received in
          c.irs <- s.seq;
          c.rcv <- 1;
          c.pmss <- s.smss;
          c.wnd <- s.swnd;
          st.conns <- c :: st.conns;
          st.fresh <- st.fresh @ [ c ];
          output c
        end
        else if s.flags land rst = 0 then begin
          (* nobody here: a reset, its numbers the segment's own *)
          let c = conn st p.dst dport p.src sport Closed in
          let c = { c with iss = s.ackn; irs = s.seq } in
          c.rcv <- String.length s.sdata
                   + (if s.flags land (syn lor fin) <> 0 then 1 else 0);
          put c rst 0 ""
        end
  end

(* A packet from the wire. *)
let receive (st : stack) (raw : string) : unit =
  match Ip.read raw with
  | None -> ()
  | Some p ->
      if st.addr = "" || p.dst = st.addr then begin
        if p.proto = Ip.tcp then segment_in st p
        else if p.proto = Ip.udp then st.datagrams <- st.datagrams @ [ p ]
        else begin
          (match Ip.answer p.dst p with Some r -> st.send r | None -> ());
          match Ip.reply p with
          | Some r -> st.echoes <- r :: st.echoes
          | None -> ()
        end
      end

(* A tick of the loop's clock, about a tenth of a second; the
 * connections that are done are forgotten (their programs keep them,
 * to read what is left). *)
let ticks (st : stack) : unit =
  List.iter tick st.conns;
  st.conns <- List.filter (fun (c : conn) -> c.state <> Closed) st.conns

(*****************************************************************************)
(* For programs *)
(*****************************************************************************)

let listen (st : stack) (port : int) : unit = st.ports <- port :: st.ports

let accept (st : stack) : conn option =
  match st.fresh with
  | [] -> None
  | c :: rest ->
      st.fresh <- rest;
      Some c

let connect (st : stack) (peer : string) (port : int) : conn =
  let c = conn st st.addr (40000 + (st.serial mod 20000)) peer port Syn_sent in
  st.conns <- c :: st.conns;
  output c;
  c

let write (c : conn) (s : string) : unit =
  if c.closing || c.failed then failwith "Tcp.write: closed";
  c.pending <- c.pending ^ s;
  c.total <- c.total + String.length s;
  output c

(* What has come, "" when nothing has. Reading frees the window: the
 * peer is told when it was filling. *)
let read (c : conn) : string =
  let s = c.inbox in
  c.inbox <- "";
  if String.length s >= capacity / 2 then begin
    c.ack_now <- true;
    output c
  end;
  s

let close (c : conn) : unit =
  c.closing <- true;
  output c

(* Nothing more will come: the peer closed, or the connection failed. *)
let at_end (c : conn) : bool = c.inbox = "" && (c.got_fin || c.failed)

let ping (st : stack) (dst : string) (id : int) (seq : int) : unit =
  st.send (Ip.ping st.addr dst id seq "u-IX")
