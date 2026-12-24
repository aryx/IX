; Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL (see TinyMachineMain.ml)
;
; The font's bytes, for KGraphics: k_font() says where they are, and
; k_font_size() how many there are (as ML integers, 2n+1). The bytes
; are kfontdata.s's, between the labels font and font_end, which data2s
; makes from the Buildfile's FONT: Plan 9's default font, or another,
; such as fonts/grey.font, Ubuntu Mono with two bits a pixel
; (fonts/README.md).

k_font:
	la	r13, font
	shli	r13, r13, 1
	ori	r13, r13, 1
	ret
k_font_size:
	la	r13, font_end
	la	r12, font
	sub	r13, r13, r12
	shli	r13, r13, 1
	ori	r13, r13, 1
	ret
