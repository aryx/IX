(* The system's loop, Oberon's: the screen made of the Tool and the
 * Log viewers, then each event of the keys and the mouse handled, and
 * the screen drawn again, until the input ends. The mouse's buttons
 * are Oberon's:
 *
 *     left      the caret there, and the keys typed go there
 *     middle    the phrase there run by the toplevel, its value in the
 *               log: the selection if the click is in it, else the
 *               text between the nearest '\n' or '|' (a menu's
 *               commands are set off by '|')
 *     right     a selection, from where it is pressed to where it is
 *               let go
 *
 * On a Mac's trackpad, tiny-machine-window makes an Option-click the
 * middle button and a Command-click the right one, as plan9port does.
 *
 * The arrows up and down (a step of the wheel, in tiny-machine-window)
 * scroll the viewer with the caret. An application's viewer
 * (Viewers.handler) is given the keys when it has the focus, the left
 * button's clicks, and a tick every tenth of a second while it is
 * open. After an event, only the viewers it
 * touched are drawn again, all of them when one was opened or closed:
 * a whole screen takes most of a second of the machine's.
 *
 * Its initialization runs the loop: it is the last module the boot
 * loads (its file init), and calls Cap.boot() itself, being the
 * loaded system's boot. The log is said on the console too, for the
 * tests.
 *)

(* The text of the log. *)
val log : Texts.t

(* run v f at: the phrase at in the frame f of v run, in the log. *)
val run : Viewers.viewer -> Frames.t -> int -> unit
