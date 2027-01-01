(*s: micro/kernel/net/Udp.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * UDP (RFC 768): a datagram, sent once, which arrives whole or not at
 * all, and maybe twice or out of order; its reader asks again when it
 * hears nothing (Dns's queries, Net.address). The stack keeps the
 * datagrams that came (Tcp's datagrams), and take() hands them to the
 * reader of their port.
 *
 * A datagram, after IP's header:
 *
 *     0                   1                   2                   3
 *     0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |          Source Port          |       Destination Port        |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |            Length             |           Checksum            |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |                             data                              |
 *
 * The length counts the header's 8 bytes. The checksum covers the
 * pseudo-header as TCP's does, with 17; 0 means none was computed, so
 * a computed 0 is written as 0xffff, which is the same number to the
 * sum.
 *
 * dropped:
 * Against m-IX's Udp: the conversations of Plan 9's devip (a port
 * announced, its datagrams queued for a descriptor); here the reader
 * looks among the stack's datagrams for its port.
 *)

(*s: type [[Udp.datagram]] *)
type datagram =
  { src : Ip.addr; dst : Ip.addr; sport : int; dport : int; data : string }
(*e: type [[Udp.datagram]] *)

(*****************************************************************************)
(* Datagrams *)
(*****************************************************************************)

(*s: function [[Udp.make]] *)
(* [make src dst sport dport data]: the packet that carries data from
 * src's port sport to dst's dport. *)
let make (src : Ip.addr) (dst : Ip.addr) (sport : int) (dport : int)
    (data : string) : string =
  let n = 8 + String.length data in
  let d = Ip.words [ sport; dport; n; 0 ] data in
  Ip.make src dst Ip.udp (Ip.seal (Ip.pseudo Ip.udp src dst n) d 6)
(*e: function [[Udp.make]] *)

(*s: function [[Udp.read]] *)
(* [read p]: the datagram in p, None when it is cut or damaged. *)
let read (p : Ip.packet) : datagram option =
  let d = p.data in
  let n = if String.length d < 8 then 0 else Ip.get16 d 4 in
  if n < 8 || n > String.length d
     || (Ip.get16 d 6 <> 0
         && Ip.sum (Ip.pseudo Ip.udp p.src p.dst n) d 0 n <> 0xffff)
  then None
  else
    Some { src = p.src; dst = p.dst; sport = Ip.get16 d 0;
           dport = Ip.get16 d 2; data = String.sub d 8 (n - 8) }
(*e: function [[Udp.read]] *)

(*****************************************************************************)
(* The reader's *)
(*****************************************************************************)

(*s: function [[Udp.take]] *)
(* [take st port]: the datagrams that came for port, taken from the
 * stack; the others stay, and the damaged go. *)
let take (st : Tcp.stack) (port : int) : datagram list =
  let mine = ref [] and rest = ref [] in
  st.datagrams |> List.iter (fun (p : Ip.packet) ->
    match read p with
    | Some g when g.dport = port -> mine := g :: !mine
    | Some _ -> rest := p :: !rest
    | None -> ()
  );
  st.datagrams <- List.rev !rest;
  List.rev !mine
(*e: function [[Udp.take]] *)
(*e: micro/kernel/net/Udp.ml *)
