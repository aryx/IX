(*s: micro/kernel/net/Ip.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * IP, the envelope of every packet, and ICMP's echo, for ping
 * (RFC 791, 792, 1071). A packet is a string, as the wire gives it.
 * An address is a string of its four bytes, because u-ML's int has 30
 * bits and an address 32, and nothing is computed on one.
 *
 * IP's header, 20 bytes (no options: a header that has some is read,
 * its options skipped; none is written):
 *
 *     0                   1                   2                   3
 *     0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |Version|  IHL  |Type of Service|          Total Length         |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |         Identification        |Flags|      Fragment Offset    |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |  Time to Live |    Protocol   |         Header Checksum       |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |                       Source Address                          |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |                    Destination Address                        |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *
 * written as 45 00 | length | 00 00 40 00 (don't fragment) | 40 (64
 * hops) | protocol | checksum | source | destination. A fragment is
 * dropped: TCP sends segments small enough not to be cut.
 *
 * ICMP's echo, after IP's header (type 8 a request, 0 its reply):
 *
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |     Type      |     Code      |          Checksum             |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |           Identifier          |        Sequence Number        |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |     Data ...
 *
 * The checksum (RFC 1071): the bytes taken as numbers of 16 bits and
 * added, what goes past 16 bits added back in, the bits of the result
 * turned over. Written in the place it covers, left 0 while adding,
 * it makes the whole add up to 0xffff, which is the check.
 *
 * dropped:
 * Against t-IX's KNetwork: nothing but the language; its IL is TCP
 * here (Tcp). Against a real stack: fragments, options, routing (the
 * one wire is the route), ARP (no Ethernet: the device carries IP's
 * packets themselves), and ICMP's other messages.
 *)

(*s: type [[Ip.addr]] *)
type addr = string  (* its four bytes: "\010\000\000\002" is 10.0.0.2 *)
(*e: type [[Ip.addr]] *)

(*s: type [[Ip.packet]] *)
type packet = { src : addr; dst : addr; proto : int; data : string }
(*e: type [[Ip.packet]] *)

(*s: constants [[Ip]] protocols *)
let icmp : int = 1
let tcp : int = 6
let udp : int = 17
(*e: constants [[Ip]] protocols *)

(*****************************************************************************)
(* Bytes and addresses *)
(*****************************************************************************)

(*s: function [[Ip.get16]] *)
let get16 (s : string) (i : int) : int =
  (Char.code (String.get s i) lsl 8) lor Char.code (String.get s (i + 1))
(*e: function [[Ip.get16]] *)

(*s: function [[Ip.add16]] *)
let add16 (b : Buffer.t) (v : int) : unit =
  Buffer.add_char b (Char.chr ((v lsr 8) land 255));
  Buffer.add_char b (Char.chr (v land 255))
(*e: function [[Ip.add16]] *)

(*s: function [[Ip.sum]] *)
(* [sum start s i n]: the sum of s's n bytes from i, before it is
 * turned over; start is a sum to go on from (TCP's pseudo-header's). *)
let sum (start : int) (s : string) (i : int) (n : int) : int =
  let acc = ref start in
  for k = 0 to (n / 2) - 1 do acc := !acc + get16 s (i + (2 * k)) done;
  if n land 1 = 1 then
    acc := !acc + (Char.code (String.get s (i + n - 1)) lsl 8);
  while !acc > 0xffff do acc := (!acc land 0xffff) + (!acc lsr 16) done;
  !acc
(*e: function [[Ip.sum]] *)

(*s: function [[Ip.checksum]] *)
let checksum (start : int) (s : string) (i : int) (n : int) : int =
  0xffff - sum start s i n
(*e: function [[Ip.checksum]] *)

(*s: function [[Ip.set16]] *)
(* [set16 s i v]: s with the 16 bits at i set to v. *)
let set16 (s : string) (i : int) (v : int) : string =
  let b = Bytes.of_string s in
  Bytes.set b i (Char.chr ((v lsr 8) land 255));
  Bytes.set b (i + 1) (Char.chr (v land 255));
  Bytes.to_string b
(*e: function [[Ip.set16]] *)

(*s: function [[Ip.words]] *)
(* [words ws data]: the bytes of the numbers of 16 bits ws, then data: a
 * header. *)
let words (ws : int list) (data : string) : string =
  let b = Buffer.create ((2 * List.length ws) + String.length data) in
  ws |> List.iter (fun v -> add16 b v);
  Buffer.add_string b data;
  Buffer.contents b
(*e: function [[Ip.words]] *)

