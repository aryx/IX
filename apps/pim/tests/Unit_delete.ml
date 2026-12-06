(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Unit_delete.mli *)

type caps = Mail_window.caps

let store (caps : caps) : Items.t = Items.at (Items.place caps)

(* a frame with these keys down *)
let keys (l : string list) : Playground.computer =
  let c = Playground.initial_computer in
  { c with keyboard = { c.keyboard with keys = Set_.of_list l } }

(* the keys pressed in turn, each let go before the next *)
let press (update : Playground.computer -> 'm -> 'm) (m : 'm) (l : string list) : 'm =
  List.fold_left (fun m k -> update (keys []) (update (keys [ k ]) m)) m l

(* a store of the test's, named in $PIM_STORE, not yet made *)
let fresh () : unit =
  let d =
    Filename.concat (Filename.get_temp_dir_name ())
      (Printf.sprintf "ix-pim-delete-%d-%d" (Unix.getpid ()) (Random.bits ()))
  in
  Unix.mkdir d 0o755;
  Unix.putenv "PIM_STORE" (Filename.concat d "store")

let there caps id = Items.find caps (store caps) id <> None

let test_note (caps : caps) () =
  fresh ();
  List.iter
    (fun (id, title) -> Items.save caps (store caps) (Item.make ~id ~stamps:[ "note" ] [ ("title", title) ] "text"))
    [ ("note:a", "a"); ("note:b", "b") ];
  let update c m = fst (Notes_window.update caps c m) in
  let m = Notes_window.initial caps [ ("today", "2026-10-29") ] in
  (* the first note selected: Delete asks, n keeps it *)
  let m = press update m [ "Delete"; "n" ] in
  Alcotest.(check bool) "another key: kept" true (there caps "note:a");
  let _ = press update m [ "Delete"; "y" ] in
  Alcotest.(check bool) "y: gone" false (there caps "note:a");
  Alcotest.(check bool) "and only it" true (there caps "note:b")

let test_person (caps : caps) () =
  fresh ();
  Items.save caps (store caps)
    (Item.make ~id:"contact:carol@ix" ~stamps:[ "contact" ] [ ("name", "Carol"); ("email", "carol@ix") ] "");
  let update c m = fst (People_window.update caps c m) in
  let m = People_window.initial caps [] in
  let m = press update m [ "Delete" ] in
  Alcotest.(check bool) "asked, not yet gone" true (there caps "contact:carol@ix");
  let _ = press update m [ "y" ] in
  Alcotest.(check bool) "y: gone" false (there caps "contact:carol@ix")

let tests (caps : caps) =
  Testo.categorize "Delete"
    [
      Testo.create "a note: Delete asks, another key keeps it, y deletes it" (test_note caps);
      Testo.create "a person: Delete asks, y deletes them" (test_person caps);
    ]
