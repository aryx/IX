# Applications
An application draws in its pane's body and is given the clicks,
the keys and the time: no window system, a handler in the one
program.
`Calc.view`
`Time.view`
`Snake.view`
`Breakout.view`
`Platformer.view`
`Wolfenstein.view`
A story in place of a picture, its commands phrases to click:
`Cave.view`
Two demos, of cells and of numbers:
`Life.view`
`Mandelbrot.view`
Four examples of a few lines, to change and load again (Edit.load):
`Hello.view`
`Counter.view`
`Ball.view`
`Echo.view`
`Edit.view "micro/examples/Hello.ml"`
A spreadsheet, its cells kept in a file of their own, a line each:
`Sheet.view "micro/system/budget.sheet"`
Its first five rows as a chart, which follows the sheet's file:
`Chart.view "micro/system/budget.sheet" "b1:b5" "a1:a5"`
A tune, its notes a text, played on the speaker:
`Music.view "micro/system/tune.score"`
A document shown as slides, a heading each:
`Slides.view "micro/docs/pages/Talk.md"`
A letter, beside Word's commands: select, then click a style or a list;
`Edit.save` in its toolbar keeps it as Markdown's marks:
`Word.view "letter"`
`Edit.view "micro/apps/Calc.ml"`
Or in a page, as an element: select a place with the right button,
click the phrase, then click the game and steer it with the arrows:
`Edit.insert "Snake.element ()"`

# The utilities
Functions in place of commands, their values in the Log:
`Utils.ls`
`Utils.wc (Utils.cat "micro/ui/Texts.ml")`
`Utils.head 3 (Utils.cat "micro/system/Launcher.txt")`
`Utils.sort "pear\napple\nfig"`

`Edit.view "micro/system/Help.md"`

# Versions
Snapshots of the disk's files, a file vcs/n each; a snapshot keeps
only the files changed since the one before:
`Vcs.commit "a message"`
`Vcs.log`
`Vcs.changed 1`
`Vcs.get 1 "micro/system/Launcher.txt"`
`Edit.view "micro/tools/Vcs.ml"`
