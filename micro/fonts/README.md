# u-IX's font

`plan9.hex` is the font u-IX draws its text with: Plan 9's default
font (Bigelow & Holmes' Lucida, `lucm/latin1.9`), 8 by 16 pixels, 1 bit
a pixel, the first face of t-IX's `tiny/TinyKernel/fonts/plan9.font`
(its README says how it was made). Copied as text, so that it goes on
u-IX's disk as the sources do:

    head -c 2048 tiny/TinyKernel/fonts/plan9.font | od -An -v -tx1 -w16 |
      tr -d ' ' > micro/fonts/plan9.hex

A line per character, ASCII's 128 in order; a line is the character's
16 rows, top first, a byte each in hexadecimal, a row's left pixel its
low bit. u-IX's `Font` reads it from the disk.
