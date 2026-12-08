(* A font: 128 characters (ASCII's) of 8 by 16 pixels, one bit a pixel,
 * read from a file of the disk (micro/fonts/README.md says its format:
 * a line per character, its 16 rows in hexadecimal). *)

type t

val width : int
val height : int

(* load d file; Not_found when there is no such file, Failure when it
 * is not a font. *)
val load : Cap.disk -> string -> t

(* row f c y: the row y (0 the top) of the character c, its left pixel
 * the low bit; a character past 127 is drawn as '?'. *)
val row : t -> char -> int -> int
