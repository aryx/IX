(* Mlinternal: what the code tiny-ml writes calls, and no program calls
 * by name, as OCaml's Camlinternal* modules (CamlinternalFormat for
 * Printf, CamlinternalLazy for lazy). It names only Stdlib, Char,
 * String, List and Buffer, so that it costs a program nothing else.
 *
 * Printf is not a module here. tiny-ml reads a call to Printf.sprintf,
 * ksprintf or bprintf whose format is written in the call, and turns
 * it into the concatenation it makes (Formats.printf_call()): %d
 * becomes string_of_int, %s the string itself, and %c String.make 1;
 * the other conversions call the functions at the end of this file.
 * OCaml, and mini-ml, build the same files with their own Printf, and
 * check the formats. *)

(* [%s "prefix" ^ rest] (TinyML's Pp): s cut by its parts, Some a
 * literal and None a name; the names' values in their order, or None.
 * A name ends at the first occurrence of the literal after it, or at
 * the end when that literal is the last part; nothing is tried again.
 * mini-ml's mlpp gives the same meaning. *)
val cut : string option list -> string -> string list option

(* Printf's %x: an integer that is not negative, in hexadecimal, in lower
 * case *)
val hex : int -> string

(* %S: a string as OCaml writes it, between quotes, with the quote, the
 * backslash and the control characters escaped *)
val quoted : string -> string

(* a width: [pad left zero w s] pads s to w characters with spaces
 * before it. With -, the spaces go after it; with 0, zeros go before
 * it, after a sign. *)
val pad : bool -> bool -> int -> string -> string
