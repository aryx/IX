(* tiny-machine's screen in a window of mini-rio's, under mini-9pi (or
 * on all of mini-9pi's screen, with no window system): the window part
 * of TinyMachineMix (tiny-machine -window), over lib_graphics, as the
 * Smalltalk machine's languages/smalltalk/hosts/draw/Window.ml.
 *
 * The screen's 1024 by 768 bytes, each one of 256 colours, are turned
 * into red, green and blue and loaded into an image of the draw device,
 * eight rows a message, and only the bands of rows that changed since
 * they were shown. The image is then drawn in the window, at most ten
 * times a second. A window smaller than the screen shows its top left.
 * The window's keys are the machine's console, as on the other hosts;
 * its mouse is the machine's.
 *
 *     the machine's memory, screen at 0xf00000
 *         |  a band changed? its colours: r8g8b8
 *         v
 *     picture (an image in the draw device) --draw--> the window
 *
 *     /dev/mouse, /dev/cons (raw) --Mouse, Keyboard--> poll
 *         --> mouse_set, console_type
 *
 * others:
 * The host's window is a process of its own, tiny-machine-window over
 * SDL, given a PPM of the whole screen at each change through a pipe
 * (TinyMachineMain.ml). The web page's draws the screen into a canvas's
 * pixels, all of them at each frame (TinyMachineWeb.ml). *)

type caps = < Cap.draw; Cap.mouse; Cap.keyboard; Cap.fork; Cap.clock >

type t

(* opens the display, the mouse and the keys (the console made raw),
 * and a timer of 20 ms *)
val open_ : < caps; .. > -> t

(* [poll w mc] waits for the mouse, a key or the timer's next tick,
 * gives the machine what came, and shows its screen when a tenth of a
 * second passed since it was last shown. mini-ml's threads read the
 * mouse and the keys only while the program waits: this is that
 * wait. *)
val poll : t -> TinyMachineDevices.machine -> unit

(* all of the screen shown again at the next frame: the console's text
 * was written over it *)
val redraw : t -> unit

(* the key bytes the window gave the machine's console so far (the
 * arrows a byte each): what -keys reports *)
val given : t -> int
