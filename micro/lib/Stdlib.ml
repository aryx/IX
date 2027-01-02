(*s: micro/lib/Stdlib.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The names every u-ML module uses without Stdlib.: the operators, the
 * references, the exceptions, the comparisons, the printing. The same
 * names and types as OCaml's Stdlib, so that a u-ML program runs the
 * same under OCaml.
 *
 * Most operators are the machine's instructions, declared by external.
 * u-IX has one language, and an external brings in no code from
 * another one: there is no C under u-ML and no runtime written apart.
 * The string after = names an instruction of micro-machine
 * (docs/machine.md), and Prims.prim() turns a call into that
 * instruction, inline: "add" is ADD, "field0" is LOAD 0, "io" is a
 * device's call. Below the instructions there is only the machine,
 * which micro-machine emulates on the host as TinyMachine does t-IX's
 * CPU. OCaml reads these declarations too, but only to type-check this
 * library (ocaml_check.sh): it never links them, "add" being no C
 * symbol. An external used without all its arguments, (+) given to
 * List.fold_left, becomes a small function around the instruction.
 *
 * The comparisons are not instructions: = and < are compare's, which
 * walks two values as OCaml's does (the ints first, then the blocks by
 * tag, size and fields, the strings by their bytes). When the checker
 * finds that both sides are ints, chars or bools, it calls the ==, !=,
 * lt_, gt_, le_ or ge_ below instead, which are instructions.
 *
 * The names ending in _ are the library's own: the machine's ops on
 * any value (a field, a tag, a byte), for String, Bytes, Array and the
 * others. A program should not use them.
 *
 * dropped:
 * Against OCaml's Stdlib: the channels (stdout, stderr, open_in,
 * output_string...), print_* writing to the console and read_line
 * reading it; the floats and printf, as language.md says.
 *)

(*****************************************************************************)
(* The types and the exceptions *)
(*****************************************************************************)

(*s: types [[Stdlib]] *)
type 'a option = None | Some of 'a

type 'a ref = { mutable contents : 'a }
(*e: types [[Stdlib]] *)

(*s: exceptions [[Stdlib]] *)
exception Not_found
exception Failure of string
exception Invalid_argument of string
exception Exit
exception Division_by_zero
exception Stack_overflow
exception Match_failure of (string * int * int)
exception End_of_file
(*e: exceptions [[Stdlib]] *)

(*****************************************************************************)
(* The operators that are instructions *)
(*****************************************************************************)

(*s: externals [[Stdlib]] operators *)
external ( + ) : int -> int -> int = "add"
external ( - ) : int -> int -> int = "sub"
external ( * ) : int -> int -> int = "mul"
external ( ~- ) : int -> int = "neg"
external ( land ) : int -> int -> int = "land"
external ( lor ) : int -> int -> int = "lor"
external ( lxor ) : int -> int -> int = "lxor"
external ( lsl ) : int -> int -> int = "lsl"
external ( lsr ) : int -> int -> int = "lsr"
external ( asr ) : int -> int -> int = "asr"
external ( == ) : 'a -> 'a -> bool = "eq"
external ( != ) : 'a -> 'a -> bool = "ne"
external not : bool -> bool = "not"
external ( ! ) : 'a ref -> 'a = "field0"
external ( := ) : 'a ref -> 'a -> unit = "setfield0"
external ref : 'a -> 'a ref = "makeref"
external raise : exn -> 'a = "raise"
external ignore : 'a -> unit = "identity"
(* For OCaml, which checks this library: micro-ml's parser makes them
 * an if before any name is looked up. *)
external ( && ) : bool -> bool -> bool = "%sequand"
external ( || ) : bool -> bool -> bool = "%sequor"
(*e: externals [[Stdlib]] operators *)

