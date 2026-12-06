(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *)

(* A document saved and opened again: the platforms' Store (a
 * directory's files, through the capabilities), and File_menu's Save
 * over it. The directory is one made for the test, named in
 * $PLAYGROUND_STORE, two levels below one that is there: the store
 * makes it. *)

let t = Testo.create

(* (a name not taken: the pid comes back, and a run's directory stays;
 * old: the pid and Random.bits, unseeded, the same number each run, so a
 * pid seen before failed on EEXIST) *)
let rec made (n : int) : string =
  let name = Printf.sprintf "ix-store-%d-%d" (Unix.getpid ()) n in
  let d = Filename.concat (Filename.get_temp_dir_name ()) name in
  match Unix.mkdir d 0o755 with
  | () -> d
  | exception Unix.Unix_error (Unix.EEXIST, _, _) -> made (n + 1)

let fresh () =
  let d = made 0 in
  let dir = Filename.concat (Filename.concat d "not") "yet" in
  Unix.putenv "PLAYGROUND_STORE" dir;
  dir

let test_store (caps : File_menu.caps) () =
  let dir = fresh () in
  Alcotest.(check string) "the directory the environment says" dir (Store.dir caps);
  Alcotest.(check (list string)) "nothing yet, and no directory" [] (Store.stored caps);
  Alcotest.(check (option string)) "nothing to fetch" None (Store.fetch caps "a.office");
  let bytes = "office 1\n\000\001\255 bytes\nof any kind" in
  Store.store caps "b.office" "second";
  Store.store caps "a.office" bytes;
  Alcotest.(check (list string)) "listed, in order" [ "a.office"; "b.office" ] (Store.stored caps);
  Alcotest.(check (option string)) "the same bytes" (Some bytes) (Store.fetch caps "a.office");
  Store.store caps "a.office" "over it";
  Alcotest.(check (option string)) "stored over what was there" (Some "over it") (Store.fetch caps "a.office");
  (* a name is never a path *)
  Store.store caps "../up/there" "x";
  Store.store caps ".hidden" "y";
  Alcotest.(check (list string)) "in the directory, under names of its own" [ "_.._up_there"; "_.hidden"; "a.office"; "b.office" ] (Store.stored caps);
  Alcotest.(check bool) "and nowhere else" false (Sys.file_exists (Filename.concat (Filename.dirname dir) "up"))

let kind : File_menu.kind = { magic = "points 1"; extension = ".points" }

let test_save_as (caps : File_menu.caps) () =
  let _ = fresh () in
  let data = [ (1., 2., "a"); (-3.5, 0., "b\nc") ] in
  let current () = data in
  let c = Playground.initial_computer in
  let keys typed keys = { c with keyboard = { c.keyboard with typed; keys = Set_.of_list keys } } in
  (* Save, of a document with no name yet: the dialog *)
  let m, _ = File_menu.command caps kind ~current ~version:0 "Save" File_menu.start in
  Alcotest.(check bool) "it asks for a name" true (File_menu.busy m);
  let m, _ = File_menu.dialog caps kind (keys "notes" []) ~current ~version:0 m in
  let m, _ = File_menu.dialog caps kind (keys "" [ "Enter" ]) ~current ~version:0 m in
  Alcotest.(check bool) "the dialog is gone" false (File_menu.busy m);
  Alcotest.(check string) "the document has its name" "notes.points" (File_menu.title m);
  Alcotest.(check (list string)) "and is in the store" [ "notes.points" ] (Store.stored caps);
  let read : (float * float * string) list option =
    match Store.fetch caps "notes.points" with Some s -> Saved.of_string ~magic:kind.magic s | None -> None
  in
  Alcotest.(check bool) "its value read back" true (read = Some data);
  (* Save again: at once, to the same name *)
  let m, _ = File_menu.command caps kind ~current:(fun () -> []) ~version:0 "Save" m in
  Alcotest.(check bool) "no dialog" false (File_menu.busy m);
  let read : (float * float * string) list option =
    match Store.fetch caps "notes.points" with Some s -> Saved.of_string ~magic:kind.magic s | None -> None
  in
  Alcotest.(check bool) "written over" true (read = Some []);
  (* Open: the documents of this kind only *)
  Store.store caps "other.sheet" "sheet 1\n";
  let m, _ = File_menu.command caps kind ~current:(fun () -> []) ~version:0 "Open..." m in
  Alcotest.(check bool) "the dialog" true (File_menu.busy m);
  let m, _ = File_menu.dialog caps kind (keys "" [ "Escape" ]) ~current ~version:0 m in
  Alcotest.(check bool) "Escape closes it" false (File_menu.busy m)

(* a click in the dialog: pressed, then released, as the toolkit's
   widgets want; by default on its left button (Discard, Replace) *)
