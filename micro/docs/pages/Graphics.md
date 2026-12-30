# Graphics
A bitmap, shapes clipped to a rectangle, and one font, Plan 9's,
read from the disk at the boot. The screen is a bitmap the
machine shows.
`Edit.view "micro/graphics/Graphics.ml"`
`Edit.view "micro/graphics/Font.ml"`
A text's width in pixels:
`Graphics.text_width "u-IX"`

# The interface
Panes in two columns, each a toolbar and a body, both texts of the one
document model; the commands act on the last selection.
`Edit.view "micro/ui/Texts.ml"`
`Edit.view "micro/ui/Panes.ml"`
`Edit.view "micro/editor/Edit.ml"`
A file whose name ends in *.ml* is shown in OCaml's
colours, its keywords, comments, strings and capitalized names:
`Edit.view "micro/editor/Syntax.ml"`

`Edit.view "micro/system/Help.md"`
