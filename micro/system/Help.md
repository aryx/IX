# u-IX
The mouse: **left** puts the caret, **middle** runs the phrase under
it, the line or the selection, **right** selects. A phrase is u-ML,
run by the toplevel, its value in the Log; a function is given the
capability it wants, the toplevel's env: `Edit.save` for `Edit.save env.disk`.

# Styles
Select with the right button, then click a style with the middle one:
`Edit.style Texts.Heading`
`Edit.style Texts.Strong`
`Edit.style Texts.Emphasis`
`Edit.style Texts.Code`
`Edit.style Texts.Plain`
A file whose name ends in *.md* keeps its styles as Markdown's marks:
`Edit.save` writes them, `Utils.cat "micro/system/Help.md"`
shows them.

On a trackpad, Option-click is the middle button, Command-click
the right one.

# Elements
Select a place with the right button, then click:
`Edit.insert "Calc.element ()"`
A calculator in the page, which `Edit.save` keeps.

# Pages
A page for each layer of u-IX, its commands to click:
`Edit.view "micro/docs/pages/Machine.md"`
`Edit.view "micro/docs/pages/Kernel.md"`
`Edit.view "micro/docs/pages/Language.md"`
`Edit.view "micro/docs/pages/Graphics.md"`
`Edit.view "micro/docs/pages/Apps.md"`
`Edit.view "micro/docs/pages/Web.md"`

# Panes
With every pane closed, the right button on the background shows
a menu: Launcher, Log, Shell, Help, Notes. The arrows move the caret;
up and down scroll where there is none, and the wheel where the mouse
is.

# Shell
Commands typed, as Unix's, then Return: *help* lists them, *ls*,
*cd micro/system*, *cat Launcher.txt | head 5*; *ls /bin* the commands,
*ls /mod/List* a module's values. A line that is no command is a
phrase.
`Shell.view`

# Web
A page read as a document, its links listed at its end, each a
phrase to click; the network is micro-machine's -net-out:
`Web.www "example.com"`
`Web.wp "OCaml"`, Wikipedia's page. In a shell, *www* and *wp*.

# Programs
A file whose name ends in *.ml* is a module, *prog.ml* the module Prog.
`Edit.load` in its pane's toolbar compiles and runs it; its functions are
then phrases, `Prog.main ()` in any text. Changed and loaded again, it
replaces the one before. In a shell, *load prog.ml*.

# Stopping a command
**Control-C** stops the command that runs: `Utils.forever ()` in the
Launcher never ends without it, or before its limit, `Trap.slice`.
