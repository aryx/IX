(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Bytes: strings that may be written, the same blocks as strings.
 *)

(* Bytes are strings that may be written: the same blocks. *)
let length (b : bytes) : int = field_ b 0

let make (n : int) (c : char) : bytes = magic_ (String.make n c)

let get (b : bytes) (i : int) : char = String.get (magic_ b) i

let set (b : bytes) (i : int) (c : char) : unit =
  if lt_ i 0 || not (lt_ i (length b)) then invalid_arg "index out of bounds"
  else set_byte_ (magic_ b) i (magic_ c)

(* The n bytes from at become c. *)
let fill (b : bytes) (at : int) (n : int) (c : char) : unit =
  if lt_ at 0 || lt_ n 0 || gt_ (at + n) (length b) then
    invalid_arg "Bytes.fill"
  else fill_bytes_ (magic_ b) at n (magic_ c)

let to_string (b : bytes) : string = String.sub (magic_ b) 0 (length b)
let of_string (s : string) : bytes = magic_ (String.sub s 0 (String.length s))
