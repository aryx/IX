(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineWeb.mli *)

module Js = Js_of_ocaml.Js
module U = Js_of_ocaml.Js.Unsafe

let call o name args = U.meth_call o name args
let str s = U.inject (Js.string s)
let get o name = U.get o (Js.string name)
let document = get U.global "document"
let element id = call document "getElementById" [| str id |]
let listen o name f =
  ignore
    (call o "addEventListener" [| str name; U.inject (Js.wrap_callback f) |])
(* whether the page has the element asked for (getElementById's null) *)
let present e = Js.Opt.test (Obj.magic e : U.any Js.opt)
let now () : float =
  Js.float_of_number (call (get U.global "performance") "now" [||])

(*****************************************************************************)
(* The console: the machine's bytes as the page's text *)
(*****************************************************************************)

(* the last [kept] bytes; a backspace takes one back *)
let kept = 20000
let text = Buffer.create 1024
let text_changed = ref false

let put ch =
  (match ch with
   | '\b' ->
       if Buffer.length text > 0 then
         Buffer.truncate text (Buffer.length text - 1)
   | '\r' -> ()
   | ch -> Buffer.add_char text ch);
  if Buffer.length text > 2 * kept then begin
    let last = Buffer.sub text (Buffer.length text - kept) kept in
    Buffer.clear text; Buffer.add_string text last
  end;
  text_changed := true

(* the line being typed, a terminal's (see the keys), shown after the
 * text with its cursor: an element of its own (the page's style makes
 * it a block that blinks), put back after the text each time, since
 * setting the text removes it *)
let line = Buffer.create 80
let cursor = lazy (
  let c = call document "createElement" [| str "span" |] in
  U.set c (Js.string "id") (Js.string "cursor");
  U.set c (Js.string "textContent") (Js.string "\xc2\xa0");
  c)

let show_text () =
  if !text_changed then begin
    text_changed := false;
    let e = element "console" in
    U.set e (Js.string "textContent")
      (Js.bytestring (Buffer.contents text ^ Buffer.contents line));
    ignore (call e "appendChild" [| U.inject (Lazy.force cursor) |]);
    U.set e (Js.string "scrollTop") (get e "scrollHeight")
  end

let status s =
  U.set (element "status") (Js.string "textContent") (Js.string s)

(*****************************************************************************)
(* The keys and the mouse *)
(*****************************************************************************)

(* a key's byte: the arrows 128 to 131 (up, down, left, right),
 * tiny-machine's choice; control with a letter its control character *)
let key_byte e =
  let key = Js.to_string (get e "key")
  and ctrl = Js.to_bool (get e "ctrlKey") in
  match key with
  | "Enter" -> Some 10
  | "Backspace" -> Some 8
  | "Tab" -> Some 9
  | "Escape" -> Some 27
  | "Delete" -> Some 127
  | "ArrowUp" -> Some 128
  | "ArrowDown" -> Some 129
  | "ArrowLeft" -> Some 130
  | "ArrowRight" -> Some 131
  | _ when String.length key = 1 && Char.code key.[0] < 127 ->
      let c = Char.code key.[0] in
      if Js.to_bool (get e "metaKey") then None
      else if ctrl then Some (c land 31)
      else Some c
  | _ -> None

(* whether a program has drawn on the screen (a pixel not black), and
 * whether the keys are the screen's: it has the focus, and is drawn on *)
let lit = ref false
let screen_keys () =
  !lit && get document "activeElement" == element "screen"

(* a terminal's key: the line edited and echoed, given at Enter; ^C at
 * once, as a terminal's interrupt (tiny-kernel kills the program
 * running) *)
let terminal_key (mc : TinyMachineDevices.machine) b =
  (match b with
   | 3 -> TinyMachineDevices.console_type mc.cons "\003"
   | 8 | 127 ->
       if Buffer.length line > 0 then
         Buffer.truncate line (Buffer.length line - 1)
   | 10 ->
       Buffer.add_char line '\n';
       Buffer.add_buffer text line;
       TinyMachineDevices.console_type mc.cons (Buffer.contents line);
       Buffer.clear line
   | b when b >= 32 && b < 127 -> Buffer.add_char line (Char.chr b)
   | _ -> ());
  text_changed := true

(* the line the page types for the person (its param typed), once the
 * shell's first prompt is on the console: typed before it, the line
 * would be shown above the kernel's own first lines *)
let type_at_prompt (mc : TinyMachineDevices.machine) (typed : string ref) :
    unit =
  let n = Buffer.length text in
  if !typed <> "" && n >= 2 && Buffer.sub text (n - 2) 2 = "$ " then begin
    String.iter (fun c -> terminal_key mc (Char.code c)) (!typed ^ "\n");
    typed := ""
  end

let listen_keys (mc : TinyMachineDevices.machine) =
  listen document "keydown" (fun e ->
    (* Alt with a letter is Escape then the letter: Emacs's Meta, M-x.
     * The letter is the key's place (code: KeyX), as macOS's Option
     * makes another character of it (Option-x is ≈) *)
    let code = Js.to_string (get e "code") in
    let meta =
      Js.to_bool (get e "altKey") && String.length code = 4
      && String.sub code 0 3 = "Key" && screen_keys () in
    if meta then begin
      TinyMachineDevices.console_type mc.cons
        ("\027" ^ String.lowercase_ascii (String.sub code 3 1));
      ignore (call e "preventDefault" [||])
    end else
    match key_byte e with
    | Some b ->
        if screen_keys () then
          TinyMachineDevices.console_type mc.cons (String.make 1 (Char.chr b))
        else terminal_key mc b;
        ignore (call e "preventDefault" [||])
    | None -> ())

(* the place in the canvas's own pixels (the page may show it larger);
 * the browser's buttons are 1 left, 2 right, 4 middle, the machine's 1
 * left, 2 middle, 4 right, as Plan 9's *)
let listen_mouse (mc : TinyMachineDevices.machine) canvas =
  let int_of o name : int = truncate (Js.float_of_number (get o name)) in
  let moved e =
    let scaled v shown full = if shown > 0 then v * full / shown else v in
    let x =
      scaled (int_of e "offsetX") (int_of canvas "clientWidth")
        TinyMachineDevices.width
    and y =
      scaled (int_of e "offsetY") (int_of canvas "clientHeight")
        TinyMachineDevices.height
    and b = int_of e "buttons" in
    TinyMachineDevices.mouse_set mc.mouse x y
      ((b land 1) lor (if b land 2 <> 0 then 4 else 0)
       lor (if b land 4 <> 0 then 2 else 0));
    ignore (call e "preventDefault" [||]) in
  List.iter (fun name -> listen canvas name moved)
    [ "mousemove"; "mousedown"; "mouseup" ];
  (* The wheel, and two fingers on a trackpad: an arrow key a step, up or
   * down, as tiny-machine's window sends them (TinyMachineWindow.ml). A
   * trackpad gives many small moves: they are added up, a step each 40
   * pixels (or each line, when the browser counts in lines). Only when
   * the keys are the screen's: before a program draws, the page's
   * terminal edits the line, and an arrow given to the console would
   * go unseen before the next line typed (ls a "not found" after the
   * page was scrolled over the canvas); the wheel then scrolls the
   * page. *)
  let wheel = ref 0. in
  listen canvas "wheel" (fun e ->
    if screen_keys () then begin
      let dy = Js.float_of_number (get e "deltaY") in
      wheel := !wheel +. (if int_of e "deltaMode" = 0 then dy /. 40. else dy);
      let steps = truncate !wheel in
      wheel := !wheel -. float_of_int steps;
      for _i = 1 to min 8 (abs steps) do
        TinyMachineDevices.console_type mc.cons
          (String.make 1 (Char.chr (if steps < 0 then 128 else 129)))
      done;
      ignore (call e "preventDefault" [||])
    end);
  (* (the focus by hand: the default, prevented above, would give it) *)
  listen canvas "mousedown" (fun _ -> ignore (call canvas "focus" [||]));
  listen canvas "contextmenu" (fun e -> ignore (call e "preventDefault" [||]))

(*****************************************************************************)
(* The screen: a canvas *)
(*****************************************************************************)

(* A canvas's pixel is four bytes, red, green, blue and how opaque: as
 * one word of 32 bits (the browsers' machines being little-endian),
 * the screen's byte is one store, through the table of its 256 colours *)
type screen = {
  context : U.any;
  picture : U.any;
  words : U.any;
  (* the 256 colours as words, a Uint32Array *)
  palette : U.any;
  (* the screen's bytes last shown, a Uint8Array *)
  shown : U.any;
  mutable first : bool;
}

(* [update(memory, at, n, shown, words, palette, all)], in JavaScript:
 * the screen's n bytes at [at] of the memory's Uint8Array compared with
 * those shown, each one changed (all of them when [all]) kept and
 * turned into its pixel; 0 if none changed, else 1, or 3 when a pixel
 * is not black.
 * opti: the memory a Bigarray (since TinyMachineCPU's D1), a byte read
 * in OCaml is js_of_ocaml's caml_ba_get_1, and the screen a string
 * made each frame cost 60% of a busy page without the JIT (2 to 3
 * million instructions a second in Chrome; the interpreter's loop runs
 * 12): this is one pass over typed arrays.
 * old: let pixels = TinyMachineCPU.sub_string m.mem screen n in
 *      if pixels <> s.shown then (s.shown <- pixels; for i ... done) *)
let update : U.any =
  U.js_expr
    {|(function (m, at, n, shown, words, palette, all) {
        var changed = 0, any = 0;
        for (var i = 0; i < n; i++) {
          var c = m[at + i];
          if (all || c !== shown[i]) {
            shown[i] = c; words[i] = palette[c]; changed = 1; }
        }
        if (!changed) return 0;
        for (var i = 0; i < n; i++) any |= shown[i];
        return any ? 3 : 1;
      })|}

let screen_open canvas =
  (* The canvas takes the machine's size, whatever the page gave it:
   * on a canvas of 640 by 480 (docs/t-ix.html's, after the screen
   * became 1024 by 768) the picture was cut and the mouse, scaled by
   * the two sizes, was right of and below the pointer. *)
  U.set canvas (Js.string "width") TinyMachineDevices.width;
  U.set canvas (Js.string "height") TinyMachineDevices.height;
  let context = call canvas "getContext" [| str "2d" |] in
  let picture =
    call context "createImageData"
      [| U.inject TinyMachineDevices.width;
         U.inject TinyMachineDevices.height |] in
  let words =
    U.new_obj (get U.global "Uint32Array")
      [| U.inject (get (get picture "data") "buffer") |] in
  let c k = Char.code TinyMachineDevices.colours.[k] in
  let palette =
    U.new_obj (get U.global "Uint32Array") [| U.inject 256 |] in
  for i = 0 to 255 do
    U.set palette i
      ((255 lsl 24) lor (c ((3 * i) + 2) lsl 16) lor (c ((3 * i) + 1) lsl 8)
       lor c (3 * i))
  done;
  let shown =
    U.new_obj (get U.global "Uint8Array")
      [| U.inject (TinyMachineDevices.width * TinyMachineDevices.height) |] in
  { context; picture; words; palette; shown; first = true }

let screen_show s (m : TinyMachineCPU.machine) =
  let n = TinyMachineDevices.width * TinyMachineDevices.height in
  (* (a Bigarray's typed array, js_of_ocaml's field data) *)
  let bytes = get (Obj.magic m.mem) "data" in
  let r : int =
    U.fun_call update
      [| bytes; U.inject TinyMachineDevices.screen; U.inject n; s.shown;
         s.words; s.palette; U.inject (Js.bool s.first) |] in
  s.first <- false;
  if r <> 0 then begin
    lit := r = 3;
    ignore
      (call s.context "putImageData"
         [| U.inject s.picture; U.inject 0; U.inject 0 |])
  end

(* an address's answer, whatever its status: the response and its
 * bytes; k with None if there is none *)
let fetch_response name k =
  let failed _ = k None in
  let got response =
    let bytes buffer =
      k (Some (response,
               Js_of_ocaml.Typed_array.String.of_arrayBuffer buffer)) in
    ignore
      (call (call response "arrayBuffer" [||]) "then"
         [| U.inject (Js.wrap_callback bytes);
            U.inject (Js.wrap_callback failed) |]) in
  ignore
    (call (call U.global "fetch" [| str name |]) "then"
       [| U.inject (Js.wrap_callback got); U.inject (Js.wrap_callback failed) |])

(* a file from beside the page, its bytes; k with None if it is not there *)
let fetch name k =
  fetch_response name (function
    | Some (response, bytes) when Js.to_bool (get response "ok") ->
        k (Some bytes)
    | _ -> k None)

(* a response as HTTP's, for www: its status and its Content-Type (the
 * headers a page may read of another site's, CORS's safe ones) *)
let http_answer response bytes =
  let kind : Js.js_string Js.t Js.opt =
    call (get response "headers") "get" [| str "content-type" |] in
  Http.response (get response "status")
    (Js.Opt.case kind (fun () -> [])
       (fun k -> [ "Content-Type", Js.to_string k ]))
    bytes

(*****************************************************************************)
(* The network: the wire's other end is the page *)
(*****************************************************************************)

(* What the machine's wire leads to (TinyMachinePeer: tiny-kernel's own
 * stack, by OCaml, with its answers to a ping and to port 70). The
 * page gives it its documents, which is where the Internet comes in:
 * a name is a file beside the page (get); "GET address HTTP/1.0" a web
 * page for tiny-kernel's browser, and "img w h address" a picture of
 * it. The machine speaks IL to this end of its wire, and this end asks
 * the Internet as a page may: by fetch, from the sites that allow it.
 * Names, TLS, HTTP, JSON and a picture's format are the browser's. *)

(* a picture loaded by the browser, at the size [size] gives from its
 * own (w and h), drawn on a canvas that is not shown and read back, a
 * byte a pixel, each the nearest of the screen's 256 colours (no
 * dithering). k with its width, its height, its rows; None if it
 * cannot be had *)
let picture_sized url size k =
  let img = U.new_obj (get U.global "Image") [||] in
  U.set img (Js.string "crossOrigin") (Js.string "anonymous");
  listen img "error" (fun _ -> k None);
  listen img "load" (fun _ ->
    let iw : int = get img "naturalWidth"
    and ih : int = get img "naturalHeight" in
    if iw <= 0 || ih <= 0 then k None
    else begin
      let w, h = size iw ih in
      let canvas = call document "createElement" [| str "canvas" |] in
      U.set canvas (Js.string "width") w; U.set canvas (Js.string "height") h;
      let context = call canvas "getContext" [| str "2d" |] in
      (* (white under a picture with holes) *)
      U.set context (Js.string "fillStyle") (Js.string "white");
      ignore
        (call context "fillRect"
           [| U.inject 0; U.inject 0; U.inject w; U.inject h |]);
      ignore
        (call context "drawImage"
           [| U.inject img; U.inject 0; U.inject 0; U.inject w; U.inject h |]);
      match
        (try
           Some
             (get
                (call context "getImageData"
                   [| U.inject 0; U.inject 0; U.inject w; U.inject h |])
                "data")
         with _ -> None)
      with
      | None -> k None
      | Some data ->
          let at i : int = U.get data i in
          k (Some (w, h,
                   String.init (w * h) (fun i ->
                     Char.chr
                       (TinyMachineDevices.nearest (at (4 * i))
                          (at ((4 * i) + 1)) (at ((4 * i) + 2))))))
    end);
  U.set img (Js.string "src") (Js.string url)

(* The files the machine put (put): in the browser's storage, under
 * tiny-machine/ and their name, so that they are there when the page
 * is loaded again, which is a stop of the machine. Bytes as they are:
 * a byte a character of the stored string (Js.bytestring). *)
let storage () = get U.global "localStorage"
let stored_key name = "tiny-machine/" ^ name

let store name bytes =
  if name = "" || name.[0] = '.' || String.contains name '/' then
    "a name has no / and no . first"
  else
    try
      ignore
        (call (storage ()) "setItem"
           [| str (stored_key name); U.inject (Js.bytestring bytes) |]);
      ""
    with _ -> "this page's browser keeps no more"

let stored name : string option =
  let v : Js.js_string Js.t Js.opt =
    call (storage ()) "getItem" [| str (stored_key name) |] in
  Option.map Js.to_bytestring (Js.Opt.to_option v)

(* the names put, sorted *)
let stored_names () =
  let st = storage () in
  let n : int = get st "length" in
  let prefix = stored_key "" in
  let p = String.length prefix in
  List.init n (fun i -> Js.to_string (call st "key" [| U.inject i |]))
  |> List.filter (fun k -> String.length k > p && String.sub k 0 p = prefix)
  |> List.map (fun k -> String.sub k p (String.length k - p))
  |> List.sort compare

(* a line's document: the messages given to [messages], when they are
 * there. [www] is where the page's own documents are.
 * "GET address HTTP/1.0" is a web page for tiny-kernel's browser,
 * fetched by this page (Wikipedia's REST HTML allows it; a site that
 * does not allow other pages to fetch it, by CORS, cannot be reached
 * from here) and answered as HTTP's response; if the fetch fails, a
 * kept copy beside the page answers *)
let peer_document www line messages =
  let name ok =
    if line = "" || line.[0] = '.' || String.contains line '/' then None
    else Some ok in
  match TinyMachinePeer.www_picture_request line with
  | Some (w, h, url) ->
    (* a page's picture at the size asked; a kept copy beside the page
     * when the site does not allow this page to read its pictures *)
    let answer = function
      | Some (w, h, pixels) ->
          messages (TinyMachinePeer.picture "" w h pixels)
      | None -> messages (TinyMachinePeer.picture "" 0 0 "") in
    if w = 0 then answer None
    else
      picture_sized url (fun _ _ -> w, h) (function
        | Some p -> answer (Some p)
        | None ->
            match TinyMachinePeer.www_picture_kept url with
            | Some name ->
                picture_sized (www ^ name) (fun _ _ -> w, h) answer
            | None -> answer None)
  | None ->
  if TinyMachinePeer.www_request line <> None then begin
    let url = Option.get (TinyMachinePeer.www_request line) in
    let failed () =
      messages
        (TinyMachinePeer.messages
           (TinyMachinePeer.www_failed
              ("www: " ^ url ^ ": not reached\n(no network, or the site "
               ^ "does not allow a web page to fetch it)\n"))) in
    fetch_response url (function
      | Some (response, bytes) ->
          messages (TinyMachinePeer.messages (http_answer response bytes))
      | None ->
          match TinyMachinePeer.www_kept url with
          | Some kept ->
              fetch (www ^ kept) (function
                | Some page ->
                    messages
                      (TinyMachinePeer.messages
                         (TinyMachinePeer.www_kept_response kept page))
                | None -> failed ())
          | None -> failed ())
  end
  (* the empty line, Gopher's menu: what was put *)
  else if line = "" then
    messages
      (TinyMachinePeer.messages
         (String.concat "" (List.map (fun n -> n ^ "\n") (stored_names ()))))
  else
    match name line, stored line with
    | _, Some text -> messages (TinyMachinePeer.messages text)
    | None, None -> messages [ "get: no " ^ line ^ "\n" ]
    | Some name, None ->
        fetch (www ^ name) (function
          | Some text -> messages (TinyMachinePeer.messages text)
          | None -> messages [ "get: no " ^ name ^ "\n" ])

(*****************************************************************************)
(* The wire, drawn *)
(*****************************************************************************)

(* A network does not show itself as a screen does. So the page draws
 * the wire: the machine at the left, this page's end at the right, a
 * dot for each packet, which crosses in half a second of the page's
 * time (the packet itself took 5 ms of the machine's: too fast to
 * see), and falls when it is lost; under it, each packet's line, as
 * tiny-machine -net-trace says it. A page without these elements has
 * the network all the same. *)
type dot = {
  born : float;
  to_machine : bool;
  lost : bool;
  colour : string;
}

let dots = ref []
let lost = ref 0
let wire_lines = ref []
let wire_changed = ref false
let crossing = 500.

let wire_said dir packet =
  let line = TinyMachinePeer.net_describe packet in
  (* (without ", from 10.0.0.2 to 10.0.0.1": the direction says it) *)
  let line =
    if String.length line > 27
       && String.sub line (String.length line - 27) 7 = ", from "
    then String.sub line 0 (String.length line - 27)
    else line in
  let starts p = String.starts_with p line in
  let colour =
    if dir = "x" then "#cc0000"
    else if starts "data" then "#0055aa"
    else if starts "query" || starts "state" then "#dd8800"
    else if starts "echo" then "#222222"
    else if starts "ack" then "#999999"
    else "#228822" in
  dots :=
    { born = now (); to_machine = dir <> ">"; lost = dir = "x"; colour }
    :: !dots;
  (* the button says how many it lost *)
  if dir = "x" then begin
    incr lost;
    let button = element "lose" in
    if present button then
      U.set button (Js.string "textContent")
        (Js.string
           (Printf.sprintf "lose the next packet (%d lost so far)" !lost))
  end;
  wire_lines :=
    (dir ^ " " ^ line)
    :: (match !wire_lines with
        | a :: b :: c :: d :: e :: f :: g :: _ -> [ a; b; c; d; e; f; g ]
        | l -> l);
  wire_changed := true

let wire_show () =
  let canvas = element "wire" in
  if present canvas then begin
    let t = now () in
    let was = !dots <> [] in
    dots := List.filter (fun d -> t -. d.born < crossing) !dots;
    if was || !wire_changed then begin
      let c = call canvas "getContext" [| str "2d" |] in
      let set name v = U.set c (Js.string name) (Js.string v) in
      let w : int = get canvas "width" and h : int = get canvas "height" in
      ignore
        (call c "clearRect"
           [| U.inject 0; U.inject 0; U.inject w; U.inject h |]);
      set "strokeStyle" "#444444"; set "fillStyle" "#444444";
      set "font" "12px sans-serif";
      ignore (call c "beginPath" [||]);
      ignore (call c "moveTo" [| U.inject 100; U.inject 20 |]);
      ignore (call c "lineTo" [| U.inject (w - 130); U.inject 20 |]);
      ignore (call c "stroke" [||]);
      ignore
        (call c "fillText" [| str "the machine"; U.inject 4; U.inject 18 |]);
      ignore
        (call c "fillText" [| str "10.0.0.2"; U.inject 4; U.inject 34 |]);
      ignore
        (call c "fillText"
           [| str "this page: the Internet"; U.inject (w - 126);
              U.inject 18 |]);
      ignore
        (call c "fillText"
           [| str "10.0.0.1"; U.inject (w - 126); U.inject 34 |]);
      List.iter (fun d ->
        let f = (t -. d.born) /. crossing in
        let along = if d.lost then Float.min f 0.5 else f in
        let along = if d.to_machine then 1. -. along else along in
        let x = 100. +. (along *. float_of_int (w - 230)) in
        let y =
          if d.lost && f > 0.5 then
            20. +. ((f -. 0.5) *. 2. *. float_of_int (h - 24))
          else 20. in
        set "fillStyle" d.colour;
        ignore (call c "beginPath" [||]);
        ignore
          (call c "arc"
             [| U.inject x; U.inject y; U.inject 4; U.inject 0;
                U.inject 6.3 |]);
        ignore (call c "fill" [||])) !dots
    end;
    if !wire_changed then begin
      wire_changed := false;
      let log = element "wirelog" in
      if present log then
        U.set log (Js.string "textContent")
          (Js.string (String.concat "\n" (List.rev !wire_lines)))
    end
  end

(*****************************************************************************)
(* The loop: a frame's instructions, then what is shown *)
(*****************************************************************************)

(* the milliseconds of a frame the machine may take *)
let budget = 12.

(* The page's speed, in instructions per second: TinyMachine's with a
 * window. Under node the machine runs 30 to 49 million a second on an
 * M3 Pro (tests/TinyMachine_bench.sh); a browser that cannot keep up
 * says so in the status line. At the 8 million of before, building
 * tiny-kernel in /src took an hour and a half of the page's time. *)
let page_rate = 20_000_000

(* With the JIT, the page's speed is the browser's: a part of the CPU's
 * loop alone (TinyMachineDevices.host_speed), measured before the boot,
 * as tiny-machine's window measures its host. The part is the window's
 * by the JIT (TinyMachineMain's jit_window_share, 0.2), less for a
 * frame's other work: under node the loop ran 190 million a second,
 * the sessions of tetris and officedraw 43 and 46. The interpreter's
 * loop says too little under JavaScript (7 million a second, where its
 * sessions run 22): without the JIT the page keeps page_rate. *)
let jit_share = 0.15

(* how the speed was chosen, for the status line: the measure's, or
 * the page's own *)
let measured = ref false

(* A disk as the page uses it: grown to 64 MB, as tiny/Makefile
 * grows a run's (run.img), since the fetched disk is as small as its
 * files allow. tiny-kernel's file system takes the whole disk (KFS's
 * fs_mount), and building it in /src needs 29 MB where src.img has 8.
 * The bytes added are the browser's memory only. *)
let disk_size = 64 * 1024 * 1024
let grown disk =
  let n = String.length disk in
  let b = TinyMachineCPU.memory (max disk_size n) in
  TinyMachineCPU.blit_string disk 0 b 0 n;
  b

let run image disks www (typed : string) =
  let on_open (k : TinyMachineDevices.console) = k.opened <- true in
  (* the wire's other end, which gives packets to the machine it is
   * called by: by a reference *)
  let machine = ref None in
  let give after packet =
    Option.iter (fun mc -> TinyMachineDevices.net_give mc ~after packet)
      !machine in
  let peer =
    TinyMachinePeer.create ~give ~said:wire_said
      ~document:(peer_document www) ~store ~outside:None in
  let mc : TinyMachineDevices.machine =
    TinyMachineDevices.create ~put ~on_open
      ~send:(Some (TinyMachinePeer.send peer)) ~hear:ignore ~disks
      ~events:None
      image in
  machine := Some mc;
  (* the page's button: the peer's next packet is lost *)
  let button = element "lose" in
  if present button then
    listen button "click" (fun _ -> TinyMachinePeer.lose peer 1);
  let env = TinyMachineDevices.env mc in
  let canvas = element "screen" in
  let screen = screen_open canvas in
  listen_keys mc; listen_mouse mc canvas;
  text_changed := true;
  let last = ref (now ()) and running = ref true in
  let typed = ref typed in
  (* the speed shown: the instructions and the time since it was said *)
  let done_ = ref 0 and since = ref (now ()) in
  (* the mouse's look a program asked for (www over a link): the
   * canvas's *)
  let cursor = ref 0 in
  let rec frame _ =
    let start = now () in
    (* a quarter of a second at most: a page left and come back to *)
    let due =
      truncate
        (float_of_int !TinyMachineDevices.rate
         *. Float.min 0.25 ((start -. !last) /. 1000.)) in
    last := start;
    (try
       let n = ref 0 in
       while !n < due && now () -. start < budget do
         TinyMachineDevices.ticks mc env (min 4096 (due - !n));
         n := !n + min 4096 (due - !n)
       done;
       done_ := !done_ + !n
     with
     | TinyMachineDevices.Halt code ->
         running := false;
         status
           (Printf.sprintf
              "the machine halted (%d); reload the page to boot it again"
              code)
     | TinyLibMachine.Error e ->
         running := false; status ("tiny-machine: " ^ e));
    type_at_prompt mc typed;
    screen_show screen mc.cpu; show_text (); wire_show ();
    if mc.mouse.cursor <> !cursor then begin
      cursor := mc.mouse.cursor;
      U.set (get canvas "style") (Js.string "cursor")
        (Js.string (if !cursor = 1 then "pointer" else "default"))
    end;
    if !running then begin
      if start -. !since > 1000. then begin
        (* of the speed the machine is meant to have *)
        let percent =
          truncate
            (100. *. float_of_int !done_
             /. ((start -. !since) /. 1000.
                 *. float_of_int !TinyMachineDevices.rate)) in
        let speed =
          Printf.sprintf "%d million instructions a second%s"
            (!TinyMachineDevices.rate / 1_000_000)
            (if !measured then ", measured for this browser" else "") in
        status
          (if percent >= 97 then "Running at full speed: " ^ speed ^ "."
           else
             Printf.sprintf
               "Running at %d%% of full speed here (%s): everything that \
                much slower."
               percent speed);
        done_ := 0; since := start
      end;
      ignore
        (call U.global "requestAnimationFrame"
           [| U.inject (Js.wrap_callback frame) |])
    end in
  frame ()

let () =
  let search =
    U.new_obj (get U.global "URLSearchParams")
      [| U.inject (get (get U.global "location") "search") |] in
  let text v =
    Js.Opt.to_option
      (Js.Opt.map (Js.Opt.option (Js.Optdef.to_option v)) Js.to_string) in
  let page = Js.Optdef.to_option (get U.global "tiny_machine") in
  let param name =
    match page with
    | Some o -> text (get o name)
    | None ->
        Js.Opt.to_option
          (Js.Opt.map (call search "get" [| str name |]) Js.to_string) in
  let image = Option.value (param "image") ~default:"boot.img" in
  (* the speed the page asks for, in millions, as TinyMachine's -rate:
   * t6's page asks for 8, since t6 never sleeps and a browser does not
   * always give it 20 *)
  (* the JIT (jit/js/TinyMachineJitJs.mli), unless the address says jit=0
   * (the address's, even where the page's variable gives the rest): the
   * interpreter alone, to compare *)
  let jit =
    Js.Opt.to_option (call search "get" [| str "jit" |])
    |> Option.map Js.to_string <> Some "0" in
  if jit then TinyMachineJitJs.start ();
  (* the speed at the start, as u-ix.html's page measures it
   * (MicroMachineWeb.host_speed), said while the image comes *)
  let host = TinyMachineDevices.host_speed (fun () -> now () /. 1000.) in
  TinyMachineDevices.rate :=
    (match Option.bind (param "rate") int_of_string_opt with
     | Some n when n > 0 -> n * 1_000_000
     | _ when jit ->
         measured := true;
         max 1 (truncate (float_of_int host *. jit_share) / 1_000_000)
         * 1_000_000
     | _ -> page_rate);
  let speed =
    Printf.sprintf
      "This browser: the CPU's loop alone at %d million instructions a \
       second%s; t-IX at %d million."
      (host / 1_000_000) (if jit then " (by the JIT)" else "")
      (!TinyMachineDevices.rate / 1_000_000) in
  let missing name =
    status ("tiny-machine: " ^ name ^ " could not be fetched") in
  status (speed ^ " Loading " ^ image);
  fetch image (function
    | None -> missing image
    | Some bytes ->
        (* where the documents of the wire's other end are: beside the
         * image, in www/, unless the page says *)
        let www = match param "www" with
          | Some w -> w
          | None ->
              (match String.rindex_opt image '/' with
               | Some i -> String.sub image 0 (i + 1)
               | None -> "")
              ^ "www/" in
        (* the disks the page names, each fetched in turn: disk, the
         * first (tiny-kernel's system), and disk2 (its sources, /src) *)
        let rec disks names got =
          match names with
          | [] ->
              run bytes (List.rev got) www
                (Option.value (param "typed") ~default:"")
          | d :: rest ->
              fetch d (function
                | None -> missing d
                | Some disk -> disks rest (grown disk :: got)) in
        disks (List.filter_map param [ "disk"; "disk2" ]) [])
