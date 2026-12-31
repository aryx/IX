(*s: micro/kernel/image/Load.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The loader: a module's source compiled, linked to the modules loaded
 * before it by their names, written in the code area, and run. The
 * plan's loader read compiled modules from the disk; but the toplevel,
 * which is the shell, must compile what it is given anyway. So the
 * loader is micro-ml kept running: its checker's and its compiler's
 * tables are those of the modules loaded, a module's names are resolved
 * against them, and its code goes to the address the code area gives
 * (Heap.code()), with its globals made roots of the collector.
 *
 * The modules the loader loads are apart from those of the image that
 * runs it: a loaded List is not the image's List, and the image's
 * modules are not seen by the loaded ones. The image is the kernel and
 * micro-ml; the system is what it loads.
 *
 * dropped:
 * Against t-IX's way from a source to a running program (tiny-ml -c,
 * tiny-as, tiny-lk, tiny-ar, tiny-build, then the kernel's exec): the
 * object files and their relocations, the archives, the executable and
 * its file, the build file, and a process to run it in. A module loaded
 * runs in the one address space, and is never unloaded.
 *)

(*****************************************************************************)
(* The code area *)
(*****************************************************************************)

(*s: type [[Load.t]] *)
type t = { mutable types : Types.state; mutable code : Emit.state }

let create () : t = { types = Types.create (); code = Emit.create () }
(*e: type [[Load.t]] *)

(*s: function [[Load.write]] *)
let write (a : int) (bytes : string) : unit =
  Mem.blit (Mem.addr bytes + 4) a (String.length bytes)
(*e: function [[Load.write]] *)

(*s: function [[Load.name]] *)
(* The functions just placed named, for micro-machine -profile: each a
 * record of the code area, which does not move and is in a state
 * saved, linked to the records before it (Mem.names()): the next
 * record's address (0: none), the code's, the name's length, then its
 * bytes. *)
let name (at : int) (s : string) : unit =
  let r = Heap.code (12 + String.length s) in
  Mem.poke r (Mem.names ());
  Mem.poke (r + 4) at;
  Mem.poke (r + 8) (String.length s);
  write (r + 12) s;
  Mem.set_names r
(*e: function [[Load.name]] *)

(*****************************************************************************)
(* Loading *)
(*****************************************************************************)

(*s: function [[Load.run_checked]] *)
(* [run_checked t file m items]: the module m's items, checked already
 * (the toplevel's phrases are, by Types.check_phrase()), compiled,
 * loaded and run. Its globals are roots only if one is not a function:
 * a phrase is one function (Toplevel.run), so a session may run any
 * number of them without filling the table of the roots. *)
let run_checked (t : t) (file : string) (m : string)
    (items : Tree.item list) : unit =
  let rooted = Compile.has_values items in
  Compile.compile_module t.code file m items;
  let items, init, globals, globals_end = Compile.link t.code in
  let a = Heap.code (Compile.size items) in
  write a (Compile.place t.code a items);
  (*s: [[Load.run_checked()]] name the functions *)
  Compile.placed_names t.code |> List.iter (fun (at, s) -> name at s);
  (*e: [[Load.run_checked()]] name the functions *)
  if rooted then
    Heap.add_roots
      (Compile.address t.code globals)
      (Compile.address t.code globals_end);
  let run : unit -> unit = Mem.obj (Compile.address t.code init) in
  Compile.forget t.code items;
  Trap.free run
(*e: function [[Load.run_checked]] *)

(*s: function [[Load.load]] *)
(* [load t file text]: the module of file (Sources.module_name()), its
 * text compiled and loaded, then its initialization run. Raises what the
 * compiler raises (Lexer.Error, Emit.Error), Heap.Code_full, and
 * what the initialization raises. *)
let load (t : t) (file : string) (text : string) : unit =
  let m = Sources.module_name file in
  let items = Parser.parse file text in
  run_checked t file m (Types.check_module t.types file m items)
(*e: function [[Load.load]] *)

(*s: function [[Load.again]] *)
(* [again t file text]: load, in a session: the module may be loaded
 * already, and the new one then takes its name. The modules loaded
 * before keep the old one, whose code stays, so it is refused when their
 * types are made of its own (Types.user), as Oberon does not free a
 * module that another imports. When it fails, by an error or by what
 * its initialization raises, the tables are the ones of before, the old
 * module still there. The module is guarded (Types.resolve): unlike the
 * boot's, it cannot go around the types. *)
let again (t : t) (file : string) (text : string) : unit =
  let m = Sources.module_name file in
  let types = t.types and code = t.code in
  let user = Types.user types m in
  if user <> "" then
    raise
      (Emit.Error
         (file, "cannot be loaded again: " ^ user ^ " uses its types"));
  t.types <- Types.without types m;
  t.types.guarded <- true;
  t.code <- Compile.without code m;
  try load t file text
  with e ->
    t.types <- types;
    t.code <- code;
    raise e
(*e: function [[Load.again]] *)
(*e: micro/kernel/image/Load.ml *)