let panel : Widget.box = { Widget.x = 0.; y = 60.; w = 460.; h = 330. }

(* (each update at a time of its own: the toolkit's frame is one time's) *)
let ticks = ref 0

let click ?(x = 90.) ?(y = Widget.bottom panel +. 30.) caps (m : File_menu.t) ~version : File_menu.t * (float * float * string) list File_menu.result =
  let c = Playground.initial_computer in
  let at down click =
    incr ticks;
    let time = Playground.Time (Time.millis_to_posix (!ticks * 16)) in
    { c with time; mouse = { c.mouse with mx = x; my = y; mdown = down; mclick = click } }
  in
  let current () = [] in
  let m, _ = File_menu.dialog caps kind (at true false) ~current ~version m in
  File_menu.dialog caps kind (at false true) ~current ~version m

let test_not_saved (caps : File_menu.caps) () =
  let _ = fresh () in
  let current () = [ (1., 2., "a") ] in
  let c = Playground.initial_computer in
  let keys typed keys = { c with keyboard = { c.keyboard with typed; keys = Set_.of_list keys } } in
  (* a document started, version 0, not changed: New asks nothing *)
  let m = File_menu.kept ~version:0 File_menu.start in
  let _, r = File_menu.command caps kind ~current ~version:0 "New" m in
  Alcotest.(check bool) "unchanged, New at once" true (r = File_menu.New);
  (* changed, version 1: New asks, Escape cancels *)
  Alcotest.(check bool) "changed" true (File_menu.modified ~version:1 m);
  let m, r = File_menu.command caps kind ~current ~version:1 "New" m in
  Alcotest.(check bool) "changed, New asks first" true (File_menu.busy m && r = File_menu.Nothing);
  let m, r = File_menu.dialog caps kind (keys "" [ "Escape" ]) ~current ~version:1 m in
  Alcotest.(check bool) "Escape cancels" true ((not (File_menu.busy m)) && r = File_menu.Nothing);
  (* Discard: New after all *)
  let m, _ = File_menu.command caps kind ~current ~version:1 "New" m in
  let _, r = click caps m ~version:1 in
  Alcotest.(check bool) "Discard, then New" true (r = File_menu.New);
  (* saved, version 1 is kept *)
  let m, _ = File_menu.command caps kind ~current ~version:1 "Save" m in
  let m, _ = File_menu.dialog caps kind (keys "a" []) ~current ~version:1 m in
  let m, _ = File_menu.dialog caps kind (keys "" [ "Enter" ]) ~current ~version:1 m in
  Alcotest.(check bool) "saved" false (File_menu.modified ~version:1 m);
  (* Save As onto another document's name asks first *)
  Store.store caps "b.points" "b";
  let m, _ = File_menu.command caps kind ~current ~version:2 "Save As..." m in
  let m, _ = File_menu.dialog caps kind (keys "" [ "Backspace" ]) ~current ~version:2 m in
  let m, _ = File_menu.dialog caps kind (keys "b" []) ~current ~version:2 m in
  let m, _ = File_menu.dialog caps kind (keys "" [ "Enter" ]) ~current ~version:2 m in
  Alcotest.(check bool) "b is there: asked" true (File_menu.busy m && Store.fetch caps "b.points" = Some "b");
  let m, _ = click caps m ~version:2 in
  Alcotest.(check bool) "Replace: written over" true ((not (File_menu.busy m)) && Store.fetch caps "b.points" <> Some "b" && File_menu.title m = "b.points");
  Alcotest.(check bool) "and version 2 kept" false (File_menu.modified ~version:2 m)

(* the version File_menu keeps: a record's own, an amend's the same,
   an undo back to it the same again *)
let test_versions () =
  let h = Undo.start ~limit:10 "a" in
  let saved = Undo.version h in
  let h = Undo.amend "a, scrolled" h in
  Alcotest.(check bool) "amended, the same" true (Undo.version h = saved);
  let h = Undo.record ~name:(Some "Typing") "ab" h in
  Alcotest.(check bool) "recorded, another" true (Undo.version h <> saved);
  let h' = Undo.record ~name:(Some "Typing") "ac" (Undo.undo h) in
  Alcotest.(check bool) "undone, then another edit: another again" true (Undo.version h' <> Undo.version h && Undo.version h' <> saved);
  Alcotest.(check bool) "undone back to it, the same" true (Undo.version (Undo.undo h) = saved)

let tests (caps : File_menu.caps) =
  [
    t "a version a record's own, an amend's or an undo's the same" test_versions;
    t "documents stored, listed and fetched" (test_store caps);
    t "Save asks for a name once, then writes" (test_save_as caps);
    t "a document not saved: New asks first, Save As before replacing" (test_not_saved caps);
  ]
