# The machine
u-IX runs on micro-machine, a stack machine made for u-ML
(*micro/docs/machine.md*): its memory is one array of words, its
devices a disk, a screen, the keys and the mouse. The machine is the
host's program, so its sources are not on this disk.

# Its memory
The memory's size, in bytes:
`Mem.size ()`
The allocation pointer, which the machine bumps by itself:
`Mem.hp ()`
What is left before the collector runs:
`Mem.limit () - Mem.hp ()`

# Its screen
`Screen.width env.screen`
`Screen.height env.screen`

`Edit.open_ env "micro/ui/Help.md"`
