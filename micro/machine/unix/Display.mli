(* The machine's screen and input on the host (micro/docs/machine.md's
 * devices 3 and 4), in one of two ways:
 * - a window: t-IX's tiny-machine-window, a program of its own that
 *   links SDL, run on two pipes, so that micro-machine links no C. It
 *   reads a PPM each time the screen is shown and writes the user's
 *   events, a line each;
 * - a file of such lines, for a test, which reads them one after the
 *   other and ends with them, never waiting.
 * The lines are tiny-machine-window's:
 *
 *     m x y buttons    the mouse at x y, its buttons (1 left, 2 middle,
 *                      4 right; the wheel 8 up, 16 down, run with -wheel)
 *     k text           keys typed: text's bytes, \n, \\ and \ddd
 *                      escaped (the window types one key a line)
 *     t n              a file's only: n waits that time out, time
 *                      passing for a game, the same at each run
 *
 * In both, the last screen shown can be written to a PPM at the end.
 *)

type t

(* window m: m's screen in a window, its events from there. *)
val window : Machine.t -> t

(* events m text save: m's events from the lines of text, no window;
 * at their end, the machine paused if save (Machine.Pause), else the
 * input's end. *)
val events : Machine.t -> string -> bool -> t

(* The last screen shown, a PPM (P6); "" if none was. *)
val last : t -> string

(* The events of a line, for the tests too. *)
val parse : string -> Machine.event list
