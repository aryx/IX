(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Display.mli
 *)

type t = { mutable shown : string; queue : Machine.event Queue.t }

let ppm (pixels : string) : string =
  let w = Machine.width and h = Machine.height in
  let level (v : int) (bits : int) : char =
    Char.chr (v * 255 / ((1 lsl bits) - 1))
  in
  let rgb =
    String.init (w * h * 3) (fun i ->
        let p = Char.code pixels.[i / 3] in
        match i mod 3 with
        | 0 -> level (p lsr 5) 3
        | 1 -> level ((p lsr 2) land 7) 3
        | _ -> level (p land 3) 2)
  in
  Printf.sprintf "P6\n%d %d\n255\n" w h ^ rgb

(* The bytes of a "k" line's text. *)
let rec keys (s : string) (i : int) : int list =
  let n = String.length s in
  if i >= n then []
  else if s.[i] <> '\\' || i + 1 = n then Char.code s.[i] :: keys s (i + 1)
  else if s.[i + 1] = 'n' then 10 :: keys s (i + 2)
  else if i + 3 < n && s.[i + 1] >= '0' && s.[i + 1] <= '9' then
    int_of_string (String.sub s (i + 1) 3) :: keys s (i + 4)
  else Char.code s.[i + 1] :: keys s (i + 2)

let parse (line : string) : Machine.event list =
  match String.split_on_char ' ' line with
  | [ "m"; x; y; b ] ->
      [ Machine.Mouse (int_of_string x, int_of_string y, int_of_string b) ]
  | [ "t"; n ] -> List.init (int_of_string n) (fun _ -> Machine.Timeout)
  | "k" :: _ ->
      List.map (fun k -> Machine.Key k)
        (keys (String.sub line 2 (String.length line - 2)) 0)
  | _ -> []

let last (d : t) : string = if d.shown = "" then "" else ppm d.shown

let push (d : t) (lines : string list) : unit =
  List.iter (fun l -> List.iter (fun e -> Queue.add e d.queue) (parse l)) lines

let events (m : Machine.t) (text : string) : t =
  let d = { shown = ""; queue = Queue.create () } in
  push d (String.split_on_char '\n' text);
  m.show <- (fun pixels -> d.shown <- pixels);
  m.wait <- (fun _ -> try Queue.pop d.queue with Queue.Empty -> Machine.End);
  d

(* tiny-machine-window, beside this program: by dune's name in its
 * build directory, else installed. *)
let window_program () : string =
  let dir = Filename.dirname Sys.executable_name in
  if Filename.check_suffix Sys.executable_name ".exe" then
    Filename.concat dir "../../tiny/TinyMachine/TinyMachineWindow.exe"
  else Filename.concat dir "tiny-machine-window"

let window (m : Machine.t) : t =
  let d = { shown = ""; queue = Queue.create () } in
  let screen_r, to_w = Unix.pipe ~cloexec:true () in
  let from_w, events_w = Unix.pipe ~cloexec:true () in
  let prog = window_program () in
  ignore (Unix.create_process prog [| prog |] screen_r events_w Unix.stderr);
  Unix.close screen_r;
  Unix.close events_w;
  let out = Unix.out_channel_of_descr to_w in
  let partial = ref "" in
  m.show <-
    (fun pixels ->
      d.shown <- pixels;
      output_string out (ppm pixels);
      flush out);
  (* Reads what the window wrote, when it wrote something in the time
   * (0: forever). Its end, the window closed, is the input's. *)
  let rec wait (ms : int) : Machine.event =
    if not (Queue.is_empty d.queue) then Queue.pop d.queue
    else
      let t = if ms = 0 then -1.0 else float_of_int ms /. 1000. in
      match Unix.select [ from_w ] [] [] t with
      | [], _, _ -> Machine.Timeout
      | _ ->
          let b = Bytes.create 4096 in
          let n = Unix.read from_w b 0 4096 in
          if n = 0 then Machine.End
          else begin
            let lines =
              String.split_on_char '\n' (!partial ^ Bytes.sub_string b 0 n)
            in
            let rec split (l : string list) : unit =
              match l with
              | [ x ] -> partial := x
              | x :: rest -> push d [ x ]; split rest
              | [] -> ()
            in
            split lines;
            wait ms
          end
  in
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  m.wait <- wait;
  d
