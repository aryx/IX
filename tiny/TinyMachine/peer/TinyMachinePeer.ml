(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachinePeer.mli *)

let net_dotted a =
  string_of_int (Char.code a.[0]) ^ "." ^ string_of_int (Char.code a.[1])
  ^ "." ^ string_of_int (Char.code a.[2]) ^ "."
  ^ string_of_int (Char.code a.[3])

(*****************************************************************************)
(* A packet said (the host's: who watches the wire) *)
(*****************************************************************************)

(* For example "echo? 1, 4 bytes, from 10.0.0.2 to 10.0.0.1", or
 * "data id 1001 ack 5000, 9 bytes, from ...". *)
let net_describe p =
  if String.length p < 20 || Char.code p.[0] <> 0x45
     || KNetwork.net_sum (String.sub p 0 20) <> 0 then
    "not a packet, " ^ string_of_int (String.length p) ^ " bytes"
  else begin
    let body = String.sub p 20 (String.length p - 20) in
    let bytes data = string_of_int (String.length data) ^ " bytes" in
    let what =
      if Char.code p.[9] = KNetwork.ip_il then (
        match KNetwork.il_read body with
        | None -> "il, damaged"
        | Some ((h : KNetwork.il_header), data) ->
            (match h.ih_kind with
             | Il_sync -> "sync"
             | Il_data -> "data"
             | Il_dataquery -> "data?"
             | Il_ack -> "ack"
             | Il_query -> "query"
             | Il_state -> "state"
             | Il_close -> "close")
            ^ " id " ^ string_of_int h.ih_id ^ " ack " ^ string_of_int h.ih_ack
            ^ (if data = "" then "" else ", " ^ bytes data))
      else if Char.code p.[9] = KNetwork.ip_udp then (
        match KNetwork.udp_read (String.sub p 12 4) (String.sub p 16 4) body with
        | None -> "udp, damaged"
        | Some d ->
            "udp " ^ string_of_int d.u_sport ^ " > " ^ string_of_int d.u_dport
            ^ ", " ^ bytes d.u_data)
      else if Char.code p.[9] <> KNetwork.ip_icmp then
        "protocol " ^ string_of_int (Char.code p.[9]) ^ ", " ^ bytes body
      else (
        match KNetwork.icmp_read body with
        | None -> "icmp, damaged"
        | Some (kind, _, seq, data) ->
            (match kind with
             | KNetwork.Echo_ask -> "echo? "
             | Echo_answer -> "echo! "
             | Icmp_other n -> "icmp " ^ string_of_int n ^ " ")
            ^ string_of_int seq ^ ", " ^ bytes data) in
    what ^ ", from " ^ net_dotted (String.sub p 12 4)
    ^ " to " ^ net_dotted (String.sub p 16 4)
  end

(*****************************************************************************)
(* The peer *)
(*****************************************************************************)

let latency () = !TinyMachineDevices.rate / 200

let tick () = !TinyMachineDevices.rate / 400

(* A connection to one of the peer's own ports. After a line
 * "put name size", [taking] holds the file's name, its size and its
 * bytes so far. *)
type serving = {
  conn : KNetwork.il;
  ask : string -> (string list -> unit) -> unit;
  mutable todo : string list option;
  mutable asked : bool;
  mutable taking : (string * int * Buffer.t) option;
}

type relay = [%mli]

(* [coming] holds the bytes from the outside not yet sent as messages. *)
type relaying = {
  rconn : KNetwork.il;
  relay : relay;
  mutable coming : string;
  mutable ended : bool;
}

type outside = [%mli]

type t = {
  stack : KNetwork.net_stack;
  give : int -> string -> unit;
  said : string -> string -> unit;
  document : string -> (string list -> unit) -> unit;
  store : string -> string -> string;
  outside : outside option;
  mutable now : int;
  mutable awake : bool;
  mutable serving : serving list;
  mutable sent : int;
  mutable lost : int list;
  mutable relays : relaying list;
  mutable agreed : ((string * int * int) * relay) list;
}

let create ~give ~said ~document ~store ~outside =
  let stack =
    KNetwork.net_stack KNetwork.net_peer 5000 in
  stack.ns_ports <- [ 70 ];
  stack.ns_gate <- outside <> None;
  { stack = stack; give = give; said = said; document = document;
    store = store; outside = outside; now = 0; awake = false;
    serving = []; sent = 0;
    lost = []; relays = []; agreed = [] }

let lose p n = p.lost <- (p.sent + n) :: p.lost

let rec messages text =
  let n = String.length text in
  if n = 0 then [] else if n <= KNetwork.il_max then [ text ]
  else
    String.sub text 0 KNetwork.il_max
    :: messages
         (String.sub text KNetwork.il_max
            (n - KNetwork.il_max))

let picture text w h pixels =
  let texts = messages text in
  (string_of_int (List.length texts) ^ " " ^ string_of_int w
   ^ " " ^ string_of_int h) :: texts
  @ List.init h (fun y -> String.sub pixels (y * w) w)

(*****************************************************************************)
(* www *)
(*****************************************************************************)

let wiki_prefix = "/wiki/" and rest_prefix = "/api/rest_v1/page/html/"

(* a Wikipedia address cut in two: its host (en.wikipedia.org) and the
 * article's title, if it is one *)
let wikipedia url =
  match String.index_opt url ':' with
  | Some i
    when String.starts_with "https://" url
         || String.starts_with "http://" url ->
      let rest = String.sub url (i + 3) (String.length url - i - 3) in
      (match String.index_opt rest '/' with
       | Some j ->
           let host = String.sub rest 0 j
           and path = String.sub rest j (String.length rest - j) in
           let title p =
             String.sub path (String.length p)
               (String.length path - String.length p) in
           if not (Filename.check_suffix host ".wikipedia.org") then None
           else if String.starts_with wiki_prefix path then
             Some (host, title wiki_prefix)
           else if String.starts_with rest_prefix path then
             Some (host, title rest_prefix)
           else None
       | None -> None)
  | _ -> None

(* (what was typed as www has it: Url.absolute) *)
let www_address typed =
  let url =
    Url.absolute (fst (Url.fragment typed)) in
  match wikipedia url with
  | Some (host, title) -> "https://" ^ host ^ rest_prefix ^ title
  | None -> url

let www_picture_request line =
  match String.split_on_char ' ' line with
  | "img" :: w :: h :: address ->
      Some (match int_of_string_opt w, int_of_string_opt h with
        | Some w, Some h when w > 0 && h > 0 && w <= KNetwork.il_max ->
            (w, h, String.concat " " address)
        | _ -> (0, 0, ""))
  | "img" :: _ -> Some (0, 0, "")
  | _ -> None

let www_picture_kept url =
  let path =
    match String.index_opt url '?' with
    | Some i -> String.sub url 0 i
    | None -> url in
  let name = Filename.basename path in
  if name = "" || name.[0] = '.' || String.contains name '/' then None
  else Some name

let www_kept url =
  let engine = Url.search_engine in
  let n = String.length engine in
  match wikipedia url with
  | Some (_, title)
    when title <> "" && not (String.contains title '/')
         && title.[0] <> '.' ->
      Some (title ^ ".html")
  | _ ->
      (* a search's results, search-words.html *)
      let words =
        if String.starts_with engine url then
          String.sub url n (String.length url - n)
        else "" in
      if words = "" then www_picture_kept url
      else if String.contains words '/' then None
      else Some ("search-" ^ words ^ ".html")

let www_request line =
  Option.map www_address (Http.asked line)

let www_type name =
  match String.lowercase_ascii (Filename.extension name) with
  | ".html" | ".htm" -> "text/html; charset=utf-8"
  | ".txt" -> "text/plain"
  | ".wav" -> "audio/wav"
  | ".pdf" -> "application/pdf"
  | ".png" -> "image/png"
  | ".jpg" | ".jpeg" -> "image/jpeg"
  | _ -> "application/octet-stream"

let www_kept_response name body =
  Http.response 200 [ "Content-Type", www_type name ] body

let www_failed why =
  Http.response 502 [ "Content-Type", "text/plain" ] why

let out p packets =
  List.iter (fun packet ->
    p.sent <- p.sent + 1;
    if List.mem p.sent p.lost then p.said "x" packet
    else (p.said "<" packet; p.give (latency ()) packet)) packets

(* A connection the machine asks for to another address than the
 * peer's: the outside is asked first, and if it has a way there the
 * stack will answer that sync as that address (KNetwork's
 * gateway). So a dial to a port nothing listens on fails in the machine
 * too. *)
let gate p packet =
  match p.outside, KNetwork.ip_read "" packet with
  | Some outside, Some (proto, _, body)
    when proto = KNetwork.ip_il
         && String.sub packet 16 4 <> KNetwork.net_peer -> (
      let to_ = String.sub packet 16 4 in
      match KNetwork.il_read body with
      | Some ({ ih_kind = Il_sync; ih_sport = sport; ih_dport = dport;
                ih_ack = 0; _ }, _)
        when not (List.exists (fun (c : KNetwork.il) ->
                  c.il_me = to_ && c.il_lport = dport && c.il_rport = sport)
                  p.stack.ns_conns) -> (
          match outside.connect (net_dotted to_) dport with
          | Some relay ->
              p.stack.ns_others <- (to_, dport) :: p.stack.ns_others;
              p.agreed <- ((to_, dport, sport), relay) :: p.agreed
          | None -> ())
      | _ -> ())
  | _ -> ()

(*****************************************************************************)
(* Names: DNS *)
(*****************************************************************************)

(* A DNS query's name (RFC 1035): the labels from byte 12, each its
 * length then its bytes, up to a 0; "" when the query is cut or is an
 * answer. *)
let dns_question q =
  let rec labels i acc =
    let n = Char.code q.[i] in
    if n = 0 then String.concat "." (List.rev acc)
    else if n >= 0x40 then ""
    else labels (i + 1 + n) (String.sub q (i + 1) n :: acc) in
  if String.length q < 17 || Char.code q.[2] land 0x80 <> 0 then ""
  else try labels 12 [] with Invalid_argument _ -> ""

(* The answer: the query sent back as an answer (0x8180), with one A
 * record whose name points to the question's (c0 0c) and which lives a
 * minute; with none and "no such name" (0x8183) when there is no
 * address. *)
let dns_answer q address =
  let qd = String.sub q 12 (String.length q - 12) in
  if address = "" then
    String.sub q 0 2 ^ KNetwork.net16 0x8183 ^ KNetwork.net16 1
    ^ KNetwork.net16 0 ^ KNetwork.net16 0 ^ KNetwork.net16 0 ^ qd
  else
    String.sub q 0 2 ^ KNetwork.net16 0x8180 ^ KNetwork.net16 1
    ^ KNetwork.net16 1 ^ KNetwork.net16 0 ^ KNetwork.net16 0 ^ qd
    ^ KNetwork.net16 0xc00c ^ KNetwork.net16 1 ^ KNetwork.net16 1
    ^ KNetwork.net16 0 ^ KNetwork.net16 60 ^ KNetwork.net16 4 ^ address

(* The queries to port 53 answered, from the address they were sent
 * to: by the outside's resolver, or, on a wire alone, every name is
 * the peer's (its documents are all there is). The other datagrams
 * are dropped: nothing else here listens to UDP. *)
let names p =
  List.iter (fun (d : KNetwork.udp) ->
    let name = if d.u_dport = 53 then dns_question d.u_data else "" in
    if name <> "" then begin
      let dotted = match p.outside with
        | Some o -> o.name name
        | None -> "10.0.0.1" in
      out p [ KNetwork.udp_packet d.u_to d.u_from 53 d.u_sport
                (dns_answer d.u_data (KNetwork.net_address dotted)) ]
    end) p.stack.ns_datagrams;
  p.stack.ns_datagrams <- []

(* The outside's bytes are read 4 KB ahead at most, and cut in messages
 * while the connection has room; its end is passed on once all of them
 * are sent. *)
let relay_turn p (r : relaying) =
  let rec hear () =
    match KNetwork.il_hear r.rconn with
    | Some m -> r.relay.put m; hear ()
    | None -> () in
  hear ();
  if (not r.ended) && String.length r.coming < 4096 then (
    match r.relay.take () with
    | Some b -> r.coming <- r.coming ^ b
    | None -> r.ended <- true);
  while r.coming <> "" && KNetwork.il_room r.rconn do
    let n = min KNetwork.il_max (String.length r.coming) in
    out p [ KNetwork.il_write r.rconn (String.sub r.coming 0 n)
              p.now ];
    r.coming <- String.sub r.coming n (String.length r.coming - n)
  done;
  if r.ended && r.coming = "" then KNetwork.il_done r.rconn

(* A new connection to another address goes to its relay; one to port
 * 70 asks a document. An answer's
 * messages are sent while the connection has room, then its end. *)
let serve p =
  p.stack.ns_fresh |> List.iter (fun (conn : KNetwork.il) ->
    let key = conn.il_me, conn.il_lport, conn.il_rport in
    match List.assoc_opt key p.agreed with
    | Some relay ->
        p.agreed <- List.filter (fun (k, _) -> k <> key) p.agreed;
        p.relays <-
          { rconn = conn; relay = relay; coming = ""; ended = false }
          :: p.relays
    | None ->
        p.serving <-
          { conn = conn; ask = p.document;
            todo = None; asked = false; taking = None }
          :: p.serving);
  p.stack.ns_fresh <- [];
  List.iter (relay_turn p) p.relays;
  p.relays <-
    List.filter (fun (r : relaying) ->
      if KNetwork.il_over r.rconn then (r.relay.shut (); false)
      else true) p.relays;
  p.serving |> List.iter (fun (s : serving) ->
    if not s.asked then (
      match KNetwork.il_hear s.conn with
      | Some line -> (
          s.asked <- true;
          match String.split_on_char ' ' (String.trim line) with
          | [ "put"; name; size ]
            when s.conn.il_lport = 70 && int_of_string_opt size <> None ->
              s.taking <- Some (name, int_of_string size, Buffer.create 1024)
          | _ -> s.ask (String.trim line) (fun l -> s.todo <- Some l))
      | None -> ());
    (* a file being put: its messages taken until its size, then kept
     * by the host, and the answer a line, ok or why not *)
    (match s.taking with
     | Some (name, size, b) ->
         let rec take () =
           if Buffer.length b < size then
             match KNetwork.il_hear s.conn with
             | Some m -> Buffer.add_string b m; take ()
             | None -> () in
         take ();
         if Buffer.length b >= size then begin
           s.taking <- None;
           let why = p.store name (Buffer.contents b) in
           s.todo <- Some [ (if why = "" then "ok" else why) ^ "\n" ]
         end
     | None -> ());
    let rec push () =
      match s.todo with
      | Some (m :: rest) when KNetwork.il_room s.conn ->
          s.todo <- Some rest;
          out p [ KNetwork.il_write s.conn m p.now ];
          push ()
      | Some [] -> KNetwork.il_done s.conn
      | _ -> () in
    push ());
  p.serving <-
    List.filter (fun (s : serving) ->
      not (KNetwork.il_over s.conn || s.todo = Some []))
      p.serving

(* The peer's clock runs only while there is a connection. *)
let poll p =
  serve p;
  if (not p.awake) && p.stack.ns_conns <> [] then
    (p.awake <- true; p.give (tick ()) "")

let send p packet =
  if packet = "" then begin
    p.awake <- false;
    p.now <- p.now + 1;
    out p (KNetwork.net_tick p.stack p.now)
  end
  else (
    p.said ">" packet;
    gate p packet;
    out p (fst (KNetwork.net_input p.stack p.now packet));
    names p);
  poll p

let dial p port relay =
  let conn, sync =
    KNetwork.net_dial p.stack KNetwork.net_machine port
      p.now in
  out p [ sync ];
  p.relays <-
    { rconn = conn; relay = relay; coming = ""; ended = false } :: p.relays;
  poll p
