# Plan: a desktop for t-IX (start menu, panel, Exposé, hints)

Status: done. Steps 1 to 5 were done on 2026-12-25, in one commit (see
section 7 for how it differs from the plan below). Two items are left,
and both are listed in the top-level plan.md, under t-IX: step 6,
booting `make run-window` into the desktop, which waits for the
author's answer on extending `/bin/sh`; and the kernel's mouse queue
for lost clicks (section 7's "Next").

The author (2026-12-24): "maybe t-ix should be less radical than Plan 9
in its UI and offer more interactive and hints on how to use the UI".
Then: "an alternative would be a start menu a la
gnome/kde/windows/macOS/... or dock ... we recently raised the budget
of tix to 50 000 and windows/ is pretty small and given how a windowing
system is important, we might want to extend it; for m-IX we actually
extended rio with external programs in the windows/desktop/ that
help". And on this plan: "I would love to get Expose like feature
too".

## 1. Where t-IX is today

At `make run-window`, the first process is `/bin/sh` (user/sh.c). It
prints `$ ` in the host's terminal, and the machine's screen stays
black. Nothing says that `windows`, `paint` or `tetris` exist, and
`/bin` mixes about 15 programs that draw with about 45 tools that only
print. After `windows`, the screen is grey with no window, and only
the right button does something.

Some programs already say how to use them: paint, square, orrery,
office, the debugger and www (its home page). Some say nothing:
tetris (no keys, no way out shown), emacs at its start, tiny-windows,
and `/bin/sh`.

u-IX is easier to start with because it opens on its Tool, a text of
commands that run with one click each. m-IX has windows/desktop/ (741
lines): Panel, Startmenu, Desk, Expose and Settings. They are separate
programs, and that works because mini-rio is a file server. A program
there writes `new`, `-panel` or `-popup` lines to a wctl, reads the
windows' list in /dev/wsys, and Expose opens the other windows' images
by their names.

tiny-windows (TinyWindows.ml, 638 lines) has none of that. It hands
each window's shell five descriptors, and TinyKernel.ml has no name
space. So today a separate program has no way to reach tiny-windows.
That is the main decision of this plan.

## 2. The design: two more descriptors, then programs

The choice is between building the desktop into tiny-windows and
keeping it in separate programs, as in m-IX. Built in, TinyWindows.ml
would come close to its limit of 1,000 lines, and it would lose
m-IX's lesson that a window system is a small core with a desktop
made of programs on top of it. So the plan keeps it separate, and
gives tiny-windows the smallest way to be reached. Like the rest of
tiny-windows, that way is descriptors handed over, not files.

- **fd 5, a window's control.** tiny-windows gives each window's
  programs a pipe on fd 5, the way it gives them 0 to 4 now. Lines
  written there ask for something: `new x0 y0 x1 y1 cmd` (a window
  with a shell, and cmd typed into it, so the prompt comes back when
  the program ends); `front n`; `delete n`; `panel bottom 24`, which
  makes this window a panel (see below); `hide`/`show`, for a popup
  such as the start menu. On the bare kernel there is no fd 5, and a
  program that needs one says so and ends.
- **fd 6, the windows' list.** A box (it keeps only the last write,
  as the mouse's does), written each time a window is made, deleted,
  moved, or brought to the front. It has one line per window:
  `n x0 y0 x1 y1 cmd`, front first.
- **A panel layer.** A panel window is always in front. It takes a
  strip from the screen, and New, Resize and Move keep the other
  windows out of that strip.
- **Other windows' images, by renumbering (the twist).** tiny-windows
  already renumbers every image number a program uses (its "forwarding
  is renumbering"). One more rule: a negative number -n in a message
  of a panel or popup window stands for window n's image. So a
  separate program can copy from another window with no files and no
  names. It is the same mechanism, given one more case. m-IX needed
  winname files and opening by name for this.
- **A shrinking draw in KGraphics.** This is a `z` message: draw src
  into a rectangle k times smaller, by taking one pixel in k each way
  (as m-IX's `Z`, Draw.shrink). It is needed for Exposé's thumbnails.
  About 15 lines.

Estimated cost in TinyWindows.ml: 100 to 120 lines, which brings it to
about 750. That is past the 700 aim but well under 1,000. The `.mli`'s
"dropped:" and "exercises:" sections are updated, since the exercise
"let New start a program other than the shell" becomes done.

## 3. tiny-desktop (TinyDesktop.ml, one file)

tiny-desktop is a new single-file program, with user/desktop.ml as a
few lines of glue. Its twin is windows/desktop/. It is one program
with three modes, chosen by its argument, rather than three programs,
because they share the table, the drawing and fd 5/6:

- `desktop panel`: the bar at the bottom. It has a Start button, one
  button per window from fd 6 (a click brings that window to the
  front, with `front n`), and an Exposé button. A clock is optional,
  and recorded sessions use `-noclock`.
- `desktop menu`: the start menu, as a popup that the panel shows and
  hides. Its groups and programs come from `/lib/apps`, in the same
  form as m-IX's apps.table without the icons:
  `group | name | size | command`. Choosing one writes `new` to fd 5
  with the size given, and hides the menu.
- `desktop expose`: a popup over the whole screen. Each window is
  shown shrunk in a grid, drawn from its image with `z` and the
  negative numbers. It is made again twice a second, so it is live as
  m-IX's is. A click on a window brings it to the front and closes the
  view; a click on no window closes the view.

Estimate: 350 to 450 lines. It is left out for now, and listed as
exercises: desk icons (Desk), Settings, icons in the menu, and a dock
that keeps programs that are not running.

A script, `/lib/desktop` (rc), starts tiny-windows with the panel and
a first shell window, as m-IX's desktop.rc and start.rc do.

## 4. Hints

These are small, and they help even without the desktop:

- `/lib/motd`, printed by `/bin/sh` at its first prompt. It names
  `desktop`, `windows`, `ls /bin` and `rc -h` in four lines.
- tiny-windows with no window draws one line in the middle of the
  screen: "the right button: New, Resize, Move, Delete, Exit". It goes
  away with the first window.
- tetris draws its keys under "next", and q quits. emacs shows
  "C-x C-f opens, C-x C-s saves, C-x C-c quits" in its message line
  at its start.

## 5. Steps, one commit each

1. The hints and `/lib/motd`.
2. tiny-windows: fd 5 and fd 6, the panel layer, `hide`/`show`.
3. KGraphics' `z`, and the negative numbers in tiny-windows.
4. tiny-desktop's panel and menu, with `/lib/apps`. This also means
   the disk images, the Buildfile and tiny/.depend.
5. tiny-desktop's Exposé.
6. `make run-window` boots into the desktop, and `make run` keeps the
   plain console. This needs `/bin/sh` to run a startup file or a
   command, and the author will be asked before sh is extended.

Before each commit: `make check` with its recorded screens. A scripted
session opens the menu, starts tetris, clicks its button on the panel,
and opens Exposé. Then `make test`, and `make self-quick-tix` for the
kernel's change in step 3.

## 6. Open questions

- Should the negative-number rule be for panel and popup windows
  only, or for every window? Every window is simpler, but then any
  program can read any other window's pixels.
- Should Exposé be in tiny-desktop (separate, as in m-IX, and needing
  the renumbering rule), or a command `expose` in tiny-windows itself
  (fewer lines in all, since tiny-windows has the images already, but
  a bigger TinyWindows.ml)?
- Should `make run-window` boot into the desktop?
- Is a clock worth having, given that recorded screens need
  `-noclock`?

## 7. What was done, and how it differs

The author (2026-12-25): "ok let's do it! commit as you go".

- **Only the desktop's windows get fd 5 and 6.** A plain window's
  programs get the five descriptors as before. That answers the first
  open question: only a panel's or a popup's messages can name another
  window's image. The control is one pipe for all of them, made by main
  first, so its ends are 5 and 6 in tiny-windows; each desktop's window
  has a list box of its own, since a box can be read once.
- **The panel is started by tiny-windows**: `windows -panel prog arg...`.
  `desktop` with no argument runs `windows -panel /bin/desktop panel`,
  and the panel asks for a first shell window. There is no `panel`
  line on the control, and no `hide`/`show`: the menu and Exposé are
  popups, run again at each click, and a popup is deleted when its
  program ends.
- **The list gives each window's inside**, not its outer rectangle:
  that is the size of the image that Exposé shrinks.
- **Exposé is in tiny-desktop** (the second open question), live once a
  second. A tick redraws the windows' pictures alone.
- **No clock** (the fourth question): it is an exercise in
  TinyDesktop.mli.
- **No /lib/motd.** `/bin/sh` printing it would change every console
  recording of make check. Instead, `make run-window` prints the hint
  before the machine starts. tetris and emacs got their hints, and
  tiny-windows with no window says what the right button does.

Three problems found on the way:

- **A process had 32 descriptors.** tiny-windows holds four a window
  (five for a desktop's), and eight more while it makes one, so a third
  window from the start menu was refused. KProcs.fdalloc now gives 64.
- **dup2 onto a descriptor that TinyLibSystem made** left it in the
  list of those that exec closes, so a desktop's 5 and 6 were closed at
  its exec. dup2 now takes the target out of that list.
- **A short click can be lost while the machine is busy.** The kernel's
  mouse is a box, which keeps only the last message: with tetris
  running and Exposé up, a press held less than about 10M instructions
  was replaced by its release before tiny-windows read it, and the
  click never happened. desktop.events holds its last press for 20M
  instructions, as a person's click does. The panel also had its own
  case of this: the release of the click on Start goes to the menu, so
  the panel now forgets the button after asking for a popup.

### Next

- The lost click is general: every program on tiny-kernel reads a box.
  Plan 9's mouse device keeps a queue of the buttons' changes, so a
  press and its release are both read even when the reader is late.
  The kernel's mouse and tiny-windows' boxes could do the same (a box
  that keeps a message whose buttons differ from the next one). This is
  a change to the kernel, to be discussed with the author.
- Step 6: `make run-window` booting into the desktop.
- TinyWindows.ml is 798 lines, past the 700 aim and under the 1,000
  limit.
