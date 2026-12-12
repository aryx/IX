# Graphics
A bitmap, shapes clipped to a rectangle, and one font, Plan 9's,
read from the disk at the boot. The screen is a bitmap the
machine shows.
`Edit.open_ "micro/graphics/Graphics.ml"`
`Edit.open_ "micro/graphics/Font.ml"`
A text's width in pixels:
`Graphics.text_width "u-IX"`

# The interface
Viewers in two tracks, each a menu and a body, both texts of the one
document model; the commands act on the last selection.
`Edit.open_ "micro/ui/Texts.ml"`
`Edit.open_ "micro/ui/Viewers.ml"`
`Edit.open_ "micro/ui/Edit.ml"`
A file whose name ends in *.ml* is shown in OCaml's
colours, its keywords, comments, strings and capitalized names:
`Edit.open_ "micro/ui/Syntax.ml"`

`Edit.open_ "micro/ui/Help.md"`
