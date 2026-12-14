(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Strings: OCaml's String, the functions u-IX uses. get and sub check
 * their bounds.
 *)

(* A string is a block of tag 252: its length (an int), then its bytes. *)
let length (s : string) : int = field_ s 0

let get (s : string) (i : int) : char =
  if lt_ i 0 || not (lt_ i (length s)) then invalid_arg "index out of bounds"
  else magic_ (byte_ s i)

let make (n : int) (c : char) : string =
  let s = make_string_ n in
  fill_bytes_ s 0 n (magic_ c);
  s

let init (n : int) (f : int -> char) : string =
  let s = make_string_ n in
  for i = 0 to n - 1 do set_byte_ s i (magic_ (f i)) done;
  s

let sub (s : string) (start : int) (n : int) : string =
  if lt_ start 0 || lt_ n 0 || lt_ (length s) (start + n) then
    invalid_arg "String.sub"
  else begin
    let t = make_string_ n in
    blit_bytes_ s start t 0 n;
    t
  end

let map (f : char -> char) (s : string) : string =
  init (length s) (fun i -> f (magic_ (byte_ s i)))

let iter (f : char -> unit) (s : string) : unit =
  for i = 0 to length s - 1 do f (magic_ (byte_ s i)) done

let rec index_from (s : string) (i : int) (c : char) : int =
  if i == length s then raise Not_found
  else if byte_ s i == magic_ c then i
  else index_from s (i + 1) c

let index (s : string) (c : char) : int = index_from s 0 c

let contains (s : string) (c : char) : bool =
  try ignore (index s c); true with Not_found -> false

let equal (a : string) (b : string) : bool = a = b

let split_on_char (c : char) (s : string) : string list =
  let rec go (i : int) : string list =
    let j = try index_from s i c with Not_found -> -1 in
    if j < 0 then [ sub s i (length s - i) ] else sub s i (j - i) :: go (j + 1)
  in
  go 0

let concat (sep : string) (l : string list) : string =
  match l with
  | [] -> ""
  | x :: rest -> List.fold_left (fun acc s -> acc ^ sep ^ s) x rest
