# u-IX in five slides
A whole system in under **10,000 lines**, in one language, u-ML.
Click `Slides.next ()` in the toolbar above with the middle button.

# One address space
No processes and no system calls: the kernel is a loader, a
collector and a file system, all in u-ML.
Protection comes from the types: a device is reached only through a
capability, such as `Cap.disk` or `Cap.audio`.

# The toplevel is the shell
A command is a phrase clicked in any text, its value in the Log:
`1 + 2`
`Utils.ls`

# Documents hold programs
A page holds elements, each the phrase that made it. Here is a
calculator on a slide:
{{Calc.element ()}}

# Layers removed
No C, no assembler, no linker, no window system, no shell language:
each is a layer t-IX pays for, and u-IX does without.
`Edit.view "micro/docs/pages/Talk.md"` shows this deck as one page.
