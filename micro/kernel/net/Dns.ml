(*s: micro/kernel/net/Dns.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * DNS (RFC 1035), a resolver's least: a query for a name's address (an
 * A record), sent in a datagram to port 53, and the first address of
 * its answer. Net.address sends it to 10.0.0.1, the host's end, which
 * answers by its host's resolver (peer/Peer.ml).
 *
 * A message, query and answer alike:
 *
 *     0                   1                   2                   3
 *     0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |              ID               |QR|Opcode|AA|TC|RD|RA| Z|RCODE|
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |    QDCOUNT (questions)        |    ANCOUNT (answers)          |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |    NSCOUNT                    |    ARCOUNT                    |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |    the question: a name, its type (1, A), its class (1, IN)   |
 *    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
 *    |    the answers, each: a name, type, class, TTL (32 bits),     |
 *    |    the data's length, the data (for an A, the 4 bytes)        |
 *
 * A name is its labels, each a length's byte and the bytes, ended by a
 * 0: example.com is 07 example 03 com 00. In an answer, a name may be,
 * or end with, a pointer to one written before: two bytes whose first
 * two bits are 11, the rest the offset (c0 0c is the question's). The
 * answers' names are only skipped here, never read, so a pointer is
 * just two bytes. An alias (a CNAME, as Wikipedia's names have) comes
 * before the address, and is skipped as any record that is not an A.
 *
 * dropped:
 * Against m-IX's DNS: the cache, the servers asked in turn from the
 * root down (the host's end asks for us), the records but A, IPv6's
 * AAAA, TCP for long answers.
 *)

(*****************************************************************************)
(* The query *)
(*****************************************************************************)

(*s: function [[Dns.query]] *)
(* [query id name]: the query for name's address, its ID id; recursion
 * desired. After the name's labels and the root's empty one come type
 * A and class IN. *)
let query (id : int) (name : string) : string =
  let labels =
    String.split_on_char '.' name
    |> List.map (fun l -> String.make 1 (Char.chr (String.length l)) ^ l)
    |> String.concat ""
  in
  Ip.words [ id; 0x0100; 1; 0; 0; 0 ] (labels ^ "\000\000\001\000\001")
(*e: function [[Dns.query]] *)

(*****************************************************************************)
(* The answer *)
(*****************************************************************************)

(*s: function [[Dns.skip]] *)
(* [skip s i]: the index after the name at i. *)
let rec skip (s : string) (i : int) : int =
  let n = Char.code (String.get s i) in
  if n = 0 then i + 1 else if n >= 0xc0 then i + 2 else skip s (i + 1 + n)
(*e: function [[Dns.skip]] *)

(*s: function [[Dns.answer]] *)
(* [answer id s]: the answer in s to the query id: None when s is not
 * one, Some "" when the name has no address (or the answer is cut),
 * else Some of the address's four bytes. *)
let answer (id : int) (s : string) : string option =
  if String.length s < 12 || Ip.get16 s 0 <> id || Ip.get16 s 2 land 0x8000 = 0
  then None
  else
    let r = ref "" and i = ref 0 and k = ref (Ip.get16 s 6) in
    (try
       i := skip s 12 + 4;
       while !r = "" && !k > 0 do
         let j = skip s !i in
         let n = Ip.get16 s (j + 8) in
         if Ip.get16 s j = 1 && n = 4 then r := String.sub s (j + 10) 4;
         i := j + 10 + n;
         decr k
       done
     with Invalid_argument _ -> ());
    Some !r
(*e: function [[Dns.answer]] *)
(*e: micro/kernel/net/Dns.ml *)