(*s: function [[Ip.seal]] *)
(* [seal start s i]: s with its checksum, its sum from start, written at
 * i. A computed 0 is written 0xffff, the same to the sum, as UDP's must
 * be (its 0 says there is none). *)
let seal (start : int) (s : string) (i : int) : string =
  let c = checksum start s 0 (String.length s) in
  set16 s i (if c = 0 then 0xffff else c)
(*e: function [[Ip.seal]] *)

(*s: function [[Ip.pseudo]] *)
(* [pseudo proto src dst n]: the sum of the pseudo-header that TCP's and
 * UDP's checksums cover: IP's two addresses, the protocol, the
 * segment's n bytes. *)
let pseudo (proto : int) (src : addr) (dst : addr) (n : int) : int =
  sum (proto + n) (src ^ dst) 0 8
(*e: function [[Ip.pseudo]] *)

(*s: function [[Ip.address]] *)
(* [address text]: "10.0.0.2"'s four bytes; Failure when text is not an
 * address. *)
let address (text : string) : addr =
  let parts = String.split_on_char '.' text in
  if List.length parts <> 4 then failwith ("not an address: " ^ text);
  parts
  |> List.map (fun p ->
         let v = int_of_string p in
         if v < 0 || v > 255 then failwith ("not an address: " ^ text);
         String.make 1 (Char.chr v))
  |> String.concat ""
(*e: function [[Ip.address]] *)

(*s: function [[Ip.dotted]] *)
let dotted (a : addr) : string =
  [ 0; 1; 2; 3 ]
  |> List.map (fun i -> string_of_int (Char.code (String.get a i)))
  |> String.concat "."
(*e: function [[Ip.dotted]] *)

(*****************************************************************************)
(* The envelope *)
(*****************************************************************************)

(*s: function [[Ip.make]] *)
(* [make src dst proto data]: the packet that carries data from src to
 * dst. *)
let make (src : addr) (dst : addr) (proto : int) (data : string) : string =
  let n = 20 + String.length data in
  let head = words [ 0x4500; n; 0; 0x4000; (64 lsl 8) lor proto; 0 ] in
  seal 0 (head (src ^ dst)) 10 ^ data
(*e: function [[Ip.make]] *)

(*s: function [[Ip.read]] *)
(* [read s]: the packet in s, or None when it is not one of IPv4's, is
 * damaged, cut, or a fragment. *)
let read (s : string) : packet option =
  let n = String.length s in
  let hl = if n < 20 then 0 else (Char.code (String.get s 0) land 15) * 4 in
  let total = if n < 20 then 0 else get16 s 2 in
  match () with
  | () when n < 20 || Char.code (String.get s 0) lsr 4 <> 4 -> None
  | () when hl < 20 || total < hl || total > n -> None
  | () when sum 0 s 0 hl <> 0xffff || get16 s 6 land 0x3fff <> 0 -> None
  | () ->
      Some { src = String.sub s 12 4; dst = String.sub s 16 4;
             proto = Char.code (String.get s 9);
             data = String.sub s hl (total - hl) }
(*e: function [[Ip.read]] *)

(*****************************************************************************)
(* ICMP's echo *)
(*****************************************************************************)

(*s: function [[Ip.echo]] *)
(* [echo kind id seq data]: an echo's message, its type kind (8 or 0),
 * whose (id) and which (seq). *)
let echo (kind : int) (id : int) (seq : int) (data : string) : string =
  seal 0 (words [ kind lsl 8; 0; id; seq ] data) 2
(*e: function [[Ip.echo]] *)

(*s: function [[Ip.answer]] *)
(* [answer me p]: the answer to p when it is an echo's request for me:
 * the same message, as a reply, back to its sender. *)
let answer (me : addr) (p : packet) : string option =
  let m = p.data in
  let n = String.length m in
  if p.proto <> icmp || p.dst <> me || n < 8 || Char.code (String.get m 0) <> 8
     || sum 0 m 0 n <> 0xffff
  then None
  else
    Some (make me p.src icmp
            (echo 0 (get16 m 4) (get16 m 6) (String.sub m 8 (n - 8))))
(*e: function [[Ip.answer]] *)

(*s: function [[Ip.reply]] *)
(* [reply p]: (id, seq) when p is an echo's reply. *)
let reply (p : packet) : (int * int) option =
  let m = p.data in
  if p.proto <> icmp || String.length m < 8 || Char.code (String.get m 0) <> 0
  then None
  else Some (get16 m 4, get16 m 6)
(*e: function [[Ip.reply]] *)
(*e: micro/kernel/net/Ip.ml *)