(*****************************************************************************)
(* The builtins, the library's own *)
(*****************************************************************************)

(*s: externals [[Stdlib]] builtins *)
(* The instructions on ints as words, and on blocks. *)
external div_ : int -> int -> int = "div"
external mod_ : int -> int -> int = "mod"
(*x: externals [[Stdlib]] builtins *)
external lt_ : 'a -> 'a -> bool = "lt"
external gt_ : 'a -> 'a -> bool = "gt"
external le_ : 'a -> 'a -> bool = "le"
external ge_ : 'a -> 'a -> bool = "ge"
(*x: externals [[Stdlib]] builtins *)
external is_int_ : 'a -> bool = "isint"
external tag_ : 'a -> int = "tag"
external size_ : 'a -> int = "size"
external field_ : 'a -> int -> 'b = "getidx"
external byte_ : string -> int -> int = "getbyte"
(*x: externals [[Stdlib]] builtins *)
(* alloc_ bytes header: a block of these bytes, its header's included,
 * its fields not set: set them before anything else allocates, since
 * the collector would read them. *)
external alloc_ : int -> int -> 'a = "alloc"
external set_field_ : 'a -> int -> 'b -> unit = "setidx"
external set_byte_ : string -> int -> int -> unit = "setbyte"
external addr_ : 'a -> int = "addr"
external poke_ : int -> int -> unit = "poke"
(*x: externals [[Stdlib]] builtins *)
external io_ : int -> int -> int -> int -> int = "io"
(*x: externals [[Stdlib]] builtins *)
(* a primitive of its own, though it compiles as identity does, so
 * that kernel/analyze.dl can tell who uses it *)
external magic_ : 'a -> 'b = "magic"
(*e: externals [[Stdlib]] builtins *)

(*s: functions [[Stdlib]] kind of a block *)
(* A block's tag says what it is: 252 a string, 247 a closure. *)
let is_string_ (x : 'a) : bool = tag_ x == 252
let is_closure_ (x : 'a) : bool = tag_ x == 247
(*e: functions [[Stdlib]] kind of a block *)

(*s: function [[Stdlib.match_failure_]] *)
(* What the code of a match calls when no case matches. *)
let match_failure_ (file : string) (line : int) : 'a =
  raise (Match_failure (file, line, 0))
(*e: function [[Stdlib.match_failure_]] *)

(*s: constants [[Stdlib]] sizes *)
(* The most words a block has: past it, its header would not fit in the
 * 30 bits, one of them the sign, that the collector reads (Mem.peek).
 * And the most bytes a string has, its length a word of the block. *)
let max_block_ : int = 0x7ffff
let max_string_ : int = 2097144
(*e: constants [[Stdlib]] sizes *)

(*s: function [[Stdlib.make_string_]] *)
(* A string of n bytes, not set but for its last word's, which has the
 * bytes past the length, always 0: its length's word, then its bytes. *)
let make_string_ (n : int) : string =
  if lt_ n 0 || lt_ max_string_ n then
    raise (Invalid_argument "a string's length");
  let w = (n + 3) lsr 2 in
  let s = alloc_ (4 * (w + 2)) (((w + 1) lsl 10) lor 252 (* a string *)) in
  set_field_ s 0 n;
  if gt_ w 0 then poke_ (addr_ s + (4 * w)) 0;
  s
(*e: function [[Stdlib.make_string_]] *)

(*s: constant [[Stdlib.many_]] *)
(* The bytes from which the machine's copier (devices 8 and 9) is asked
 * to copy or to fill: fewer are done here, by a loop, sooner than it is
 * asked. *)
let many_ : int = 16
(*e: constant [[Stdlib.many_]] *)

(*s: function [[Stdlib.blit_bytes_]] *)
(* blit_bytes_ a i b j n: the n bytes of a from i copied to b from j. *)
let blit_bytes_ (a : string) (i : int) (b : string) (j : int) (n : int) : unit =
  if lt_ n many_ && (not (a == b) || le_ j i) then
    let d = i - j in
    for k = j to j + n - 1 do set_byte_ b k (byte_ a (k + d)) done
  else let _ = io_ 8 n (addr_ a + 4 + i) (addr_ b + 4 + j) in ()
(*e: function [[Stdlib.blit_bytes_]] *)

(*s: function [[Stdlib.fill_bytes_]] *)
(* fill_bytes_ b i n c: the n bytes of b from i become c. *)
let fill_bytes_ (b : string) (i : int) (n : int) (c : int) : unit =
  if lt_ n many_ then for k = i to i + n - 1 do set_byte_ b k c done
  else let _ = io_ 9 n c (addr_ b + 4 + i) in ()
(*e: function [[Stdlib.fill_bytes_]] *)

(*****************************************************************************)
(* Division and errors *)
(*****************************************************************************)

(*s: functions [[Stdlib]] division *)
let ( / ) (a : int) (b : int) : int =
  if b == 0 then raise Division_by_zero else div_ a b

let ( mod ) (a : int) (b : int) : int =
  if b == 0 then raise Division_by_zero else mod_ a b
(*e: functions [[Stdlib]] division *)

(*s: functions [[Stdlib]] raising an exception *)
let failwith (s : string) : 'a = raise (Failure s)
let invalid_arg (s : string) : 'a = raise (Invalid_argument s)
(*e: functions [[Stdlib]] raising an exception *)

(*s: function [[Stdlib.exn_name]] *)
(* [exn_name e]: the exception's name, "Not_found", from its identity. *)
let exn_name (e : exn) : string = field_ e 0
(*e: function [[Stdlib.exn_name]] *)

(*****************************************************************************)
(* Comparisons *)
(*****************************************************************************)

(*s: function [[Stdlib.differ_]] *)
(* The first index from i where a and b differ, n if none is below n. *)
let rec differ_ (a : string) (b : string) (i : int) (n : int) : int =
  if i == n then n
  else if byte_ a i == byte_ b i then differ_ a b (i + 1) n
  else i
(*e: function [[Stdlib.differ_]] *)

(*s: function [[Stdlib.compare_bytes]] *)
let compare_bytes (a : string) (b : string) : int =
  let la = field_ a 0 and lb = field_ b 0 in
  let n = if lt_ la lb then la else lb in
  let i = differ_ a b 0 n in
  if i == n then (if la == lb then 0 else if lt_ la lb then -1 else 1)
  else if lt_ (byte_ a i) (byte_ b i) then -1
  else 1
(*e: function [[Stdlib.compare_bytes]] *)

(*s: functions [[Stdlib.compare]] *)
(* OCaml's order: the ints first, by value; then the blocks, by tag,
 * then by size, then field by field; strings by their bytes. *)
let rec compare (a : 'a) (b : 'a) : int =
  match () with
  | _ when a == b -> 0
  | _ when is_int_ a && is_int_ b -> if lt_ a b then -1 else 1
  | _ when is_int_ a -> -1
  | _ when is_int_ b -> 1
  | _ when is_string_ a && is_string_ b -> compare_bytes (magic_ a) (magic_ b)
  | _ when is_closure_ a -> invalid_arg "compare: functional value"
  | _ when tag_ a != tag_ b -> if lt_ (tag_ a) (tag_ b) then -1 else 1
  | _ when size_ a != size_ b -> if lt_ (size_ a) (size_ b) then -1 else 1
  | _ -> compare_fields_ a b 0

and compare_fields_ (a : 'a) (b : 'a) (i : int) : int =
  if i == size_ a then 0
  else
    let c = compare (field_ a i) (field_ b i) in
    if c == 0 then compare_fields_ a b (i + 1) else c
(*e: functions [[Stdlib.compare]] *)

(*s: function [[Stdlib.(=)]] *)
(* opti: two strings of different lengths are told apart without a look
 * at their bytes, or by their first byte without a loop, and an int
 * from anything at once.
 * old: compare a b == 0 *)
let ( = ) (a : 'a) (b : 'a) : bool =
  if a == b then true
  else if is_int_ a || is_int_ b then false
  else if is_string_ a && is_string_ b then
    let n = field_ a 0 in
    n == field_ b 0
    && (n == 0
        || byte_ (magic_ a) 0 == byte_ (magic_ b) 0
           && differ_ (magic_ a) (magic_ b) 1 n == n)
  else compare a b == 0
(*e: function [[Stdlib.(=)]] *)

(*s: functions [[Stdlib]] other comparisons *)
let ( <> ) (a : 'a) (b : 'a) : bool = not (a = b)
let ( < ) (a : 'a) (b : 'a) : bool = lt_ (compare a b) 0
let ( > ) (a : 'a) (b : 'a) : bool = lt_ 0 (compare a b)
let ( <= ) (a : 'a) (b : 'a) : bool = not (lt_ 0 (compare a b))
let ( >= ) (a : 'a) (b : 'a) : bool = not (lt_ (compare a b) 0)
(*x: functions [[Stdlib]] other comparisons *)
let min (a : 'a) (b : 'a) : 'a = if a <= b then a else b
let max (a : 'a) (b : 'a) : 'a = if a >= b then a else b
let abs (n : int) : int = if n < 0 then -n else n
(*e: functions [[Stdlib]] other comparisons *)

(*****************************************************************************)
(* Pairs, references, strings and lists *)
(*****************************************************************************)

(*s: functions [[Stdlib]] pairs and references *)
let fst ((a, _) : 'a * 'b) : 'a = a
let snd ((_, b) : 'a * 'b) : 'b = b
let incr (r : int ref) : unit = r := !r + 1
let decr (r : int ref) : unit = r := !r - 1
(*e: functions [[Stdlib]] pairs and references *)

(*s: function [[Stdlib.(^)]] *)
let ( ^ ) (a : string) (b : string) : string =
  let la = field_ a 0 and lb = field_ b 0 in
  let s = make_string_ (la + lb) in
  blit_bytes_ a 0 s 0 la;
  blit_bytes_ b 0 s la lb;
  s
(*e: function [[Stdlib.(^)]] *)

(*s: function [[Stdlib.(@)]] *)
let rec ( @ ) (a : 'a list) (b : 'a list) : 'a list =
  match a with [] -> b | x :: rest -> x :: (rest @ b)
(*e: function [[Stdlib.(@)]] *)

(*s: function [[Stdlib.(|>)]] *)
(* x |> f is f x. Its uses are calls: the parser makes x |> g a the
 * call g a x, so this value is only OCaml's. *)
let ( |> ) (x : 'a) (f : 'a -> 'b) : 'b = f x
(*e: function [[Stdlib.(|>)]] *)

(*****************************************************************************)
(* Ints as strings *)
(*****************************************************************************)

(*s: constant [[Stdlib.max_digits_]] *)
(* The characters of the longest integer, -536870912. *)
let max_digits_ : int = 10
(*e: constant [[Stdlib.max_digits_]] *)

(*s: function [[Stdlib.string_of_int]] *)
let string_of_int (n : int) : string =
  let digits = make_string_ max_digits_ in
  (* below 0, since -n would not fit for the smallest integer *)
  let i = ref max_digits_ and m = ref (if n < 0 then n else -n) in
  if n == 0 then begin
    decr i;
    set_byte_ digits !i (magic_ '0')
  end;
  while !m < 0 do
    decr i;
    set_byte_ digits !i (magic_ '0' - mod_ !m 10);
    m := div_ !m 10
  done;
  if n < 0 then begin
    decr i;
    set_byte_ digits !i (magic_ '-')
  end;
  let s = make_string_ (max_digits_ - !i) in
  blit_bytes_ digits !i s 0 (max_digits_ - !i);
  s
(*e: function [[Stdlib.string_of_int]] *)

(*s: function [[Stdlib.int_of_string]] *)
let int_of_string (s : string) : int =
  let n = field_ s 0 in
  let neg = n > 0 && byte_ s 0 == magic_ '-' in
  let start = if neg then 1 else 0 in
  if start == n then failwith "int_of_string";
  let v = ref 0 in
  for i = start to n - 1 do
    let c = byte_ s i in
    if c < magic_ '0' || c > magic_ '9' then failwith "int_of_string";
    v := (!v * 10) + c - magic_ '0'
  done;
  if neg then - !v else !v
(*e: function [[Stdlib.int_of_string]] *)

(*****************************************************************************)
(* The console *)
(*****************************************************************************)

(*s: functions [[Stdlib]] printing *)
(* The console is the machine's device 0: io_ 0 0 n stops the machine
 * with the status n, io_ 0 1 c writes the byte c, io_ 0 2 reads a byte
 * (-1 at the input's end). *)
let print_char (c : char) : unit = ignore (io_ 0 1 (magic_ c) 0)

let print_string (s : string) : unit =
  for i = 0 to field_ s 0 - 1 do ignore (io_ 0 1 (byte_ s i) 0) done

let print_int (n : int) : unit = print_string (string_of_int n)
let print_newline () : unit = print_char '\n'
let print_endline (s : string) : unit = print_string s; print_newline ()
(*e: functions [[Stdlib]] printing *)

(*s: functions [[Stdlib]] helpers of read line *)
(* A line's bytes, the last first, until a newline or the input's end. *)
let rec read_bytes_ (acc : int list) (n : int) : int list * int =
  let c = io_ 0 2 0 0 in
  if c == 10 || c == -1 then (acc, n) else read_bytes_ (c :: acc) (n + 1)

let rec fill_ (s : string) (i : int) (cs : int list) : string =
  match cs with [] -> s | c :: rest -> set_byte_ s i c; fill_ s (i - 1) rest
(*e: functions [[Stdlib]] helpers of read line *)

(*s: function [[Stdlib.read_line]] *)
(* A line of the input, without its newline; End_of_file at its end. *)
let read_line () : string =
  let c = io_ 0 2 0 0 in
  if c == -1 then raise End_of_file;
  let cs, n = if c == 10 then ([], 0) else read_bytes_ [ c ] 1 in
  fill_ (make_string_ n) (n - 1) cs
(*e: function [[Stdlib.read_line]] *)

(*s: function [[Stdlib.exit]] *)
(* The machine stops, its status n. *)
let exit (n : int) : 'a = magic_ (io_ 0 0 n 0)
(*e: function [[Stdlib.exit]] *)

(*****************************************************************************)
(* The last resorts *)
(*****************************************************************************)

(*s: function [[Stdlib.out_of_memory_]] *)
(* The collector of last resort, which micro-ml's image installs until
 * the kernel's: a block of these bytes does not fit, the machine
 * stops with the status 3. *)
let out_of_memory_ (_ : int) : unit =
  print_string "out of memory\n";
  exit 3
(*e: function [[Stdlib.out_of_memory_]] *)

(*s: function [[Stdlib.uncaught_]] *)
(* The handler of last resort, which micro-ml's image installs
 * (Compile.finish): says the exception no handler caught, by the name
 * in its identity, and exits with the status 2. *)
let uncaught_ (e : exn) : unit =
  print_string ("uncaught exception " ^ field_ e 0 ^ "\n");
  exit 2
(*e: function [[Stdlib.uncaught_]] *)
(*e: micro/lib/Stdlib.ml *)
