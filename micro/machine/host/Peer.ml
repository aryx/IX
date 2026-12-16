(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The other end of u-IX's wire, 10.0.0.1, in the host: what the
 * machine's device 5 sends comes here, and what this sends back is
 * what the device receives (micro/docs/machine.md). It is u-IX's own
 * stack (micro/net/Tcp.ml), listening on every address and port, as
 * QEMU's user mode (slirp) is the other end of its guest's TCP:
 *
 *     u-IX's Tcp  ==packets==>  Peer's Tcp: a connection accepted,
 *     10.0.0.2                    to any address and port:
 *                                 port 80, -net dir: a page kept there
 *                                 10.0.0.1:80    a proxy's request (https):
 *                                                the host fetches the URL
 *                                 other, -net-out: relayed, byte for
 *                                                byte, to a connection
 *                                                of the host's (dial)
 *                                 other: closed at once
 *     u-IX's Udp  ==datagrams==> port 53 of any address: a DNS query,
 *                                 answered by the host's resolver
 *
 * The host gives the means (host): Unix's (unix/MicroMachine.ml) or
 * t-IX's (tiny/MicroMachineTiny.ml). This file is neither's, so it uses
 * no system call, and it is u-ML as much as OCaml, though the hosts'
 * code is counted apart from u-IX's (D3 of plan_micro_under_tiny.md).
 *)

(* A connection of the host's: its bytes written and read ("" when none
 * has come), its end, shut, which ends the writing, and close. *)
type link = {
  write : string -> unit;
  read : unit -> string;
  ended : unit -> bool;
  shut : unit -> unit;
  close : unit -> unit;
}

