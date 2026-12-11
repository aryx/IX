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

(* An application's viewer: its body drawn, clicked, typed in and given
 * the time by the application. *)
type handler = {
  draw : Graphics.bitmap -> Font.t -> Graphics.rect -> unit;
  click : Graphics.rect -> int -> int -> unit;  (* the left button at x y *)
  key : char -> unit;
  tick : unit -> bool;  (* a tenth of a second passed: draw again? *)
}

type viewer = {
  name : string;
  menu : Frames.t;
  body : Frames.t;  (* an application's: no text, its rect the area *)
  handler : handler option;
  enter : (string -> string) option;  (* a shell's: its line's answer *)
  track : int;
  mutable top : int;
  mutable bottom : int;
}

(* init width height: the screen's size, no viewer. *)
val init : int -> int -> unit

(* open_ name text track: a new viewer of text in the track (0 the
 * user's, 1 the system's), made current. *)
val open_ : string -> Texts.t -> int -> viewer

(* open_app name h track: a new viewer of an application, made
 * current. *)
val open_app : string -> handler -> int -> viewer

(* open_shell name text enter: a new viewer of text in the user's track,
 * made current, whose Return at the end of its text gives its last line
 * to enter and appends the answer (System.typed; Shell). *)
val open_shell : string -> Texts.t -> (string -> string) -> viewer

(* The viewer the frame is in, if it is still open. *)
val of_frame : Frames.t -> viewer option

(* The viewers given the time: the applications', and those whose text
 * holds elements. *)
val live : unit -> viewer list

(* The viewer, and its frame, at x y. *)
val at : int -> int -> (viewer * Frames.t) option

val current : unit -> viewer option

(* Whether a viewer was opened or closed since the last draw. *)
val moved : unit -> bool
val set_current : viewer -> unit

(* Everything drawn again at the next draw: what covered the viewers
 * (System's menu) gone. *)
val repaint : unit -> unit

(* close env: the current viewer closed. *)
val close : Cap.t -> unit

(* draw b font touched: the viewers touched drawn again, or the tracks
 * and every viewer when one was opened or closed since the last
 * draw. *)
val draw : Graphics.bitmap -> Font.t -> viewer list -> unit
