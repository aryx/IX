# The kernel
No processes and no system calls: the kernel is a loader, a collector
and a file system, in u-ML. A device is reached through a
**capability**, a value of an abstract type that the boot hands to the
toplevel as env; a phrase's function is given the one it wants, so
`Files.list` is `Files.list env.disk`:
`Edit.open_ "micro/kernel/Cap.mli"`

# The file system
A flat list of names, on the machine's disk:
`Files.list`
`Edit.open_ "micro/kernel/Files.mli"`
`Utils.grep "val" (Utils.cat "micro/kernel/Files.mli")`

# The loader
The boot read the file *init* and compiled, linked and ran each
module it names, as they come; the interfaces on the disk:
`List.filter (fun f -> Utils.grep ".mli" f <> []) Files.list`
The collector, the loader and the toplevel are in the image, with
the compiler: their sources are not on this disk.

`Edit.open_ "micro/ui/Help.md"`
