# The interface of u-IX

u-IX's interface is Oberon's: the screen is cut into panes, every
pane shows texts, and a command is a phrase of u-ML clicked in any
text. It is one program, not a window system and its clients: the
modules of `ui/`, `editor/` and `system/` are loaded into the one
address space with the applications, and they share their data by
plain values and a few globals. This page shows those values and how an event of the
keys or the mouse goes through them. Each module's header says the
rest.

The names are today's rather than Oberon's, whose own names are in a
comment beside the types:

| u-IX | Oberon |
|---|---|
| pane (`Panes`) | viewer (`Viewers`) |
| column | track |
| text view (`TextView`) | text frame (`TextFrames`) |
| toolbar | menu frame (`MenuViewers`) |
| style (`Texts.style`) | looks (`Texts.ChangeLooks`) |
| `Edit.save` | `Edit.Store` |
| the Launcher | `System.Tool` |
| `Desktop` | the loop of `Oberon`, and `System` |

## The modules

| module | what it is |
|---|---|
| `ui/UI` | what an application gives the interface, an element, and what it is told, an event; the desktop's look, light or dark |
| `ui/Texts` | the document model: characters, a style for each, elements |
| `ui/TextView` | a text shown in a rectangle: layout, caret, selection, drawing |
| `ui/Markdown` | a text read from and written to Markdown's marks |
| `ui/Panes` | the screen's two columns, cut into panes of two views each |
| `editor/Syntax` | OCaml's colours, as efuns': a program's style (Texts.style) for each character of a text, given to a view of a module (TextView.t#syntax) |
| `editor/Ide` | what the compiler knows of a module, found in the background while its text is still: each name's role coloured (a parameter, a local, a field, a type), the right button's Type, Value and Definition; a place, file:line, opened by the middle button |
| `editor/Edit` | the editor's commands: view, style, insert, save, load |
| `apps/` | the applications, each a pane or an element (Web, Calc, Music, Time) |
| `tools/` | the programmer's tools, called at the toplevel: the utilities, a shell of Unix's form, version control (Utils, Shell, Vcs) |
| `debugger/` | the system seen from inside: the heap read (Usage) and its picture (Memory), the profiler (Profile), a phrase's value live (Watch), a function's calls (Trace); the only modules but the kernel's that may read the machine's memory |
| `office/` | the office: a document beside its commands for styles and lists, a sheet, a picture, a deck of slides (Word, Sheet, Paint, Slides) |
| `games/` | the games, apart from the applications so that `make loc` leaves them out (Snake, Breakout, Platformer, Wolfenstein, Cave) |
| `demos/` | two pictures that move, to look at, and a notebook (Life, Mandelbrot, Notebook) |
| `examples/` | four programs of a few lines, to start one's own from: Hello draws, Counter has a state and a button, Ball moves with the ticks, Echo answers what is typed |
| `system/Desktop` | the loop: the events, given to the panes, then the screen drawn |
| `system/Console` | the other loop, without a screen: a shell on the console |

