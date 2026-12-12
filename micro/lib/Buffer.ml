(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Buffers: OCaml's Buffer, the functions u-IX uses.
 *)

(* The bytes written so far, in a string twice as long as needed when
 * it is full. *)
type t = { mutable buf : bytes; mutable len : int }

let create (n : int) : t = { buf = Bytes.make (max n 1) ' '; len = 0 }

let length (b : t) : int = b.len

let grow (b : t) (more : int) : unit =
  if lt_ (Bytes.length b.buf) (b.len + more) then begin
    let nb = Bytes.make (max (b.len + more) (2 * Bytes.length b.buf)) ' ' in
    for i = 0 to b.len - 1 do Bytes.set nb i (Bytes.get b.buf i) done;
    b.buf <- nb
  end

let add_char (b : t) (c : char) : unit =
  grow b 1;
  Bytes.set b.buf b.len c;
  b.len <- b.len + 1

let add_string (b : t) (s : string) : unit =
  grow b (String.length s);
  for i = 0 to String.length s - 1 do Bytes.set b.buf (b.len + i) s.[i] done;
  b.len <- b.len + String.length s

let contents (b : t) : string = String.sub (Bytes.to_string b.buf) 0 b.len
