# u-IX
The mouse: **left** puts the caret, **middle** runs the phrase under
it, the line or the selection, **right** selects. A phrase is u-ML,
run by the toplevel with `env`, the capabilities; its value goes to
the Log.

# Looks
Select with the right button, then click a look with the middle one:
`Edit.look Texts.Heading`
`Edit.look Texts.Strong`
`Edit.look Texts.Emphasis`
`Edit.look Texts.Code`
`Edit.look Texts.Plain`
A file whose name ends in *.md* keeps its looks as Markdown's marks:
`Edit.store env` writes them, `Utils.cat env "micro/ui/Help.md"`
shows them.

On a trackpad, Option-click is the middle button, Command-click
the right one.

# Elements
Select a place with the right button, then click:
`Edit.insert (Calc.element ())`
A calculator in the page; Edit.store does not keep it.

# Pages
A page for each layer of u-IX, its commands to click:
`Edit.open_ env "micro/docs/pages/Machine.md"`
`Edit.open_ env "micro/docs/pages/Kernel.md"`
`Edit.open_ env "micro/docs/pages/Language.md"`
`Edit.open_ env "micro/docs/pages/Graphics.md"`
`Edit.open_ env "micro/docs/pages/Apps.md"`