The boot loads them in that order, the applications before Desktop,
since Desktop's background menu opens a shell, and Desktop last, since
its initialization is the loop and never returns (`kernel/image/Boot.ml`,
`host.sh`'s `system`).

## The data

```
Panes: panes_ (every pane), current_ (the one a command acts on),
       moved_ (one was opened or closed: draw all)

  pane
  +-------------------------------------------------------------+
  | name, column (Left: the user's, Right: the system's),       |
  | top, bottom (its rows in the column)                        |
  | toolbar ------> TextView.t "notes | Edit.save | ..."        |
  | body ---------> TextView.t the text shown                   |
  | app : UI.element option           an application (Calc)     |
  | enter : (string -> string) option   a shell's Return        |
  +-------------------------------------------------------------+

  TextView.t
  +-------------------------------------------------------------+
  | text --------> Texts.t   (several views may show one text)  |
  | rect, org (the first character shown)                       |
  | caret (-1: none), sel (from, to)                            |
  | shown : line list   what the screen has, with a key each    |
  | bar : the caret's rectangle on the screen                   |
  | syntax, colored : a program's styles, kept while s is same  |
  +-------------------------------------------------------------+

  Texts.t
  +-------------------------------------------------------------+
  | s : string          the characters, '\001' for an element   |
  | styles : string     a byte for each: Plain, Heading, Code.. |
  | elements : (phrase * element) list, in the order of '\001'  |
  +-------------------------------------------------------------+

  UI.element                             made by its phrase, as
  +-------------------------------+      "Calc.element ()"
  | size : int * int              |
  | paint : bitmap, font, box     |  <- the callbacks: the view
  | update : event -> bool        |     that shows the element
  +-------------------------------+     calls them, never the
                                        other way round
  UI.event: Press (box, x, y), Drag (box, x, y), Key c, Release c,
  Tick;
  update says whether to draw it again

TextView.selection: the view of the last selection, wherever it is
```

A text knows nothing of the screen; a view knows its text and where
it is; a pane knows its two views. Nothing points back up: the
pane of a view is found by a search (`Panes.of_view`), and
`Panes.at x y` finds the pane and the view under the mouse.

An application's pane is an element in a pane's place: its
`app` is drawn in the body's rectangle and given the body's keys,
clicks and ticks, and the body's text stays empty. So Calc is the same
code whether it fills a pane (`Calc.view`) or sits in a line of a
page (`Edit.insert "Calc.element ()"`).

## An event

Desktop's globals say where the next event goes:

| global | what it holds |
|---|---|
| `focus_` | the pane and the view the keys go to |
| `keyed_` | the element clicked last in that view: it takes the keys |
| `selecting_`, `anchor_` | the view where the left button was pressed on the text, and where: the selection's start |
| `typing_` | the text typed in since the last click, one step for an undo |
| `touched_` | the panes to draw again after this event |
| `flipped_` | a caret was moved on the screen, with no pane to draw |
| `shown_`, `menu_` | a menu is up, and its items (the right button held) |
| `log_pane_` | the Log's pane, scrolled to the end of each answer |

```
Desktop.loop
  Input.wait (0: forever; until the next tick is due when a pane
  |           wants ticks or another thread may open one)
  |
  +- Key c ---------> typed: to focus_'s
  |                     app.update (Key c)      an application
  |                     keyed_.update (Key c)   an element clicked
  |                     enter                   Return at a shell's end
  |                     the text edited (the selection replaced),
  |                     or the caret moved (arrows)
  |
  +- Release c -----> released: to the app or the element clicked
  |
  +- Mouse x y b ---> clicked: Panes.at x y, then by the buttons:
  |                     the menu up   menu_moved, the item run when let go
  |                     wheel         TextView.scroll
  |                     left          Press to the app or element,
  |                                   or the caret, an empty selection;
  |                                   focus_ set
  |                     left held     Drag to the app or element, or
  |                                   sel from anchor_
  |                     middle        run: the phrase under the mouse
  |                                   -> Command.run -> the toplevel
  |                                   -> its answer in the Log
  |                     right         a menu: on a text, Run, Cut,
  |                                   Copy, Paste, Undo (Edit.cut...);
  |                                   elsewhere, the system's
  |
  +- a tick due ----> ticked: Tick to the apps and elements
  |  (Timeout, or       (update true: draw it again)
  |  after an event)
  |
  +- End -----------> the loop returns: the window closed, or a
  |                   test's events all given
  |
  then redraw: Panes.draw touched_
                 -> TextView.draw, for each view of those panes
                      -> the lines not already on the screen
                           -> glyph, or element.paint
               Screen.show: the bitmap to the machine
```

### Who gets a key

A key goes to `focus_`'s view, and in it to the first that wants it:
the pane's application (`app`), else the element clicked last
(`keyed_`), else the text. A left click sets both: on an element it
gives the keys to that element, elsewhere to the text, the caret where
the click was. What a phrase opens takes the keys too (`opened`): a
new application's or shell's pane, or an element the phrase put in
the last selection's text.

### A phrase run

The middle button runs the phrase under it: the selection if the click
is in it, else the code around it in a document, else the text
between the separators (`'\n'`, `'|'`). Before it runs, the pane
clicked becomes the current one (`Panes.set_current`), which is how
`Edit.save` in a toolbar knows which text to store. `Command.run` hands
the phrase to the toplevel, which is the image's, not a loaded
module's (`kernel/Command.ml`, `kernel/image/Toplevel.ml`): it is
compiled against every module loaded, run, and its value printed with
its type, which Desktop appends to the Log.

### Drawing again

A whole screen takes most of a second of the machine's, so an event
draws only what it changed:

- a pane whose view changed is put in `touched_`, and only those
  are drawn again; when a pane was opened or closed (`moved_`), the
  columns and all the panes are;
- a caret moved by an arrow or a click inverts its bar alone
  (`Desktop.move_caret`), and sets `flipped_` so the screen is shown;
- in a view, a line is drawn again only when its key changed (its
  characters, their styles, where the selection is) or it moved; lines
  that only scrolled are moved on the screen (`TextView.scroll_shown`).
  A line with an element is always drawn, since an element draws what
  it wants.

## Elements and documents

An element is a character, `'\001'`, in the text's string, and the
pair of its phrase and its callbacks in the text's list. The phrase is
what lets a page be stored: `Markdown.write` writes the element as
`{{Calc.element ()}}`, and `Markdown.read` runs that phrase again through
the toplevel (`Command.value`) to make a new element, or keeps it as
text when it fails. A pane with an application or an element gets a
tick every twentieth of a second (`Panes.live`), on the machine's
clock (`Clock.millis`), so that a key held or the mouse moved does not
hold the ticks back; with none, and no other thread, the loop waits for
the next event without a timeout.

A thread may also change what a pane shows: `Web.www` fetches a page
in a thread of its own (`kernel/Thread.ml`), then replaces its
pane's text (`Texts.replace`) and asks for a whole redraw
(`Panes.repaint`); the loop's timeout, 50 ms at most, is what lets
it run meanwhile.

## Where to read next

- the screen's layout and the columns: `ui/Panes.ml`'s header;
- the buttons, the trackpad and the background's menu:
  `system/Desktop.ml`'s header;
- the elements and their events: `ui/UI.ml`;
- the document model: `ui/Texts.ml`, `ui/Markdown.ml`;
- the history: Oberon's viewers, texts and elements, after Wirth and
  Gutknecht's *Project Oberon* and Szyperski's Write
  (`notes/notes_lineage.md`).
