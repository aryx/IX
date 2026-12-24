(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * A font: 128 characters (ASCII's) of 8 by 16 pixels, one bit a pixel,
 * read from a file of the disk (micro/fonts/README.md says its format:
 * a line per character, its 16 rows in hexadecimal).
 *)

(*****************************************************************************)
(* The font *)
(*****************************************************************************)

(* The rows of each character, a byte each, character after character. *)
type t = bytes

let chars : int = 128
let width : int = 8
let height : int = 16

(* The row y (0 the top) of the character c, its left pixel the low
 * bit; a character past the font's is drawn as '?'. *)
let row (f : t) (c : char) (y : int) : int =
  let c = if Char.code c >= chars then '?' else c in
  Char.code (Bytes.get f ((Char.code c * height) + y))

(*****************************************************************************)
(* Its file *)
(*****************************************************************************)

(* A character's line in the file: two hexadecimal digits a row, then
 * '\n'. *)
let line : int = (2 * height) + 1

let digit (c : char) : int =
  match c with
  | _ when c >= '0' && c <= '9' -> Char.code c - Char.code '0'
  | _ when c >= 'a' && c <= 'f' -> Char.code c - Char.code 'a' + 10
  | _ -> failwith "Font: not a hexadecimal digit"

(* Not_found when there is no such file, Failure when it is not a
 * font. *)
let load (r : Cap.read) (file : string) : t =
  let text = Files.read r file in
  let f = Bytes.make (chars * height) '\000' in
  if String.length text < chars * line then
    failwith ("Font: " ^ file ^ " is not a font");
  for i = 0 to (chars * height) - 1 do
    (* the character i / height's line, its row i mod height *)
    let at = ((i / height) * line) + (2 * (i mod height)) in
    let byte = (digit text.[at] * 16) + digit text.[at + 1] in
    Bytes.set f i (Char.chr byte)
  done;
  f
