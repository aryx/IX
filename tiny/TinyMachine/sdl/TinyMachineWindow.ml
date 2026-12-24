(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineWindow.mli *)

type input = Screen of int * int * string | Cursor of int | Samples of string

let read_ppm ic =
  match input_line ic with
  | exception End_of_file -> None
  | line when String.length line > 2 && line.[0] = 'C' ->
      Some (Cursor (int_of_string (String.sub line 2 (String.length line - 2))))
  | line when String.length line > 2 && line.[0] = 'A' ->
      Some
        (Samples
           (really_input_string ic
              (int_of_string (String.sub line 2 (String.length line - 2)))))
  | _p6 ->
      (* (old: Scanf.sscanf "%d %d", which lib_core has not, the library
       * mini-analyze reads this file on) *)
      let width, height =
        match String.split_on_char ' ' (String.trim (input_line ic)) with
        | [ w; h ] -> (int_of_string w, int_of_string h)
        | _ -> failwith "a PPM's size: width height" in
      ignore (input_line ic);
      Some (Screen (width, height, really_input_string ic (3 * width * height)))

let () =
  let display = TinyMachineSDL.create ~title:"tiny-machine" in
  let x = ref 0 and y = ref 0 and buttons = ref 0 in
  let keys = TinyMachineSDL.keyboard () in
  let key byte = Printf.printf "k \\%03d\n" byte in
  let wheel = Array.mem "-wheel" Sys.argv in
  let release = Array.mem "-release" Sys.argv in
  set_binary_mode_in stdin true;
  try
    while true do
      (* a picture when one is there; the window's events meanwhile *)
      (match Unix.select [ Unix.stdin ] [] [] 0.01 with
       | [], _, _ -> ()
       | _ -> (
           match read_ppm stdin with
           | None -> exit 0
           | Some (Cursor n) -> display.cursor n
           | Some (Samples s) -> display.play s
           | Some (Screen (width, height, pixels)) ->
               display.present width height pixels)
       | exception Unix.Unix_error (Unix.EINTR, _, _) -> ());
      let mouse = !x, !y, !buttons and now = Unix.gettimeofday () in
      List.iter (function
        | TinyMachineSDL.Quit -> exit 0
        | TinyMachineSDL.At (ax, ay) -> x := ax; y := ay
        | TinyMachineSDL.Button (b, down) ->
            buttons := if down then !buttons lor b else !buttons land lnot b
        | TinyMachineSDL.Wheel v when wheel ->
            (* a step: the button 8 (up) or 16 (down) pressed, let go *)
            let button = if v < 0 then 8 else 16 in
            for _i = 1 to min 8 (abs v) do
              Printf.printf "m %d %d %d\n" !x !y (!buttons lor button);
              Printf.printf "m %d %d %d\n" !x !y !buttons
            done
        | e ->
            if release then
              Option.iter (Printf.printf "u \\%03d\n")
                (TinyMachineSDL.released keys e);
            List.iter key (TinyMachineSDL.typed keys now e))
        (display.poll ());
      Option.iter key (TinyMachineSDL.repeated keys now);
      if (!x, !y, !buttons) <> mouse then
        Printf.printf "m %d %d %d\n" !x !y !buttons;
      flush stdout
    done
  with End_of_file -> ()
