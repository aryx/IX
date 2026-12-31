(*s: micro/browser/Http.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * HTTP's client, HTTP/1.0's (RFC 1945): one request on a connection,
 * and the answer ends with it, so there are no chunks to undo and no
 * length to trust:
 *
 *     GET /a/b.html HTTP/1.0          HTTP/1.0 200 OK
 *     Host: example.com               Content-Type: text/html
 *     User-Agent: u-IX                (more headers)
 *     (an empty line)                 (an empty line)
 *                                     the page, to the connection's end
 *
 * A redirection (301, 302, 303, 307, 308) is followed to its Location,
 * five times at most. A URL of https is asked of the host's end
 * instead, as a proxy's request, the whole URL after GET, on
 * 10.0.0.1's port 80: the host speaks TLS (t-IX's tiny-machine-fetch),
 * which u-IX does not.
 *
 * dropped:
 * Against t-IX's TinyBrowser/Http and Url: nothing but the language.
 * Against HTTP/1.1: connections kept for more requests, chunks,
 * compression, cookies, the methods but GET.
 *)

(*s: type [[Http.url]] *)
type url = { scheme : string; host : string; port : int; path : string }
(*e: type [[Http.url]] *)

(*****************************************************************************)
(* URLs *)
(*****************************************************************************)

(*s: function [[Http.drop]] *)
let drop (n : int) (s : string) : string = String.sub s n (String.length s - n)
(*e: function [[Http.drop]] *)

(*s: function [[Http.parse]] *)
(* [parse u]: "example.com/a", "http://example.com:8080/a" or
 * "https://..." as a URL. *)
let parse (u : string) : url =
  let scheme = if String.starts_with "https://" u then "https" else "http" in
  let rest = if String.starts_with "https://" u then drop 8 u
    else if String.starts_with "http://" u then drop 7 u else u in
  let slash = try String.index rest '/' with Not_found -> String.length rest in
  let hostport = String.sub rest 0 slash in
  let path = if slash = String.length rest then "/" else drop slash rest in
  match String.split_on_char ':' hostport with
  | [ h; p ] -> { scheme; host = h; port = int_of_string p; path }
  | _ -> { scheme; host = hostport; port = 80; path }
(*e: function [[Http.parse]] *)

(*s: function [[Http.show]] *)
let show (u : url) : string =
  u.scheme ^ "://" ^ u.host
  ^ (if u.port = 80 then "" else ":" ^ string_of_int u.port) ^ u.path
(*e: function [[Http.show]] *)

(*s: function [[Http.resolve]] *)
(* [resolve base link]: a link's URL, against the page's. *)
let rec resolve (base : url) (link : string) : url =
  match () with
  | () when String.starts_with "http://" link
            || String.starts_with "https://" link -> parse link
  | () when String.starts_with "/" link -> { base with path = link }
  | () when String.starts_with "./" link -> resolve base (drop 2 link)
  | () ->
      let p = base.path and i = ref (String.length base.path - 1) in
      while !i > 0 && String.get p !i <> '/' do decr i done;
      { base with path = String.sub p 0 (!i + 1) ^ link }
(*e: function [[Http.resolve]] *)

(*****************************************************************************)
(* Requests *)
(*****************************************************************************)

(*s: function [[Http.fetch]] *)
(* [fetch n u]: the answer to u's request, whole. *)
let fetch (n : Cap.net) (u : url) : string =
  let proxy = u.scheme = "https" in
  let c = if proxy then Net.dial n Net.host 80
    else Net.dial n (Net.address n u.host) u.port in
  let asked = if proxy then show u else u.path in
  Tcp.write c ("GET " ^ asked ^ " HTTP/1.0\r\nHost: " ^ u.host
               ^ "\r\nUser-Agent: u-IX\r\n\r\n");
  let b = Buffer.create 4096 and s = ref "x" in
  while !s <> "" do
    s := Net.read n c;
    Buffer.add_string b !s
  done;
  Tcp.close c;
  Buffer.contents b
(*e: function [[Http.fetch]] *)

(*s: function [[Http.head_end]] *)
(* [head_end a]: where the head ends: the first empty line's end, or the
 * length. *)
let head_end (a : string) : int =
  let n = String.length a and i = ref 0 and found = ref (-1) in
  while !found < 0 && !i + 3 < n do
    if String.sub a !i 4 = "\r\n\r\n" then found := !i + 4;
    incr i
  done;
  if !found < 0 then n else !found
(*e: function [[Http.head_end]] *)

(*s: function [[Http.lower]] *)
let lower (ch : char) : char =
  if ch >= 'A' && ch <= 'Z' then Char.chr (Char.code ch + 32) else ch
(*e: function [[Http.lower]] *)

(*s: function [[Http.header]] *)
(* [header head name]: a header's value in the head, its spaces removed,
 * "" when there is none; name is in lower case. *)
let header (head : string) (name : string) : string =
  let k = String.length name + 1 in
  let value = ref "" in
  String.split_on_char '\n' head |> List.iter (fun line ->
    let line = String.map (fun ch -> if ch = '\r' then ' ' else ch) line in
    if String.length line > k
       && String.map lower (String.sub line 0 k) = name ^ ":"
    then value := String.concat "" (String.split_on_char ' ' (drop k line))
  );
  !value
(*e: function [[Http.header]] *)

(*s: function [[Http.answer]] *)
(* [answer n u hops]: the answer to u, its redirections followed: its
 * status, its body, the URL it came from. *)
let rec answer (n : Cap.net) (u : url) (hops : int) : int * string * url =
  let a = fetch n u in
  let e = head_end a in
  let head = String.sub a 0 e in
  let status =
    try int_of_string (String.sub head 9 3)
    with Failure _ | Invalid_argument _ -> 0 in
  let location = header head "location" in
  if List.mem status [ 301; 302; 303; 307; 308 ] && location <> "" && hops < 5
  then answer n (resolve u location) (hops + 1)
  else (status, drop e a, u)
(*e: function [[Http.answer]] *)

(*s: function [[Http.page]] *)
(* [page n url]: the page at the URL, and the URL it came from; Failure
 * when it is not there. *)
let page (n : Cap.net) (url : string) : string * url =
  let status, body, u = answer n (parse url) 0 in
  if status <> 200 then
    failwith (url ^ (if status = 0 then ": no answer"
                     else ": HTTP's status " ^ string_of_int status));
  (body, u)
(*e: function [[Http.page]] *)

(*s: function [[Http.get]] *)
let get (n : Cap.net) (url : string) : string = fst (page n url)
(*e: function [[Http.get]] *)
(*e: micro/browser/Http.ml *)
