#!/usr/bin/env python3
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The MD5 of a rectangle of a screendump (a binary PPM, P6), as
# md5sum's line: for a check whose screen also holds something that
# changes from run to run (make check-card-tiny-window: square's clock
# and tiny-machine's lines in the rio window), so only the part that
# must not change is compared. graphics.py's "until-region" steps use
# region() too.
#   region_md5.py X0 Y0 X1 Y1 FILE.ppm   (X1 and Y1 excluded)
import hashlib, sys

def region(data, x0, y0, x1, y1):
    magic, size, depth, pixels = data.split(b"\n", 3)
    w = int(size.split()[0])
    h = hashlib.md5()
    for y in range(y0, y1):
        h.update(pixels[3 * (y * w + x0):3 * (y * w + x1)])
    return h.hexdigest()

if __name__ == "__main__":
    x0, y0, x1, y1 = (int(a) for a in sys.argv[1:5])
    f = sys.argv[5]
    print(region(open(f, "rb").read(), x0, y0, x1, y1) + "  " + f.split("/")[-1])
