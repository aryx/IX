(* Http_client: getting a URL, with the three layers put together.

     "http://elm-lang.org/images/turtle.gif"
        | Url.parse
        v
     scheme http, host elm-lang.org, port 80, target /images/turtle.gif
        | Http.get, Http.request_to_string
        v
     "GET /images/turtle.gif HTTP/1.1\r\nHost: elm-lang.org\r\n..."
        | Tcp.exchange (DNS, connect, send, read until closed)
        v
     "HTTP/1.1 301 Moved Permanently\r\nLocation: https://...\r\n..."
        | Http.parse_response
        v
     status 301: again, with Url.resolve of the Location, at most
     [max_redirects] times (5; Firefox and Chrome stop at 20)

   https:// is the same request inside TLS, our own TLS 1.3
   (Tls_client.mli, Tls13.mli). The server's certificate is checked
   with the system's roots, and then the same bytes are sent,
   encrypted. A URL of another scheme is refused.
   This client blocks: the program waits, doing nothing else, until
   the answer is in. It is the simple version, fine for a file loaded
   once (mini-curl's). (ix: the playground's Http_request, the same
   request that does not block, is not here yet.)

   Where it stands: it is the top of the network's libraries, and the
   one function that most programs want of them. mini-curl is [once]
   and [prepare] with flags around them. mini-lynx and the tabs of
   mini-netscape call [fetch] for a page, its style sheets, its scripts
   and its pictures, one after the other. Under it are layers, each
   knowing only the one below:

       Url, Http          text: what to ask, what came back
       Tls_client, Tls13  https:// only: the same bytes, encrypted
       Tcp, Dns           a name to an address, a stream of bytes
       the kernel         segments, retransmissions, the network card

   others:
   A redirection followed blindly is a way to be sent anywhere, so
   every client counts them. And which method the second request uses
   is an accident of history. After a POST answered by 301 or 302, the
   browsers of the 1990s asked again with a GET, against the
   specification; the specification then gave in and added 307 and 308
   for "the same method again". Here every redirection is followed
   with a GET, 307 and 308 included, which is simpler, and wrong for
   those two.

   cs-history:
   What this stands in for is curl, which the author's playground ran
   as a program for its https:// until it had a TLS of its own. Daniel
   Stenberg took up Rafael Sagula's httpget at the end of 1996 to fetch
   currency rates for an IRC bot (it became urlget in 1997, and "curl"
   in 1998). Its library is now in nearly every phone, car and
   television. It is the most widely installed HTTP client there is,
   and what "getting a URL" means when a program that is not a browser
   does it. mini-curl (Curl) is a small one made of this module. *)

val max_redirects : int

(* the final response (whatever its status, 404 included, because the
 * caller decides), or why there is none: a URL we cannot get, a
 * network error, a response that does not parse, or too many
 * redirections *)
val get : < Cap.network; Cap.open_in; Cap.clock; .. > -> string -> (Http.response, string) result

(* the same, plus the URL that the redirections led to. With [post]
 * (its content type and body), the first request is a POST. *)
val fetch : < Cap.network; Cap.open_in; Cap.clock; .. > -> post:(string * string) option -> string -> (string * Http.response, string) result

(* one request, with no redirection followed (mini-curl without -L) *)
val once : < Cap.network; Cap.open_in; Cap.clock; .. > -> post:(string * string) option -> Url.t -> (Http.response, string) result

(* what to connect to and what to send for [url]: the host for the
 * resolver, the port, and the bytes of the request (a GET, or a POST
 * of [post], which is its content type and body). It is Error for a
 * URL that is not http:// or https:// (the message says why). *)
val prepare : post:(string * string) option -> Url.t -> (string * int * string, string) result

(* A proxy, its host and port: when set, every request goes to it, in
 * the clear, its target the whole URL (GET https://...), which the
 * proxy gets. A web page's mini-9pi has one, the page itself
 * (machine/raspberry/hosts/web/MiniQemuWeb.ml), which a browser lets fetch the
 * Internet where its board's sockets cannot; https_proxy says it to
 * mini-netscape. *)
val proxy : (string * int) option ref

(* the same, with what a request says and does besides:
 * - [said] is more headers (a script's own, a page's cookies);
 * - [keep] keeps an https:// connection open for the next request to
 *   its host (Keep_alive). This is how a browser works, since a page
 *   is a hundred requests to three hosts;
 * - with [jar], each request says the cookies kept for its URL, and
 *   the Set-Cookie of each answer is kept, a redirection's before the
 *   next request is made. *)
type options = { said : Http.header list; keep : bool; jar : Cookie_jar.t option }

(* nothing more said, the connection closed after each answer, no jar *)
val defaults : options

val fetch_with : options -> < Cap.network; Cap.open_in; Cap.clock; .. > -> post:(string * string) option -> string -> (string * Http.response, string) result
val once_with : options -> < Cap.network; Cap.open_in; Cap.clock; .. > -> post:(string * string) option -> Url.t -> (Http.response, string) result
val prepare_with : options -> post:(string * string) option -> Url.t -> (string * int * string, string) result
