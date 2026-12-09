# Graphics
A bitmap, shapes clipped to a rectangle, and one font, Plan 9's,
read from the disk at the boot. The screen is a bitmap the
machine shows.
`Edit.open_ env "micro/graphics/Graphics.mli"`
`Edit.open_ env "micro/graphics/Font.mli"`
A text's width in pixels:
`Graphics.text_width "u-IX"`

# The interface
Viewers in two tracks, each a menu and a body, both texts of the one
document model; the commands act on the last selection.
`Edit.open_ env "micro/ui/Texts.mli"`
`Edit.open_ env "micro/ui/Viewers.mli"`
`Edit.open_ env "micro/ui/Edit.mli"`
A file whose name ends in *.ml* or *.mli* is shown in OCaml's
colours, its keywords, comments, strings and capitalized names:
`Edit.open_ env "micro/ui/Syntax.ml"`

`Edit.open_ env "micro/ui/Help.md"`
