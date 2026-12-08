(* Drawing, as a pipeline after STEPS' Nile: a shape becomes spans,
 * pieces of rows of pixels; the spans are clipped to a rectangle; then
 * each is painted onto a bitmap. A rectangle, a text and a frame all go
 * through the same three stages, so a new shape is a new source of
 * spans and nothing else, and a new way to paint (Invert, which shows
 * the caret and the selection as Oberon does) serves every shape.
 *
 *     shape --spans--> (y, x0, x1) --clip--> (y, x0', x1') --paint--> bitmap
 *
 * A stage is a function given the next one: emit y x0 x1, x1 past the
 * span's end. No span is kept: a call of emit makes its partial
 * applications (u-ML's f a b is (f a) b), and nothing is made per
 * pixel. Nile's own spans carry coverage, for edges smoothed; u-IX's
 * fonts are bitmaps, and its spans are whole pixels.
 *
 * A pixel is a byte, red, green and blue in 3, 3 and 2 bits, as the
 * machine's screen's (Screen).
 *)

type bitmap = { width : int; height : int; pixels : bytes }

(* A rectangle: from left to right and top to bottom, the last two
 * excluded. *)
type rect = { left : int; top : int; right : int; bottom : int }

type shape =
  | Box of rect
  | Frame of rect  (* its four sides, a pixel wide *)
  | Text of Font.t * int * int * string  (* its top left at x y *)

type paint = Color of int | Invert

val create : int -> int -> bitmap
val whole : bitmap -> rect

(* rgb r g b: the pixel of r, g, b, each from 0 to 255. *)
val rgb : int -> int -> int -> int
val black : int
val white : int

(* The stages. *)
val spans : shape -> (int -> int -> int -> unit) -> unit
val clip : rect -> (int -> int -> int -> unit) -> int -> int -> int -> unit
val paint : bitmap -> paint -> int -> int -> int -> unit

(* draw b r p s: the shape s painted with p onto b, within r. *)
val draw : bitmap -> rect -> paint -> shape -> unit

(* The width of a text, in pixels. *)
val text_width : string -> int
