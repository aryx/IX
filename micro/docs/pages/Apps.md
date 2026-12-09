# Applications
An application draws in its viewer's body and is given the clicks,
the keys and the time: no window system, a handler in the one
program.
`Calc.open_ env`
`Snake.open_ env`
`Edit.open_ env "micro/apps/Calc.ml"`

# The utilities
Functions in place of commands, their values in the Log:
`Utils.ls env`
`Utils.wc (Utils.cat env "micro/ui/Texts.ml")`
`Utils.head 3 (Utils.cat env "micro/ui/Tool.txt")`
`Utils.sort "pear\napple\nfig"`

`Edit.open_ env "micro/ui/Help.md"`

# Versions
Snapshots of the disk's files, a file vcs/n each; a snapshot keeps
only the files changed since the one before:
`Vcs.commit env "a message"`
`Vcs.log env`
`Vcs.changed env 1`
`Vcs.get env 1 "micro/ui/Tool.txt"`
`Edit.open_ env "micro/apps/Vcs.mli"`
