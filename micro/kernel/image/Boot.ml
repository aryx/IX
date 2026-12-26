(*s: micro/kernel/image/Boot.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The boot: the image is the kernel and micro-ml (micro/docs/boot.md).
 * On an empty disk it makes a file system; the files that come on the
 * console's input (Sources: the host's way in, the only one before the
 * screen) are written to it, replacing those of the same name. It
 * leaves its toplevel at the kernel's entry (Toplevel.serve), then
 * loads the modules that the disk's file init lists, one per line, each
 * run as it is loaded: the library's first, then the system's.
 *
 * dropped:
 * Against tiny-kernel's boot (TinyKernel): the programs the image
 * carries to repair a disk, the root as a union of the disk's, /boot's
 * and /dump's, and the second disk, of the sources.
 *)

(*****************************************************************************)
(* The files installed *)
(*****************************************************************************)

(*s: function [[Boot.install]] *)
let rec install (d : Cap.disk) : unit =
  match Sources.next () with
  | None -> ()
  | Some (file, text) ->
      Files.write d file text;
      install d
(*e: function [[Boot.install]] *)

(*****************************************************************************)
(* The modules loaded *)
(*****************************************************************************)

(*s: function [[Boot.load_file]] *)
(* A module's error said with its file: the compiler's, a file missing,
 * and an exception its initialization raised. That one is the loaded
 * modules', not the image's (Load): only a catch-all sees it, named
 * by its first field, as the toplevel names a phrase's. *)
let load_file (l : Load.t) (r : Cap.read) (file : string) : unit =
  try Load.load l file (Files.read r file) with
  | Lexer.Error (f, n, m) -> raise (Lexer.Error (f, n, m))
  | Emit.Error (f, m) -> raise (Emit.Error (f, m))
  | Not_found -> raise (Emit.Error (file, "not on the disk"))
  | e ->
      raise (Emit.Error (file, "exception " ^ field_ e 0 ^ " at its start"))
(*e: function [[Boot.load_file]] *)

(*****************************************************************************)
(* The boot *)
(*****************************************************************************)

(*s: function [[Boot.()]] *)
let () =
  let caps : Cap.t = Cap.boot () in
  let d = caps.disk in
  try
    if not (Files.formatted caps.read) then Files.format d;
    install d;
    let init = Sources.lines (Files.read caps.read "init") in
    let l = Load.create () in
    Toplevel.serve (Toplevel.create l caps);
    List.iter (load_file l caps.read) init
  with
  | Lexer.Error (f, l, m) ->
      print_string (f ^ ":" ^ string_of_int l ^ ": " ^ m ^ "\n");
      exit 1
  | Emit.Error (f, m) ->
      print_string (f ^ ": " ^ m ^ "\n");
      exit 1
  | Not_found ->
      print_string "boot: init not on the disk\n";
      exit 1
(*e: function [[Boot.()]] *)
(*e: micro/kernel/image/Boot.ml *)
