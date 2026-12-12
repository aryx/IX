(* The names every u-ML module uses without Stdlib.: the operators, the
 * references, the exceptions, the comparisons, the printing. The same
 * names and types as OCaml's Stdlib, so that a u-ML program runs the
 * same under OCaml.
 *
 * Most operators are the machine's instructions, declared by external.
 * u-IX has one language, and an external brings in no code from
 * another one: there is no C under u-ML and no runtime written apart.
 * The string after = names an instruction of micro-machine
 * (docs/machine.md), and Compile.prim() turns a call into that
 * instruction, inline: "add" is ADD, "field0" is LOAD 0, "io" is the
 * IO to the devices. Below the instructions there is only the machine,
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
 * others. A program should not use them. *)

type 'a option = None | Some of 'a
type 'a ref = { mutable contents : 'a }

exception Not_found
exception Failure of string
exception Invalid_argument of string
exception Exit
exception Division_by_zero
exception Match_failure of (string * int * int)
exception End_of_file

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
(* alloc_ bytes header: a block of these bytes, its header's included,
 * its fields not set: set them before anything else allocates, since
 * the collector would read them. *)
external alloc_ : int -> int -> 'a = "alloc"

(* A string of n bytes 0: its length's word, then its bytes. *)
val make_string_ : int -> string
external set_byte_ : string -> int -> int -> unit = "setbyte"
external fill_bytes_ : string -> int -> int -> int -> unit = "fill"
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

(* A line of the input, without its newline; End_of_file at its end. *)
val read_line : unit -> string

(* exit n: the machine stops, its status n. *)
val exit : int -> 'a

(* The collector of last resort, which micro-ml's image installs until
 * the kernel's: a block of these bytes does not fit, the machine
 * stops with the status 3. *)
val out_of_memory_ : int -> unit

(* The handler of last resort, which micro-ml's image installs
 * (Compile.finish): says the exception no handler caught, by the name
 * in its identity, and exits with the status 2. *)
val uncaught_ : exn -> unit

(* match_failure_ file line: what the code of a match calls when no case
 * matches: it raises Match_failure. *)
val match_failure_ : string -> int -> 'a