type host = {
  dial : string -> int -> link option;  (* a dotted address, a port *)
  name : string -> string;  (* a name's dotted address, "" for none *)
  fetch : string -> string;  (* a URL's whole answer, HTTP's *)
  wait : int -> unit;  (* until a link has bytes, ms at most *)
  keeps : bool;  (* -net dir: pages kept answer every port 80 *)
  kept : string -> string option;  (* the directory's file of that name *)
  out : bool;  (* -net-out: connections relayed *)
  trace : string -> unit;  (* -net-trace's line *)
}

(* The records made by functions, for tiny-ml, which does not take a
 * record of another module's written out (tiny/MicroMachineTiny.ml). *)
let link (write : string -> unit) (read : unit -> string) (ended : unit -> bool)
    (shut : unit -> unit) (close : unit -> unit) : link =
  { write; read; ended; shut; close }

let host (dial : string -> int -> link option) (name : string -> string)
    (fetch : string -> string) (wait : int -> unit) (keeps : bool)
    (kept : string -> string option) (out : bool) (trace : string -> unit) : host =
  { dial; name; fetch; wait; keeps; kept; out; trace }

(* What answers a connection: a host's link, or the peer itself, which
 * answers the request once it has all of it. *)
type service = Link of link | Kept | Proxy

type relay = { conn : Tcp.conn; service : service; asked : Buffer.t }

type t = {
  host : host;
  stack : Tcp.stack;
  queue : string list ref;  (* to the machine, the first first *)
  mutable relays : relay list;
  mutable waited : int;  (* ms waited with nothing since the last tick *)
}

let me : string = Ip.address "10.0.0.1"

(* A packet as -net-trace says it: its two ends, its protocol, its
 * length. *)
let describe (s : string) : string =
  match Ip.read s with
  | None -> "a damaged packet"
  | Some ip ->
      let port (i : int) : string =
        if ip.proto <> Ip.icmp then ":" ^ string_of_int (Ip.get16 ip.data i) else "" in
      let flags =
        if ip.proto = Ip.udp then " udp"
        else if ip.proto <> Ip.tcp then " icmp"
        else
          let f = Char.code ip.data.[13] in
          " "
          ^ String.concat ""
              (List.map
                 (fun (bit, c) -> if f land bit <> 0 then c else "")
                 [ (Tcp.syn, "S"); (Tcp.fin, "F"); (Tcp.rst, "R");
                   (Tcp.psh, "P"); (Tcp.ack, ".") ])
      in
      Ip.dotted ip.src ^ port 0 ^ " > " ^ Ip.dotted ip.dst ^ port 2 ^ flags
      ^ " " ^ string_of_int (String.length ip.data)

let create (h : host) : t =
  let queue = ref [] in
  let to_machine (s : string) : unit =
    h.trace ("<- " ^ describe s);
    queue := !queue @ [ s ] in
  let p = { host = h; stack = Tcp.create "" to_machine; queue; relays = []; waited = 0 } in
  Tcp.listen p.stack (-1);
  p

(*****************************************************************************)
(* The services *)
(*****************************************************************************)

let index_of (s : string) (sub : string) : int =
  let n = String.length sub and r = ref (-1) and i = ref 0 in
  while !r < 0 && !i + n <= String.length s do
    if String.sub s !i n = sub then r := !i;
    incr i
  done;
  !r

let http (status : string) (body : string) : string =
  "HTTP/1.0 " ^ status ^ "\r\nContent-Length: "
  ^ string_of_int (String.length body) ^ "\r\n\r\n" ^ body

(* "GET target HTTP/1.0": the target; "" when the request is not that. *)
let target (request : string) : string =
  match String.split_on_char ' ' (List.hd (String.split_on_char '\r' request)) with
  | [ "GET"; t; _ ] -> t
  | _ -> ""

(* A page kept: the file named by the URL's last part, its query
 * dropped; index.html for a directory's. *)
let kept (h : host) (request : string) : string =
  let t = List.hd (String.split_on_char '?' (target request)) in
  let parts = String.split_on_char '/' t in
  let name = List.nth parts (List.length parts - 1) in
  let name = if name = "" then "index.html" else name in
  match h.kept name with
  | Some text -> http "200 OK" text
  | None -> http "404 Not Found" ("no copy of " ^ name ^ " kept\n")

(* The answer to a request that has all come, "" while it has not. *)
let answer (p : t) (r : relay) : string =
  let a = Buffer.contents r.asked in
  let whole = index_of a "\r\n\r\n" >= 0 in
  match r.service with
  | Kept -> if whole then kept p.host a else ""
  | Proxy ->
      if not whole then ""
      else
        let answer = p.host.fetch (target a) in
        if answer = "" then http "502 Bad Gateway" ("cannot fetch " ^ target a ^ "\n")
        else answer
  | Link _ -> ""

(* The service for a connection just accepted. *)
let service (p : t) (c : Tcp.conn) : service option =
  if c.mport = 80 && p.host.keeps then Some Kept
  else if c.me = me && c.mport = 80 then Some Proxy
  else if not p.host.out then None
  else
    match p.host.dial (Ip.dotted c.me) c.mport with
    | Some l -> Some (Link l)
    | None -> None

(*****************************************************************************)
(* The bytes moved *)
(*****************************************************************************)

(* The connections accepted given their service, and the bytes moved
 * each way. *)
let pump (p : t) : unit =
  let rec accept () : unit =
    match Tcp.accept p.stack with
    | None -> ()
    | Some c ->
        p.host.trace ("connection to " ^ Ip.dotted c.me ^ ":" ^ string_of_int c.mport);
        (match service p c with
         | Some s -> p.relays <- { conn = c; service = s; asked = Buffer.create 64 } :: p.relays
         | None -> Tcp.close c);
        accept ()
  in
  accept ();
  List.iter
    (fun (r : relay) ->
      let c = r.conn in
      match r.service with
      | Link l ->
          let s = Tcp.read c in
          if s <> "" then l.write s;
          if Tcp.at_end c then l.shut ();
          let s = l.read () in
          if s <> "" && not c.closing then Tcp.write c s;
          if l.ended () && not c.closing then Tcp.close c
      | _ ->
          Buffer.add_string r.asked (Tcp.read c);
          if not c.closing then begin
            let a = answer p r in
            if a <> "" || Tcp.at_end c then begin
              Tcp.write c a;
              Tcp.close c
            end
          end)
    p.relays;
  p.relays <-
    List.filter
      (fun (r : relay) ->
        let alive = r.conn.state <> Tcp.Closed in
        (match r.service with Link l -> if not alive then l.close () | _ -> ());
        alive)
      p.relays

(*****************************************************************************)
(* Names *)
(*****************************************************************************)

(* The question's name in a DNS query (Dns.ml), its labels from byte
 * 12; "" when the query is cut or is not one. *)
let question (q : string) : string =
  let rec labels (i : int) (acc : string list) : string =
    let n = Char.code q.[i] in
    if n = 0 then String.concat "." (List.rev acc)
    else if n >= 0x40 then ""
    else labels (i + 1 + n) (String.sub q (i + 1) n :: acc)
  in
  if String.length q < 17 || Char.code q.[2] land 0x80 <> 0 then ""
  else try labels 12 [] with Invalid_argument _ -> ""

(* The answer to a query: the query itself, its flags those of an
 * answer, with one answer, the question's name pointed to (c0 0c), an
 * A record that lives a minute; with none, and "no such name" (3), when
 * the host has no address. *)
let reply (q : string) (dotted : string) : string =
  let b = Buffer.create 64 in
  let head = String.sub q 0 2 and qd = String.sub q 12 (String.length q - 12) in
  Buffer.add_string b head;
  if dotted = "" then begin
    List.iter (fun (v : int) -> Ip.add16 b v) [ 0x8183; 1; 0; 0; 0 ];
    Buffer.add_string b qd
  end
  else begin
    List.iter (fun (v : int) -> Ip.add16 b v) [ 0x8180; 1; 1; 0; 0 ];
    Buffer.add_string b qd;
    List.iter (fun (v : int) -> Ip.add16 b v) [ 0xc00c; 1; 1; 0; 60; 4 ];
    Buffer.add_string b (Ip.address dotted)
  end;
  Buffer.contents b

(* The queries come, answered. *)
let names (p : t) : unit =
  List.iter
    (fun (g : Udp.datagram) ->
      let n = question g.data in
      if n <> "" then begin
        p.host.trace ("name " ^ n);
        p.stack.send (Udp.make g.dst g.src 53 g.sport (reply g.data (p.host.name n)))
      end)
    (Udp.take p.stack 53);
  p.stack.datagrams <- []

(*****************************************************************************)
(* The machine's device *)
(*****************************************************************************)

(* A packet from the machine. Echoes are answered for 10.0.0.1 alone. *)
let send (p : t) (s : string) : unit =
  p.host.trace ("-> " ^ describe s);
  match Ip.read s with
  | Some ip when ip.proto = Ip.icmp && ip.dst <> me -> ()
  | _ ->
      Tcp.receive p.stack s;
      names p;
      pump p

(* The next packet for the machine, waited for ms at most: the host's
 * links are read meanwhile; when none comes, the stack's clock ticks. *)
let receive (p : t) (ms : int) : string =
  let next () : string =
    match !(p.queue) with
    | s :: rest ->
        p.queue := rest;
        s
    | [] -> ""
  in
  pump p;
  if !(p.queue) = [] then begin
    p.host.wait ms;
    pump p;
    (* the stack's tick each 100 ms waited, as the machine's own
     * (Net), which waits 10 ms at a time when it has threads *)
    p.waited <- p.waited + ms;
    if !(p.queue) = [] && p.waited >= 100 then begin
      p.waited <- 0;
      Tcp.ticks p.stack;
      pump p
    end
  end;
  next ()
