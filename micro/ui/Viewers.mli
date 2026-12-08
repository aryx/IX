(* The viewers, after Oberon's: the screen is cut in two tracks, the
 * user's on the left (two thirds) and the system's on the right, and a
 * track into viewers one above the other. A viewer shows a text: its
 * menu, a line with its name and commands, over its body. A new
 * viewer takes the lower half of the tallest viewer of its track; a
 * viewer closed gives its place to its neighbour.
 *
 *     +--------------------------+-------------+
 *     | notes | Edit.store env   | Tool        |
 *     | ...                      | 1 + 2 ...   |
 *     +--------------------------+-------------+
 *     | hello.ml | ...           | Log         |
 *     | ...                      | - : int = 3 |
 *     +--------------------------+-------------+
 *
 * There is one screen, so the viewers are this module's state. The
 * current viewer is the one a command was run from, which the
 * commands act on (Edit.store env stores its text).
 *)

type viewer = {
  name : string;
  menu : Frames.t;
  body : Frames.t;
  track : int;
  mutable top : int;
  mutable bottom : int;
}

(* init width height: the screen's size, no viewer. *)
val init : int -> int -> unit

(* open_ name text track: a new viewer of text in the track (0 the
 * user's, 1 the system's), made current. *)
val open_ : string -> Texts.t -> int -> viewer

(* The viewer, and its frame, at x y. *)
val at : int -> int -> (viewer * Frames.t) option

val current : unit -> viewer option

(* Whether a viewer was opened or closed since the last draw. *)
val moved : unit -> bool
val set_current : viewer -> unit

(* close env: the current viewer closed. *)
val close : Cap.t -> unit

(* draw b font touched: the viewers touched drawn again, or the tracks
 * and every viewer when one was opened or closed since the last
 * draw. *)
val draw : Graphics.bitmap -> Font.t -> viewer list -> unit
