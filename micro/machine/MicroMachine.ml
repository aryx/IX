(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-machine: runs an image of u-IX's machine, from its binary form
 * (micro-ml's output) or from its text (an image written by hand, or
 * micro-ml -S's). The text: a line is a label "name:", an instruction
 * "OPCODE [operand]" or a word ".word x", where an operand or x is a
 * number, a label, or $n, the int n (the word 2n+1); "#" starts a
 * comment. The header's five words are added: the image's size, where
 * pc starts (the label main, else just after the header), then the
 * labels hook, globals and globals_end, 0 for those not there.
 *)

let help : string =
  "usage: micro-machine [-m megs] [-t] [-d disk] [-window | -events file]\n\
   [-screen ppm] image\n\
   Runs an image of u-IX's machine (micro/docs/machine.md): image.s as\n\
   text, any other file as words of 32 bits. -m: the memory in MiB (4);\n\
   -t: each instruction on stderr as it runs; -d: the disk's file, made\n\
   empty (2 MiB) if there is none; -window: the screen in a window\n\
   (tiny-machine-window), the keys and the mouse from there; -events: from\n\
   the file's lines instead (Display.mli), the screen in no window;\n\
   -screen: the last screen shown, written at the end. The exit status is the\n\
   program's; 2 for an uncaught exception, 3 for a fault.\n"

(*****************************************************************************)
(* The text form *)
(*****************************************************************************)

let words_of (line : string) : string list =
  let line =
    match String.index_opt line '#' with
    | Some i -> String.sub line 0 i
    | None -> line
  in
  List.filter (fun w -> w <> "") (String.split_on_char ' '
    (String.map (fun c -> if c = '\t' then ' ' else c) line))

(* The text's lines, each a label, an instruction or a word, to the
 * image's words: a first pass places the labels, a second one writes. *)
let assemble (lines : string list) : int list =
  let labels = Hashtbl.create 16 in
  let size (ws : string list) : int =
    match ws with
    | [] -> 0
    | [ l ] when String.length l > 1 && l.[String.length l - 1] = ':' -> 0
    | ".word" :: _ -> 4
    | _ -> 8
  in
  let at = ref 20 in
  List.iter
    (fun line ->
      let ws = words_of line in
      (match ws with
       | [ l ] when size ws = 0 ->
           Hashtbl.replace labels (String.sub l 0 (String.length l - 1)) !at
       | _ -> ());
      at := !at + size ws)
    lines;
  let value (x : string) : int =
    match int_of_string_opt x with
    | Some n -> n
    | None when x.[0] = '$' ->
        (2 * int_of_string (String.sub x 1 (String.length x - 1))) + 1
    | None -> (
        try Hashtbl.find labels x
        with Not_found -> failwith ("micro-machine: no label " ^ x))
  in
  let opcode (op : string) : int =
    try Opcode.code (Opcode.of_name op)
    with Not_found -> failwith ("micro-machine: no instruction " ^ op)
  in
  let code =
    List.concat_map
      (fun line ->
        match words_of line with
        | [] -> []
        | [ _ ] as ws when size ws = 0 -> []
        | [ ".word"; x ] -> [ value x ]
        | [ op ] -> [ opcode op; 0 ]
        | [ op; x ] -> [ opcode op; value x ]
        | _ -> failwith ("micro-machine: cannot read " ^ line))
      lines
  in
  let label (l : string) (default : int) : int =
    try Hashtbl.find labels l with Not_found -> default
  in
  !at :: label "main" 20 :: label "hook" 0 :: label "globals" 0
  :: label "globals_end" 0 :: code

(*****************************************************************************)
(* main *)
(*****************************************************************************)

let read_file (file : string) : string =
  let ic = open_in_bin file in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s

let image_of (file : string) : int list =
  let s = read_file file in
  if Filename.check_suffix file ".s" then
    assemble (String.split_on_char '\n' s)
  else
    List.init (String.length s / 4) (fun i ->
        Int32.to_int (String.get_int32_le s (4 * i)))

let () =
  let megs = ref 4 and trace = ref false and file = ref "" in
  let disk = ref "" and window = ref false and events = ref "" in
  let screen = ref "" in
  let rec args (l : string list) : unit =
    match l with
    | "-m" :: n :: rest -> megs := int_of_string n; args rest
    | "-t" :: rest -> trace := true; args rest
    | "-d" :: d :: rest -> disk := d; args rest
    | "-window" :: rest -> window := true; args rest
    | "-events" :: f :: rest -> events := f; args rest
    | "-screen" :: f :: rest -> screen := f; args rest
    | [ f ] when f <> "-h" -> file := f
    | _ -> print_string help; exit 1
  in
  args (List.tl (Array.to_list Sys.argv));
  let image =
    try image_of !file
    with Failure m | Sys_error m ->
      prerr_endline m;
      exit 1
  in
  let m = Machine.create !megs image !trace in
  if !disk <> "" then Machine.attach m !disk;
  let d =
    if !window then Some (Display.window m)
    else if !events <> "" then Some (Display.events m (read_file !events))
    else None
  in
  let status = Machine.run m in
  (match d with
   | Some d when !screen <> "" ->
       let o = open_out_bin !screen in
       output_string o (Display.last d);
       close_out o
   | _ -> ());
  exit status
