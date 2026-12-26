(*s: micro/machine/hosts/unix/Network.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The machine's network on Unix (micro/docs/machine.md's device 5):
 * the host's end of the wire (../../peer/Peer.ml) given Unix's means.
 * - -net-out: a connection that u-IX opens is relayed to a socket of
 *   this host's, to the same address and port;
 * - -net dir: every request to a port 80 is answered from the
 *   directory's files instead, and every name is 10.0.0.1, for tests
 *   that need no Internet;
 * - https: a proxy's request to 10.0.0.1:80 is fetched by t-IX's
 *   tiny-machine-fetch, which links ix's TLS and HTTP;
 * - -net-trace: each packet said on stderr.
 *)

(*s: constant [[Network.sockets]] *)
(* The sockets relayed, which wait() watches. *)
let sockets : Unix.file_descr list ref = ref []
(*e: constant [[Network.sockets]] *)

(*s: function [[Network.link]] *)
let link (fd : Unix.file_descr) : Peer.link =
  let ended = ref false and closed = ref false in
  let buf = Bytes.create 4096 in
  sockets := fd :: !sockets;
  { write = (fun s ->
      try ignore (Unix.write_substring fd s 0 (String.length s))
      with Unix.Unix_error _ -> ended := true);
    read = (fun () ->
      if !ended || !closed then ""
      else
        match Unix.select [ fd ] [] [] 0.0 with
        | [], _, _ -> ""
        | _ -> (
            try
              let n = Unix.read fd buf 0 (Bytes.length buf) in
              if n = 0 then ended := true;
              Bytes.sub_string buf 0 n
            with Unix.Unix_error _ -> ended := true; ""));
    ended = (fun () -> !ended);
    shut = (fun () ->
      try Unix.shutdown fd Unix.SHUTDOWN_SEND with Unix.Unix_error _ -> ());
    close = (fun () ->
      if not !closed then (
        closed := true;
        sockets := List.filter (fun s -> s <> fd) !sockets;
        Unix.close fd)) }
(*e: function [[Network.link]] *)

(*s: function [[Network.dial]] *)
(* A connection to address:port, tried for five seconds. *)
let dial (address : string) (port : int) : Peer.link option =
  let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  try
    Unix.set_nonblock fd;
    let a = Unix.ADDR_INET (Unix.inet_addr_of_string address, port) in
    (try Unix.connect fd a
     with Unix.Unix_error (Unix.EINPROGRESS, _, _) -> ());
    match Unix.select [] [ fd ] [] 5.0 with
    | _, [ _ ], _ when Unix.getsockopt_error fd = None ->
        Unix.clear_nonblock fd;
        Some (link fd)
    | _ -> Unix.close fd; None
  with Unix.Unix_error _ -> Unix.close fd; None
(*e: function [[Network.dial]] *)

(*s: function [[Network.name]] *)
let name (n : string) : string =
  match Unix.getaddrinfo n "" [ Unix.AI_FAMILY Unix.PF_INET ] with
  | { ai_addr = Unix.ADDR_INET (a, _); _ } :: _ -> Unix.string_of_inet_addr a
  | _ -> ""
(*e: function [[Network.name]] *)

(*s: function [[Network.fetch]] *)
(* tiny-machine-fetch, beside t-IX's tiny-machine: by dune's name in
 * its build directory, else installed beside this program. *)
let fetch (url : string) : string =
  let dir = Filename.dirname Sys.executable_name in
  let prog =
    if Filename.check_suffix Sys.executable_name ".exe" then
      Filename.concat dir "../../../../tiny/TinyMachine/hosts/unix/TinyMachineFetch.exe"
    else Filename.concat dir "tiny-machine-fetch"
  in
  try
    let out, into = Unix.pipe ~cloexec:true () in
    let pid = Unix.create_process prog [| prog; url |] Unix.stdin into
        Unix.stderr in
    Unix.close into;
    let ic = Unix.in_channel_of_descr out in
    let s = In_channel.input_all ic in
    close_in ic;
    match snd (Unix.waitpid [] pid) with
    | Unix.WEXITED 0 -> s
    | _ -> ""
  with Unix.Unix_error _ | Sys_error _ -> ""
(*e: function [[Network.fetch]] *)

(*s: function [[Network.wait]] *)
let wait (ms : int) : unit =
  let t = float_of_int ms /. 1000. in
  try
    if !sockets = [] then Unix.sleepf t
    else ignore (Unix.select !sockets [] [] t)
  with Unix.Unix_error (Unix.EINTR, _, _) -> ()
(*e: function [[Network.wait]] *)

(*s: function [[Network.kept_in]] *)
(* [kept_in dir file]: the file of dir (-net dir), None if none. *)
let kept_in (dir : string) (file : string) : string option =
  let path = Filename.concat dir file in
  if dir <> "" && Sys.file_exists path then
    Some (In_channel.with_open_bin path In_channel.input_all)
  else None
(*e: function [[Network.kept_in]] *)

(*s: function [[Network.attach]] *)
(* m's device 5, its other end as the options say: dir (-net dir, ""
 * for none), out (-net-out), trace (-net-trace). *)
let attach (m : Machine.t) (dir : string) (out : bool) (trace : bool) : unit =
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let host : Peer.host =
    { dial; fetch; wait; kept = kept_in dir; out; keeps = dir <> "";
      name = (if dir <> "" then fun _ -> "10.0.0.1" else name);
      trace = (if trace then prerr_endline else fun _ -> ()) }
  in
  let p = Peer.create host in
  m.send <- Peer.send p;
  m.receive <- Peer.receive p
(*e: function [[Network.attach]] *)
(*e: micro/machine/hosts/unix/Network.ml *)
