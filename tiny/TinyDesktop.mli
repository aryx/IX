(* A tiny desktop over tiny-windows: a panel along the bottom with a
 * Start button, Exposé, and a button for each window. It is written in
 * ML as a program that runs on TinyKernel.ml. The design is in
 * docs/plans/done/plan_tiny_desktop.md.
 *
 * tiny-windows alone is Plan 9's rio: a person must already know that
 * the right button is the menu and what the programs are called. The
 * desktop is for a person who does not: they see what there is and
 * click on it. Typing `desktop` at the prompt starts tiny-windows with
 * the panel and a first shell window.
 *
 * The main idea comes from m-ix's windows/desktop/: {b the desktop is
 * programs, not the window system}. tiny-windows gives the desktop's
 * windows two descriptors more than the five of every window, and that
 * is all it knows of the desktop:
 *
 *        tiny-windows
 *          ^ 5: lines (new, popup, front)     | 6: the windows' list
 *          |                                  v    (a box, each change)
 *     +------------------------------------------------------------+
 *     | [Start] [Expose] [ sh ] [ tetris ] [ emacs notes ]          |
 *     +------------------------------------------------------------+
 *        the panel: desktop panel, in tiny-windows' panel strip
 *
 * - The panel shows the list, front window first. A click on a
 *   window's button writes `front pid`.
 * - Start writes `popup ... /bin/desktop menu`: tiny-windows runs the
 *   menu in a popup above the panel. The menu lists /lib/apps, and a
 *   click on a program writes `new x0 y0 x1 y1 command`: a shell
 *   window with the command typed in it, as if by a person. When the
 *   program ends, the shell's prompt comes back.
 * - Exposé writes `popup ... /bin/desktop expose`: the windows side by
 *   side and shrunk, made again each second, so that they are live. A
 *   click on one brings it to the front.
 *
 * /lib/apps is a line a program, its fields separated by '|':
 *
 *     group | name | width x height | command
 *     games | Tetris | 288x336 | tetris
 *
 * The size is the window's inside. An empty command is a shell alone.
 * A '#' line is a comment.
 *
 * twin:
 * The full-size version in ix is windows/desktop/: Panel, Startmenu,
 * Desk, Expose and Settings, five programs over mini-rio's files (its
 * wctl, /dev/wsys, the windows' winname files).
 *
 * kept:
 * - {b The panel, the start menu and Exposé are programs} in windows of
 *   their own, as m-ix's are, each a mode of this one program.
 * - {b The start menu is a table}, /lib/apps, in the same form as m-ix's
 *   apps.table without the icons: a person changes the menu by
 *   editing a file.
 * - {b Exposé is live}, its pictures made again from the windows' images.
 *
 * dropped:
 * - the desk: icons on the wallpaper, and the wallpaper;
 * - Settings, and a clock on the panel (a clock would also change the
 *   recorded screens of make check);
 * - icons, and the menu's groups as submenus (here a group is a
 *   heading);
 * - a hidden menu kept ready: here the menu is a program run again at
 *   each click on Start.
 *
 * twist:
 * - {b A desktop's window reaches the window system by descriptors,
 *   not by files.} tiny-windows has no file server (TinyKernel.ml has
 *   no name space), so it hands over a pipe and a box, as it hands
 *   over a window's keys and mouse.
 * - {b Exposé names another window's image by renumbering.}
 *   tiny-windows already renumbers every image a program names. For a
 *   desktop's window, minus a pid stands for that window's image, so
 *   Exposé draws it shrunk (KGraphics' z) with no file and no name. In
 *   m-ix, a program opens the image by the name in the window's
 *   winname file.
 *
 * context:
 * TinyWindows gives the descriptors and reads the lines
 * (TinyWindows.order); TinyLibDraw builds the messages, among them
 * d_shrink; KGraphics, in the kernel, draws them. user/desktop.ml is
 * the program's one line.
 *
 * exercises:
 * - a clock on the panel, which make check would run with -noclock;
 * - a desk with icons, from a second table;
 * - Exposé with the keys: the arrows choose a window, Enter brings it
 *   to the front;
 * - a dock: buttons for programs that are not running, from the table.
 *
 * cs-history:
 * The start menu and the taskbar are Windows 95's (1995), and so is
 * this panel's shape: a button that lists the programs, then one
 * button for each window. Exposé is Apple's (Mac OS X 10.3, 2003),
 * which a compositor made cheap: each window was already drawn in an
 * image of its own, so showing them shrunk was only copying. Here
 * tiny-windows is that kind of compositor, since every window is an
 * image in the kernel.
 *
 * references:
 *  - m-ix's windows/desktop/ (Panel, Startmenu, Expose) and its
 *    plan_desktop.md
 *  - tiny/TinyWindows.mli, for the windows and their descriptors
 *)

(* The program: with no argument, tiny-windows started with the panel
 * (desktop panel) in its strip; with panel, menu or expose, that part,
 * which tiny-windows runs in its window. *)
val main :
  < Cap.draw; Cap.mouse; Cap.open_in; Cap.exec; Cap.clock; Cap.stderr; .. > ->
  string array -> Exit.t
