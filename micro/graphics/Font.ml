(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Font.mli
 *)

type t = bytes

let width : int = 8
let height : int = 16

let digit (c : char) : int =
  if c >= '0' && c <= '9' then Char.code c - 48
  else if c >= 'a' && c <= 'f' then Char.code c - 87
  else failwith "Font: not a hexadecimal digit"

let load (d : Cap.disk) (file : string) : t =
  let text = Files.read d file in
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

let row (f : t) (c : char) (y : int) : int =
  let c = if Char.code c > 127 then '?' else c in
  Char.code (Bytes.get f ((Char.code c * height) + y))
