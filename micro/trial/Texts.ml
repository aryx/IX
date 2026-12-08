(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Texts.mli
 *)

type t = { contents : string }

let of_file (f : Files.t) : t = { contents = f.contents }

let contents (t : t) : string = t.contents

let rec matches (s : string) (word : string) (at : int) (i : int) : bool =
  i = String.length word || (s.[at + i] = word.[i] && matches s word at (i + 1))

let rec search_from (s : string) (word : string) (at : int) : int option =
  if at + String.length word > String.length s then None
  else if matches s word at 0 then Some at
  else search_from s word (at + 1)

let search (t : t) (word : string) (from : int) : int option =
  search_from t.contents word from
