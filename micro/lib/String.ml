(*s: micro/lib/String.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Strings: OCaml's String, the functions u-IX uses. get and sub check
 * their bounds.
 *)

(*s: functions [[String]] length and get *)
(* A string is a block of tag 252: its length (an int), then its bytes. *)
let length (s : string) : int = field_ s 0

let get (s : string) (i : int) : char =
  if i < 0 || i >= length s then invalid_arg "index out of bounds"
  else magic_ (byte_ s i)
(*e: functions [[String]] length and get *)

(*s: functions [[String]] make, init, and sub *)
let make (n : int) (c : char) : string =
  let s = make_string_ n in
  fill_bytes_ s 0 n (magic_ c);
  s

let init (n : int) (f : int -> char) : string =
  let s = make_string_ n in
  for i = 0 to n - 1 do set_byte_ s i (magic_ (f i)) done;
  s

let sub (s : string) (start : int) (n : int) : string =
  if start < 0 || n < 0 || start + n > length s then
    invalid_arg "String.sub"
  else
    let t = make_string_ n in
    blit_bytes_ s start t 0 n;
    t
(*e: functions [[String]] make, init, and sub *)

(*s: functions [[String]] map and iter *)
let map (f : char -> char) (s : string) : string =
  init (length s) (fun i -> f (magic_ (byte_ s i)))

let iter (f : char -> unit) (s : string) : unit =
  for i = 0 to length s - 1 do f (magic_ (byte_ s i)) done
(*e: functions [[String]] map and iter *)

(*s: functions [[String]] searching *)
let rec index_from (s : string) (i : int) (c : char) : int =
  if i == length s then raise Not_found
  else if byte_ s i == magic_ c then i
  else index_from s (i + 1) c

let index (s : string) (c : char) : int = index_from s 0 c

let contains (s : string) (c : char) : bool =
  try ignore (index s c); true with Not_found -> false
(*e: functions [[String]] searching *)

(*s: functions [[String]] prefix and suffix *)
(* OCaml's, without its labels (~prefix, ~suffix), which u-ML has not. *)
let starts_with (prefix : string) (s : string) : bool =
  length s >= length prefix && sub s 0 (length prefix) = prefix
let ends_with (suffix : string) (s : string) : bool =
  let n = length s - length suffix in
  n >= 0 && sub s n (length suffix) = suffix
(*e: functions [[String]] prefix and suffix *)

(*s: function [[String.trim]] *)
(* s without the blanks at its ends. *)
let trim (s : string) : string =
  let blank (c : char) : bool = c = ' ' || c = '\n' || c = '\t' || c = '\r' in
  let a = ref 0 in
  let b = ref (length s) in
  while !a < !b && blank (get s !a) do incr a done;
  while !b > !a && blank (get s (!b - 1)) do decr b done;
  sub s !a (!b - !a)
(*e: function [[String.trim]] *)

(*s: function [[String.split_on_char]] *)
let split_on_char (c : char) (s : string) : string list =
  let rec go (i : int) : string list =
    let j = try index_from s i c with Not_found -> -1 in
    if j < 0 then [ sub s i (length s - i) ] else sub s i (j - i) :: go (j + 1)
  in
  go 0
(*e: function [[String.split_on_char]] *)

(*s: function [[String.concat]] *)
let concat (sep : string) (l : string list) : string =
  match l with
  | [] -> ""
  | x :: rest -> List.fold_left (fun acc s -> acc ^ sep ^ s) x rest
(*e: function [[String.concat]] *)
(*e: micro/lib/String.ml *)
