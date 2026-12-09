# Applications
An application draws in its viewer's body and is given the clicks,
the keys and the time: no window system, a handler in the one
program.
`Calc.open_`
`Snake.open_`
`Edit.open_ "micro/apps/Calc.ml"`
Or in a page, as an element: select a place with the right button,
click the phrase, then click the game and steer it with the arrows:
`Edit.insert "Snake.element ()"`

# The utilities
Functions in place of commands, their values in the Log:
`Utils.ls`
`Utils.wc (Utils.cat "micro/ui/Texts.ml")`
`Utils.head 3 (Utils.cat "micro/ui/Tool.txt")`
`Utils.sort "pear\napple\nfig"`

`Edit.open_ "micro/ui/Help.md"`

# Versions
Snapshots of the disk's files, a file vcs/n each; a snapshot keeps
only the files changed since the one before:
`Vcs.commit "a message"`
`Vcs.log`
`Vcs.changed 1`
`Vcs.get 1 "micro/ui/Tool.txt"`
`Edit.open_ "micro/apps/Vcs.mli"`
