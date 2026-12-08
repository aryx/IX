(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Load.mli
 *)

type t = { types : Types.state; code : Compile.state }

let create () : t = { types = Types.create (); code = Compile.create () }

let write (a : int) (bytes : string) : unit =
  for i = 0 to String.length bytes - 1 do
    Mem.poke_byte (a + i) (Char.code bytes.[i])
  done

let run_checked (t : t) (file : string) (m : string)
    (items : Tree.item list) : unit =
  Compile.compile_module t.code file m items;
  let items, init, globals, globals_end = Compile.link t.code in
  let a = Heap.code (Compile.size items) in
  write a (Compile.place t.code a items);
  Heap.add_roots
    (Compile.address t.code globals)
    (Compile.address t.code globals_end);
  let run : unit -> unit = Mem.obj (Compile.address t.code init) in
  run ()

let load_module (t : t) (file : string) (m : string) (items : Tree.item list)
    : unit =
  run_checked t file m (Types.check_module t.types file m items)

let load (t : t) (file : string) (text : string) : unit =
  let m = Sources.module_name file in
  let items = Parser.parse file text in
  if Sources.is_interface file then Types.check_interface t.types file m items
  else load_module t file m items
