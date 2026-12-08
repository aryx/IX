(* The names every u-ML module uses without Stdlib.: the operators, the
 * references, the exceptions, the comparisons, the printing. The same
 * names and types as OCaml's Stdlib, so that a u-ML program runs the
 * same under OCaml.
 *
 * Most operators are the machine's instructions, declared by external
 * (Compile.prim() knows their names). The comparisons are not: = and <
 * are compare's, which walks two values as OCaml's does (the ints
 * first, then the blocks by tag, size and fields, the strings by their
 * bytes). So an int's comparison is a call; once micro-ml has types,
 * it compiles that one to an instruction.
 *
 * The names ending in _ are the library's own: the machine's ops on
 * any value (a field, a tag, a byte), for String, Bytes, Array and the
 * others. A program should not use them. *)

type 'a option = None | Some of 'a
type 'a ref = { mutable contents : 'a }

exception Not_found
exception Failure of string
exception Invalid_argument of string
exception Exit
exception Division_by_zero
exception Match_failure of (string * int * int)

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

external div_ : int -> int -> int = "div"
external mod_ : int -> int -> int = "mod"
external lt_ : 'a -> 'a -> bool = "lt"
external gt_ : 'a -> 'a -> bool = "gt"
external le_ : 'a -> 'a -> bool = "le"
external ge_ : 'a -> 'a -> bool = "ge"
external is_int_ : 'a -> bool = "isint"
external tag_ : 'a -> int = "tag"
external size_ : 'a -> int = "size"
external field_ : 'a -> int -> 'b = "getidx"
external byte_ : string -> int -> int = "getbyte"
external make_string_ : int -> string = "makestr"
external set_byte_ : string -> int -> int -> unit = "setbyte"
external io_ : int -> int -> int -> int -> int = "io"
external magic_ : 'a -> 'b = "identity"

(* Raise Division_by_zero when b is 0. *)
val ( / ) : int -> int -> int
val ( mod ) : int -> int -> int

val failwith : string -> 'a
val invalid_arg : string -> 'a

val compare : 'a -> 'a -> int
val ( = ) : 'a -> 'a -> bool
val ( <> ) : 'a -> 'a -> bool
val ( < ) : 'a -> 'a -> bool
val ( > ) : 'a -> 'a -> bool
val ( <= ) : 'a -> 'a -> bool
val ( >= ) : 'a -> 'a -> bool
val min : 'a -> 'a -> 'a
val max : 'a -> 'a -> 'a
val abs : int -> int

val fst : 'a * 'b -> 'a
val snd : 'a * 'b -> 'b
val incr : int ref -> unit
val decr : int ref -> unit
val ( ^ ) : string -> string -> string
val ( @ ) : 'a list -> 'a list -> 'a list

val string_of_int : int -> string
val int_of_string : string -> int

val print_char : char -> unit
val print_string : string -> unit
val print_int : int -> unit
val print_newline : unit -> unit
val print_endline : string -> unit

(* exit n: the machine stops, its status n. *)
val exit : int -> 'a
