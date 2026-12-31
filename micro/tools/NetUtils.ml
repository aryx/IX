(*s: micro/tools/NetUtils.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The network's utilities, commands of the shell as Utils' (Shell).
 * They are apart from Utils so that it stands on the kernel alone, and
 * a system without the network has it.
 *
 *     get example.com/a.txt | wc
 *     ping 10.0.0.1
 *
 * They are t-IX's programs of those names in C (user/get.c,
 * user/ping.c), here a function each.
 *)

(*s: functions [[NetUtils]] *)
(* The page at a URL, as t-IX's get: "example.com/a.txt",
 * "http://10.0.0.1/" or "https://...". *)
let get (n : Cap.net) (url : string) : string = Http.get n url

(* [ping n host] says whether host, by name or address, answers an echo. *)
let ping (n : Cap.net) (host : string) : string =
  if Net.ping n (Net.address n host) then host ^ " is alive"
  else host ^ ": no answer"
(*e: functions [[NetUtils]] *)
(*e: micro/tools/NetUtils.ml *)
