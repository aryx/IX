(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Bigarray.mli *)

type int8_unsigned_elt = Int8_unsigned_elt

type ('a, 'b) kind = Kind_char

let char = Kind_char

type c_layout = C_layout_typ
type 'a layout = C_layout

let c_layout = C_layout

module Array1 = struct
  (* the record the compiled code reads (Ir's BigGet and BigSet): its
   * bytes, a block whose header may not hold their size, then its
   * length *)
  type data
  type ('a, 'b, 'c) t = { data : data; dim : int }

  external make : int -> data = "ml_bigarray_data"

  let create (_ : ('a, 'b) kind) (_ : 'c layout) (n : int) : ('a, 'b, 'c) t =
    { data = make n; dim = n }

  let dim (a : ('a, 'b, 'c) t) : int = a.dim

  external get : ('a, 'b, 'c) t -> int -> 'a = "%caml_ba_ref_1"
  external set : ('a, 'b, 'c) t -> int -> 'a -> unit = "%caml_ba_set_1"
  external unsafe_get : ('a, 'b, 'c) t -> int -> 'a = "%caml_ba_unsafe_ref_1"
  external unsafe_set : ('a, 'b, 'c) t -> int -> 'a -> unit = "%caml_ba_unsafe_set_1"
  external fill : ('a, 'b, 'c) t -> 'a -> unit = "ml_bigarray_fill"
end
