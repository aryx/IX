(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Stdlib.mli *)

external raise : exn -> 'a = "%raise"
external ( = ) : 'a -> 'a -> bool = "%eq"
external ( <> ) : 'a -> 'a -> bool = "%neq"
external ( < ) : 'a -> 'a -> bool = "%lt"
external ( > ) : 'a -> 'a -> bool = "%gt"
external ( <= ) : 'a -> 'a -> bool = "%le"
external ( >= ) : 'a -> 'a -> bool = "%ge"
external ( == ) : 'a -> 'a -> bool = "%physeq"
external ( != ) : 'a -> 'a -> bool = "%physneq"
external compare : 'a -> 'a -> int = "ml_compare"
external not : bool -> bool = "%not"
external ( ~- ) : int -> int = "%neg"
external ( + ) : int -> int -> int = "%add"
external ( - ) : int -> int -> int = "%sub"
external ( * ) : int -> int -> int = "%mul"
(* (the machine's divide, which gives 0 for a divisor 0: ( / ) and
 * ( mod ) below raise Division_by_zero first, as OCaml's do) *)
external machine_div : int -> int -> int = "%div"
external machine_mod : int -> int -> int = "%mod"
external ( land ) : int -> int -> int = "%and"
external ( lor ) : int -> int -> int = "%or"
external ( lxor ) : int -> int -> int = "%xor"
external ( lsl ) : int -> int -> int = "%lsl"
external ( lsr ) : int -> int -> int = "%lsr"
external ( asr ) : int -> int -> int = "%asr"
external lnot : int -> int = "%lnot"
(* OCaml's: a block of one field, as %ref makes it, which r.contents and
 * { contents = x } name (tiny-ml's type checker matches on them) *)
type 'a ref = { mutable contents : 'a }
external ref : 'a -> 'a ref = "%ref"
external ( ! ) : 'a ref -> 'a = "%field0"
external ( := ) : 'a ref -> 'a -> unit = "%setfield0"
external fst : 'a * 'b -> 'a = "%field0"
external snd : 'a * 'b -> 'b = "%field1"
external ignore : 'a -> unit = "%ignore"
external int_of_char : char -> int = "%identity"
external char_of_int : int -> char = "%identity"
external ( ^ ) : string -> string -> string = "ml_concat"
external string_of_int : int -> string = "ml_string_of_int"
external print_string : string -> unit = "ml_print_string"
external print_char : char -> unit = "ml_print_char"
external print_newline : unit -> unit = "ml_print_newline"
external exit : int -> 'a = "ml_exit"

(* (a string's length and bytes, for int_of_string_opt: String is a
 * module after this one, and s.[i] is String.get) *)
external stdlib_length : string -> int = "ml_string_length"
external stdlib_get : string -> int -> char = "ml_string_get"

type 'a option = None | Some of 'a
(* tiny-kernel's descriptor itself, no buffer of ours: In_channel reads
 * it by the kernel's call, Out_channel writes it *)
type in_channel = int
type out_channel = int
exception Match_failure
exception Not_found
exception Failure of string
exception Invalid_argument of string
exception Exit
exception Division_by_zero

let ( / ) a b = if b = 0 then raise Division_by_zero else machine_div a b
let ( mod ) a b = if b = 0 then raise Division_by_zero else machine_mod a b

let failwith s = raise (Failure s)
let invalid_arg s = raise (Invalid_argument s)
let string_of_bool b = if b then "true" else "false"
let print_int n = print_string (string_of_int n)
let print_endline s = print_string s; print_char '\n'
let incr r = r := !r + 1
let decr r = r := !r - 1
let succ n = n + 1
let pred n = n - 1
let abs n = if n < 0 then - n else n
let min a b = if a <= b then a else b
let max a b = if a >= b then a else b
let ( |> ) x f = f x
(* an integer's range on tiny-machine: 31 bits *)
let max_int = 1073741823
let min_int = - max_int - 1
(* l1's elements, then l2's: a frame an element for l1's first 1,000,
 * then the rest reversed, then reversed onto l2, so that a list of any
 * length is joined in a bounded stack (as OCaml 5's @: tiny-kernel's lk
 * joins a program's lines, bugs/ix.md), where most are short and cost
 * no more than a frame each. old:
 *     let rec ( @ ) l1 l2 = match l1 with [] -> l2 | x :: l -> x :: (l @ l2)
 * a frame an element of l1 *)
let ( @ ) l1 l2 =
  let rec rev_onto acc l = match l with [] -> acc | x :: r -> rev_onto (x :: acc) r in
  let rec go depth l =
    match l with
    | [] -> l2
    | x :: r ->
        if depth = 1000 then rev_onto l2 (rev_onto [] l)
        else x :: go (depth + 1) r in
  go 0 l1

(* a number, with its sign: decimal, or hexadecimal after 0x
 * (OCaml's reads 0o, 0b and 1_000 too) *)
let int_of_string_opt s =
  let n = stdlib_length s in
  let neg = n > 1 && stdlib_get s 0 = '-' in
  let i = if neg then 1 else 0 in
  let hex = n > i + 2 && stdlib_get s i = '0' && stdlib_get s (i + 1) = 'x' in
  let base = if hex then 16 else 10 in
  let digit c =
    if c >= '0' && c <= '9' then int_of_char c - 48
    else if hex && c >= 'a' && c <= 'f' then int_of_char c - 87
    else if hex && c >= 'A' && c <= 'F' then int_of_char c - 55
    else -1 in
  let rec go i acc =
    if i >= n then Some acc
    else
      let d = digit (stdlib_get s i) in
      if d < 0 then None else go (i + 1) ((acc * base) + d) in
  if n = i then None
  else
    match go (if hex then i + 2 else i) 0 with
    | Some v -> Some (if neg then - v else v)
    | None -> None
let int_of_string s =
  match int_of_string_opt s with Some n -> n | None -> failwith "int_of_string"
