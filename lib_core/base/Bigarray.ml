(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Bigarray.mli *)

type int8_unsigned_elt = Int8_unsigned_elt
type int32_elt = Int32_elt

(* by the size of an element *)
type ('a, 'b) kind = Kind_char | Kind_int32

let char = Kind_char
let int32 = Kind_int32

type c_layout = C_layout_typ
type 'a layout = C_layout

let c_layout = C_layout

module Array1 = struct
  (* the record the compiled code reads (Ir's BigGet and BigSet): its
   * bytes, a block whose header may not hold their size, then their
   * length, and the size of an element (1 or 4), which the runtime's
   * ml_bigarray_get reads when the compiler did not know the kind *)
  type data
  type ('a, 'b, 'c) t = { data : data; bytes : int; size : int }

  external make : int -> data = "ml_bigarray_data"

  let create (k : ('a, 'b) kind) (_ : 'c layout) (n : int) : ('a, 'b, 'c) t =
    let size = match k with Kind_char -> 1 | Kind_int32 -> 4 in
    { data = make (n * size); bytes = n * size; size }

  external data_at : int -> data = "ml_bigarray_at"

  let at (k : ('a, 'b) kind) (_ : 'c layout) (addr : int) (n : int) :
      ('a, 'b, 'c) t =
    let size = match k with Kind_char -> 1 | Kind_int32 -> 4 in
    { data = data_at addr; bytes = n * size; size }

  let dim (a : ('a, 'b, 'c) t) : int = a.bytes / a.size

  external get : ('a, 'b, 'c) t -> int -> 'a = "%caml_ba_ref_1"
  external set : ('a, 'b, 'c) t -> int -> 'a -> unit = "%caml_ba_set_1"
  external unsafe_get : ('a, 'b, 'c) t -> int -> 'a = "%caml_ba_unsafe_ref_1"
  external unsafe_set : ('a, 'b, 'c) t -> int -> 'a -> unit = "%caml_ba_unsafe_set_1"
  external fill_bytes : ('a, 'b, 'c) t -> 'a -> unit = "ml_bigarray_fill"

  let fill (a : ('a, 'b, 'c) t) (v : 'a) : unit =
    if a.size = 1 then fill_bytes a v
    else for i = 0 to dim a - 1 do set a i v done
end
