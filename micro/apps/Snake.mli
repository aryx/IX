(* The game: a snake that the arrows turn, one cell a tick (a tenth of
 * a second, System's), longer by one each time it eats, the game over
 * when it hits a wall or itself; r starts again.
 *
 *     Snake.open_ env
 *
 * The food's places come from a generator of numbers that stay under
 * 31 bits (the ZX81's, x' = (75 x + 74) mod 65537), so that a game is
 * the same on micro-machine and under OCaml, and a recorded one the
 * same at each run (micro/tests/screen/apps/).
 *)

type t

val create : unit -> t

(* tick s: a cell moved; false when the game is over. *)
val tick : t -> bool

(* turn s k: the arrows, 128 to 131 (up, down, left, right, as
 * tiny-machine-window types them), and r. *)
val turn : t -> char -> unit

val score : t -> int

(* open_ env: the game's viewer. *)
val open_ : Cap.t -> unit

(* The game in a page: Edit.insert "Snake.element ()"; click it, then
 * the keys steer. *)
val element : unit -> Texts.element
