(*s: micro/lib/Bytes.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Bytes: strings that may be written, the same blocks as strings.
 *)

(*s: functions [[Bytes]] basic operations *)
let length (b : bytes) : int = field_ b 0

let make (n : int) (c : char) : bytes = magic_ (String.make n c)

let get (b : bytes) (i : int) : char = String.get (magic_ b) i

let set (b : bytes) (i : int) (c : char) : unit =
  if i < 0 || i >= length b then invalid_arg "index out of bounds"
  else set_byte_ (magic_ b) i (magic_ c)
(*e: functions [[Bytes]] basic operations *)

(*s: functions [[Bytes]] fill and blit *)
(* The n bytes from at become c. *)
let fill (b : bytes) (at : int) (n : int) (c : char) : unit =
  if at < 0 || n < 0 || at > length b - n then
    invalid_arg "Bytes.fill"
  else fill_bytes_ (magic_ b) at n (magic_ c)

(*s: function [[Bytes.fill_rows]] *)
(* u-IX's own, not in OCaml's Bytes: n bytes become c in each of the rows,
 * the first from at, each stride bytes after the one before; n is at
 * most 4095. *)
let fill_rows (b : bytes) (at : int) (n : int) (rows : int) (stride : int)
    (c : char) : unit =
  if at < 0 || n < 0 || n > 0xfff || rows < 1 || stride < n
     || at > length b - n
     || rows - 1 > (length b - n - at) / max 1 stride then
    invalid_arg "Bytes.fill_rows"
  else
    let _ =
      io_ 10 ((rows lsl 12) lor n) ((stride lsl 8) lor magic_ c)
        (addr_ b + 4 + at)
    in
    ()
(*e: function [[Bytes.fill_rows]] *)

(* The n bytes of a from i copied to b from j; a may be b. *)
let blit (a : bytes) (i : int) (b : bytes) (j : int) (n : int) : unit =
  if i < 0 || j < 0 || n < 0 || i > length a - n || j > length b - n then
    invalid_arg "Bytes.blit"
  else blit_bytes_ (magic_ a) i (magic_ b) j n
(*e: functions [[Bytes]] fill and blit *)

(*s: functions [[Bytes]] and strings *)
let to_string (b : bytes) : string = String.sub (magic_ b) 0 (length b)
let of_string (s : string) : bytes = magic_ (String.sub s 0 (String.length s))

let blit_string (a : string) (i : int) (b : bytes) (j : int) (n : int) : unit =
  blit (magic_ a) i b j n

let sub_string (b : bytes) (i : int) (n : int) : string =
  String.sub (magic_ b) i n
(*e: functions [[Bytes]] and strings *)
(*e: micro/lib/Bytes.ml *)
