(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

let t = Testo.create

(* the tab's pieces done until there are none, as the window's worker
 * does: an exception out of Tab.step would end the test, as it ended
 * the browser *)
let rec settled caps (tab : Tab.t) : Tab.t = if Tab.busy tab then settled caps (Tab.step caps tab) else tab

(* a page that makes the engine fail: an about: page whose maker
 * raises, standing for a style sheet that overflows the stack *)
let test_failing_page caps () =
  let about (name : string) = if name = "boom" then failwith "boom" else Some "<title>fine</title><p>fine" in
  let tab = settled caps (Tab.go (Tab.empty 800. about) "about:fine") in
  Alcotest.(check bool) "a page that works" true (Tab.page tab <> None);
  let tab = settled caps (Tab.go tab "about:boom") in
  Alcotest.(check bool) "the failed page shown, in its tab" true
    (match Tab.page tab with Some p -> p.url = "about:boom" | None -> false);
  Alcotest.(check bool) "the tab goes on: back to the page before" true
    (let back = settled caps (Tab.back tab) in match Tab.page back with Some p -> p.url = "about:fine" | None -> false)

let () =
  Cap.main (fun caps ->
      Testo.interpret_argv ~project_name:"netscape" (fun _env ->
          [ t "a page that makes the engine fail: an error page in its tab" (test_failing_page caps) ]))
