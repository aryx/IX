# u-IX
The mouse: **left** puts the caret, held selects; **middle** runs the
phrase under it; **right** shows a menu, Run, Cut... A phrase is u-ML,
run by the toplevel, its value in the Log; a function is given the
capability it wants, the toplevel's env: `Edit.save` for `Edit.save env.disk`.

# Styles
Select, then click a style with the middle button:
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
Click a place, then click with the middle button:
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
`Edit.view "micro/docs/pages/Debugger.md"`
`Edit.view "micro/docs/pages/Notebook.md"`

# Panes
The right button where no pane is shows a menu: Launcher, Log,
Shell, Help, Notes, so closing every pane leaves a way back. The
arrows move the caret; up and down scroll where there is none, and
the wheel where the mouse is. On a text, the right button's menu
edits, and its Look and Grep search the word clicked, or the selection:
its next place in the text, or each line of the disk that has it, in
the Log. A command typed in a toolbar stays there, to click again.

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
