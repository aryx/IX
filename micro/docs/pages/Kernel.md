# The kernel
No processes and no system calls: the kernel is a loader, a collector
and a file system, in u-ML. A device is reached through a
**capability**, a value that only Cap makes and the boot hands to the
toplevel as env; a phrase's function is given the one it wants, so
`Files.list` is `Files.list env.disk`:
`Edit.view "micro/kernel/Cap.ml"`

# The file system
A flat list of names, on the machine's disk:
`Files.list`
`Edit.view "micro/kernel/Files.ml"`
`Utils.grep "let read" (Utils.cat "micro/kernel/Files.ml")`

# Threads
Functions that run in turn, each on a stack of its own, until one
yields: `Web.www` gets its page in one, so the window goes on
meanwhile. A thread that waits for a device lets the others run, and
threads pass values by channels:
`Edit.view "micro/kernel/Thread.ml"`
`Edit.view "micro/kernel/Chan.ml"`

# The loader
The boot read the file *init* and compiled, linked and ran each
module it names, as they come; the modules on the disk:
`List.filter (fun f -> Utils.grep ".ml" f <> []) Files.list`
The collector, the loader and the toplevel are in the image, with
the compiler: their sources are not on this disk.

`Edit.view "micro/ui/Help.md"`
