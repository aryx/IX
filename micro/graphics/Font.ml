(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A font: 128 characters (ASCII's) of 8 by 16 pixels, one bit a pixel,
 * read from a file of the disk (micro/fonts/README.md says its format:
 * a line per character, its 16 rows in hexadecimal).
 *)

type t = bytes

let width : int = 8
let height : int = 16

let digit (c : char) : int =
  if c >= '0' && c <= '9' then Char.code c - 48
  else if c >= 'a' && c <= 'f' then Char.code c - 87
  else failwith "Font: not a hexadecimal digit"

(* Not_found when there is no such file, Failure when it is not a
 * font. *)
let load (r : Cap.read) (file : string) : t =
  let text = Files.read r file in
  let f = Bytes.make (128 * height) '\000' in
  if String.length text < 128 * ((2 * height) + 1) then
    failwith ("Font: " ^ file ^ " is not a font");
  for i = 0 to (128 * height) - 1 do
    (* the character i / height's line, its row i mod height *)
    let at = ((i / height) * ((2 * height) + 1)) + (2 * (i mod height)) in
    let byte = (digit text.[at] * 16) + digit text.[at + 1] in
    Bytes.set f i (Char.chr byte)
  done;
  f

(* The row y (0 the top) of the character c, its left pixel the low
 * bit; a character past 127 is drawn as '?'. *)
let row (f : t) (c : char) (y : int) : int =
  let c = if Char.code c > 127 then '?' else c in
  Char.code (Bytes.get f ((Char.code c * height) + y))
