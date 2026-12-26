(*s: micro/lib/Buffer.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Buffers: OCaml's Buffer, the functions u-IX uses.
 *)

(*s: type [[Buffer.t]] *)
(* The len bytes written so far, in buf, which grows to twice its
 * length when it is full. *)
type t = { mutable buf : bytes; mutable len : int }
(*e: type [[Buffer.t]] *)

(*s: functions [[Buffer]] create and length *)
let create (n : int) : t = { buf = Bytes.make (max n 1) ' '; len = 0 }

let length (b : t) : int = b.len
(*e: functions [[Buffer]] create and length *)

(*s: function [[Buffer.grow_]] *)
(* opti: the bytes copied by Bytes.blit, where a loop copied them one by
 * one. *)
let grow_ (b : t) (more : int) : unit =
  if Bytes.length b.buf < b.len + more then begin
    let twice = min (2 * Bytes.length b.buf) max_string_ in
    let nb = Bytes.make (max (b.len + more) twice) ' ' in
    Bytes.blit b.buf 0 nb 0 b.len;
    b.buf <- nb
  end
(*e: function [[Buffer.grow_]] *)

(*s: functions [[Buffer]] add *)
let add_char (b : t) (c : char) : unit =
  grow_ b 1;
  Bytes.set b.buf b.len c;
  b.len <- b.len + 1

let add_string (b : t) (s : string) : unit =
  grow_ b (String.length s);
  Bytes.blit_string s 0 b.buf b.len (String.length s);
  b.len <- b.len + String.length s
(*e: functions [[Buffer]] add *)

(*s: function [[Buffer.contents]] *)
let contents (b : t) : string = Bytes.sub_string b.buf 0 b.len
(*e: function [[Buffer.contents]] *)
(*e: micro/lib/Buffer.ml *)
