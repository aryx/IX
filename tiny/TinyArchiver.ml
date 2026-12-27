(*s: tiny/TinyArchiver.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See TinyArchiver.mli
 *)
module M = TinyLibMachine
module E = TinyLibExecutable
module TSys = TinyLibSystem

(*s: type [[TinyArchiver.caps]] *)
type caps = < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr >
(*e: type [[TinyArchiver.caps]] *)

(*s: type [[TinyArchiver.archive]] *)
(* See TinyArchiver.mli. Half of tiny-ar is in TinyLibExecutable: this
 * type and its Archive module: encode(), which writes an archive's
 * bytes, and decode(), which reads them back. They are there because
 * tiny-lk reads archives too (TinyLinker.read() takes a library's
 * members by TinyLibExecutable.Archive.decode()), so the format is
 * written once, beside the objects' format. This file only makes an
 * archive of the files (archive()), lists its members (members()), and
 * drives the command line. *)
type archive = E.archive
(*e: type [[TinyArchiver.archive]] *)

(*s: constant [[TinyArchiver.usage]] *)
let usage = "usage: tiny-ar -o lib.a file.o... | tiny-ar -t lib.a"
(*e: constant [[TinyArchiver.usage]] *)
(*s: constant [[TinyArchiver.help]] *)
let help = usage ^ {|

tiny-ar keeps objects (of tiny-ml, tiny-cc or tiny-as) in one file, a
library, by their names and in their order. tiny-lk links them all, in that
order, as if each were given. With -t, tiny-ar prints the members' names.

In tiny/TinyLibCore/:
  tiny-ar -o stdlib.a Stdlib.o Char.o List.o    a library of three units
  tiny-ar -t stdlib.a                           Stdlib.o Char.o List.o
  tiny-lk -o prog start.o prog.o stdlib.a
|}
(*e: constant [[TinyArchiver.help]] *)

(*****************************************************************************)
(* The archive *)
(*****************************************************************************)

(*s: function [[TinyArchiver.contents]] *)
(* reads a file's bytes *)
let contents (caps : < Cap.open_in; .. >) (p : Fpath.t) : Common.blob =
  TSys.with_open_in caps (fun ch -> In_channel.input_all ch.ic) p
(*e: function [[TinyArchiver.contents]] *)

(*s: function [[TinyArchiver.archive]] *)
(* Makes an archive: each object under its file's base name, in
 * order. *)
let archive (caps : < Cap.open_in; .. >) (files : Fpath.t list) : archive =
  files |> List.map (fun (p : Fpath.t) ->
    (Fpath.to_string (Fpath.base p), contents caps p))
(*e: function [[TinyArchiver.archive]] *)

(*s: function [[TinyArchiver.members]] *)
let members (a : archive) : string list = List.map fst a
(*e: function [[TinyArchiver.members]] *)

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

(*s: function [[TinyArchiver.main]] *)
let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  match List.tl (Array.to_list argv) with
  | ("-h" | "--help") :: _ -> TSys.print caps help; Exit.OK
  | [ "-t"; lib ] ->
      (try
         contents caps (Fpath.v lib) |> E.Archive.decode |> members
         |> List.iter (fun name -> TSys.print caps (name ^ "\n"));
         Exit.OK
       with M.Error e -> Exit.Err (lib ^ ": " ^ e))
  | "-o" :: lib :: ((_ :: _) as files) ->
      (try
         let bytes = E.Archive.encode (archive caps (List.map Fpath.v files)) in
         TSys.write_file caps (Fpath.v lib) bytes;
         Exit.OK
       with M.Error e -> Exit.Err e)
  | _ -> TSys.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
(*e: function [[TinyArchiver.main]] *)

(*s: toplevel [[TinyArchiver]] *)
let () = TSys.main "tiny-ar" main
(*e: toplevel [[TinyArchiver]] *)
(*e: tiny/TinyArchiver.ml *)
