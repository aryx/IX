(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The screen's driver, by the machine's device 3: width by height
 * pixels, a byte each (red, green and blue in 3, 3 and 2 bits), which
 * the machine shows when given them. The pixels are a bytes of the
 * heap, Graphics' bitmap: show() gives the device their address, which
 * holds since IO does not allocate (as Disk does).
 *)

let width (_ : Cap.screen) : int = io_ 3 0 0 0
let height (_ : Cap.screen) : int = io_ 3 1 0 0

(* show s pixels: the screen becomes pixels, width * height bytes, a
 * row after the other. *)
let show (s : Cap.screen) (pixels : bytes) : unit =
  if Bytes.length pixels <> width s * height s then
    invalid_arg "Screen.show: not a screen's pixels";
  ignore (io_ 3 2 (Mem.addr pixels + 4) 0)
