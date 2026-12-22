(* OCaml's Bigarray, written again small for mini-ml (dune's programs
 * have OCaml's): a one-dimensional array of chars or of int32s, the C
 * layout, and nothing else. It is the way past a block's largest size:
 * on 32 bits a block's header holds 4M words, so a Bytes is at most
 * 16 MB, and tiny-machine's memory is 256 MB. An array's length is in its record,
 * not in a header, and its bytes are the system's memory, outside the
 * collected heap (the runtime's bigarray.c). OCaml did the same on 32
 * bits: a bigarray's data comes from malloc, its dimensions are its
 * block's.
 *
 * A program reads and writes its little-endian 32-bit integers by
 * OCaml's primitives, declared by the program as Cstruct declares
 * them:
 *
 *   external get32 : t -> int -> int32 = "%caml_bigstring_get32"
 *
 * An array of int32s keeps them unboxed, 4 bytes each, as OCaml's
 * does (an Int32Array in js_of_ocaml): tiny-machine's registers. Its
 * get and set are the same externals as a char's, OCaml choosing the
 * access by the array's type where it is used; mini-ml does the same
 * through its type checker (Typing.big_int32s: a word's load or a
 * byte's), and where the type is not known there (a function on any
 * Bigarray) calls the runtime's ml_bigarray_get, which reads the kind
 * in the array.
 *
 * dropped: the other kinds (floats, ints of other widths, complex),
 * the Fortran layout, Genarray, Array0, Array2, Array3, sub, blit,
 * slices, reshape, mapping a file. *)

type int8_unsigned_elt
type int32_elt

(* an element's kind: OCaml's ('a, 'b) kind; chars and int32s here *)
type ('a, 'b) kind

val char : (char, int8_unsigned_elt) kind
val int32 : (int32, int32_elt) kind

type c_layout
type 'a layout

val c_layout : c_layout layout

module Array1 : sig
  type ('a, 'b, 'c) t

  (* the array of n elements, zeros (OCaml's are left as they are) *)
  val create : ('a, 'b) kind -> 'c layout -> int -> ('a, 'b, 'c) t
  (* [at kind layout addr n]: mini-ml's own, n elements at the address,
   * memory the program has but that is not the collector's (a segment
   * attached: tiny-machine's from mini-qemu's Tinycpu). OCaml makes
   * one with ctypes, from a pointer. *)
  val at : ('a, 'b) kind -> 'c layout -> int -> int -> ('a, 'b, 'c) t
  val dim : ('a, 'b, 'c) t -> int
  external get : ('a, 'b, 'c) t -> int -> 'a = "%caml_ba_ref_1"
  external set : ('a, 'b, 'c) t -> int -> 'a -> unit = "%caml_ba_set_1"
  (* checked as well, here *)
  external unsafe_get : ('a, 'b, 'c) t -> int -> 'a = "%caml_ba_unsafe_ref_1"
  external unsafe_set : ('a, 'b, 'c) t -> int -> 'a -> unit = "%caml_ba_unsafe_set_1"
  val fill : ('a, 'b, 'c) t -> 'a -> unit
end
