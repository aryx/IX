# The debugger
Tools that look at the running system from inside: they read the
machine as the kernel does, which only they and the kernel may.

# The memory
The heap as it fills, and what a collection keeps of it. Open a game
beside it to see what a frame allocates:
`Memory.view`
`Edit.view "micro/debugger/Usage.ml"`

# The profiler
Start it, run something, stop it: the report gives each function's
share of the samples, and the editor colours the hot ones in red.
`Profile.start ()`
`Profile.stop ()`
`Profile.report ()`
`Edit.view "micro/debugger/Profile.ml"`

# Watch
Any phrase, run five times a second, its value shown live; an int
gets its curve:
`Watch.view "Usage.used ()"`
`Watch.view "List.length Files.list"`
`Edit.view "micro/debugger/Watch.ml"`

# Trace
Each call of a function, with its arguments, then what it returns, in
the Log: turn it on, then click `Fact.fact 3` in this line. In a
module's pane, the right button's Trace on a function does the same,
and stops it the second time.
`Trace.on "Fact.fact"`
`Trace.off "Fact.fact"`
`Edit.view "micro/debugger/Trace.ml"`
