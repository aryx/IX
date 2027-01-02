(*s: micro/machine/hosts/unix/MicroMachineUnix.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * micro-machine: runs an image of u-IX's machine, from its binary form
 * (micro-ml's output) or from its text (an image written by hand, or
 * micro-ml -S's). The text: a line is a label "name:", an instruction
 * "OPCODE [operand]" or a word ".word x", where an operand or x is a
 * number, a label, or $n, the int n (the word 2n+1); "#" starts a
 * comment. The header's ten words are added (micro/docs/machine.md):
 * the image's size, where pc starts (the label main, else just after
 * the header), 0 for the collector, the labels globals and globals_end
 * (0 for those not there), 0 for the handlers' chain and the exception
 * raised, hp, the image's end, hl, 0, and the label allocate.
 *)

(* this host's words, or micro-machine-jit's (../../jit/arm32) *)
module Word = Machine.Word

(*s: constant [[MicroMachineUnix.help]] *)
let help : string =
  {|usage: micro-machine [-m megs] [-t] [-d disk] [-window | -events file]
[-size WxH] [-screen ppm] [-audio wav] [-save state] [-resume] [-count]
[-profile [-map file] [-addresses file]]
[-jit | -jit-check] [-net dir] [-net-out] [-net-trace] image
Runs an image of u-IX's machine (micro/docs/machine.md): image.s as
text, any other file as words of 32 bits. -m: the memory in MiB (4);
-t: each instruction on stderr as it runs; -d: the disk's file, made
empty (2 MiB) if there is none; -window: the screen in a window
(tiny-machine-window), the keys and the mouse from there; -events: from
the file's lines instead (Display.ml), the screen in no window;
-size: the screen's, 1024x768 by default; -screen: the last screen
shown, written at the end; -audio: the speaker's samples (device 7),
kept and written at the end as a WAV file. -save: at the end of the
console's input, or of -events', the machine's registers and memory
written to the file (a booted u-IX, say), and the machine stopped;
-resume: image is such a state, the machine goes on from there (with
the disk and the screen's size it had).
-count: the instructions run, said on stderr at the end, then each
opcode's, the most run first. -profile: instead, each function's, the
most run first: the modules' names from the loader's table, the
image's from -map's file (micro-ml -map). -addresses: each address's
count too, in the file, and the memory at the end in file.mem.
-jit: the code run often made the processor's, in micro-machine-jit
(jit/arm32/), and with -count what it did said at the end;
-jit-check: the same, each block's run compared with the
interpreter's, which is slow.
The network (device 5), this host the other end of the wire: -net dir:
a request to a port 80 answered by dir's files; -net-out: u-IX's
connections relayed to this host's; -net-trace: each packet on stderr.
The exit status is the program's; 2 for an uncaught exception, 3 for a
fault.
|}
(*e: constant [[MicroMachineUnix.help]] *)

(*****************************************************************************)
(* The text form *)
(*****************************************************************************)

(*s: functions [[MicroMachineUnix]] files *)
let read_file (file : string) : string =
  let ic = open_in_bin file in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s

let write_file (file : string) (s : string) : unit =
  let o = open_out_bin file in
  output_string o s;
  close_out o
(*e: functions [[MicroMachineUnix]] files *)

(*s: function [[MicroMachineUnix.words_of]] *)
let words_of (line : string) : string list =
  let line =
    match String.index_opt line '#' with
    | Some i -> String.sub line 0 i
    | None -> line
  in
  List.filter (fun w -> w <> "") (String.split_on_char ' '
    (String.map (fun c -> if c = '\t' then ' ' else c) line))
(*e: function [[MicroMachineUnix.words_of]] *)

(*s: function [[MicroMachineUnix.number]] *)
(* A number, or $n, the int n. *)
let number (x : string) : int option =
  match int_of_string_opt x with
  | Some n -> Some n
  | None when x.[0] = '$' ->
      Some ((2 * int_of_string (String.sub x 1 (String.length x - 1))) + 1)
  | None -> None
(*e: function [[MicroMachineUnix.number]] *)

(*s: function [[MicroMachineUnix.fits]] *)
(* An instruction is a word, with an EXT's before when its operand is a
 * label or does not fit in 23 bits, as micro-ml's (Compile.fits); a
 * jump to a label takes one, its distance in words (relative). *)
let fits (x : string) : bool =
  match number x with
  | Some n -> n >= -0x400000 && n < 0x400000
  | None -> false
(*e: function [[MicroMachineUnix.fits]] *)

(*s: function [[MicroMachineUnix.relative]] *)
let relative (op : string) (x : string) : bool =
  number x = None && List.mem op [ "JUMP"; "JUMPZ"; "JUMPNZ" ]
(*e: function [[MicroMachineUnix.relative]] *)

(*s: function [[MicroMachineUnix.size]] *)
(* The bytes of a line's words: 0 for a label. *)
let size (ws : string list) : int =
  match ws with
  | [] -> 0
  | [ l ] when String.length l > 1 && l.[String.length l - 1] = ':' -> 0
  | ".word" :: _ -> 4
  | [ op; x ] when not (fits x || relative op x) -> 8
  | _ -> 4
(*e: function [[MicroMachineUnix.size]] *)

(*s: function [[MicroMachineUnix.value]] *)
let value (labels : (string, int) Hashtbl.t) (x : string) : int =
  match number x with
  | Some n -> n
  | None -> (
      try Hashtbl.find labels x
      with Not_found -> failwith ("micro-machine: no label " ^ x))
(*e: function [[MicroMachineUnix.value]] *)

(*s: function [[MicroMachineUnix.opcode]] *)
let opcode (op : string) : int =
  try Opcode.code (Opcode.of_name op)
  with Not_found -> failwith ("micro-machine: no instruction " ^ op)
(*e: function [[MicroMachineUnix.opcode]] *)

(*s: function [[MicroMachineUnix.code]] *)
(* [code labels at line]: the line's words in the image, at the address
 * at. *)
let code (labels : (string, int) Hashtbl.t) (at : int) (line : string) :
    int list =
  match words_of line with
  | [] -> []
  | [ _ ] as ws when size ws = 0 -> []
  | [ ".word"; x ] -> [ value labels x ]
  | [ op ] -> [ opcode op ]
  | [ op; x ] when relative op x ->
      [ (((value labels x - at) asr 2) lsl 8) lor opcode op ]
  | [ op; x ] when fits x -> [ (value labels x lsl 8) lor opcode op ]
  | [ op; x ] ->
      let v = value labels x in
      [ ((v asr 23) lsl 8) lor Opcode.code Opcode.Ext;
        ((v land 0x7fffff) lsl 8) lor opcode op ]
  | _ -> failwith ("micro-machine: cannot read " ^ line)
(*e: function [[MicroMachineUnix.code]] *)

(*s: function [[MicroMachineUnix.assemble]] *)
(* For the machine's own tests (micro/tests/machine/), which must say
 * each instruction; u-IX has no assembler, since micro-ml writes images.
 * The text's lines, each a label, an instruction or a word, to the
 * image's words: a first pass places the labels, a second one writes. *)
let assemble (lines : string list) : int list =
  let labels = Hashtbl.create 16 in
  let at = ref 40 in
  lines |> List.iter (fun line ->
      let ws = words_of line in
      (match ws with
       | [ l ] when size ws = 0 ->
           Hashtbl.replace labels (String.sub l 0 (String.length l - 1)) !at
       | _ -> ());
      at := !at + size ws);
  at := 40;
  let code = lines |> List.concat_map (fun line ->
      let words = code labels !at line in
      at := !at + (4 * List.length words);
      words) in
  let label (l : string) (default : int) : int =
    try Hashtbl.find labels l with Not_found -> default
  in
  !at :: label "main" 40 :: 0 :: label "globals" 0
  :: label "globals_end" 0 :: 0 :: 0 :: !at :: 0 :: label "allocate" 0
  :: code
(*e: function [[MicroMachineUnix.assemble]] *)

(*****************************************************************************)
(* The profile *)
(*****************************************************************************)

(*s: function [[MicroMachineUnix.profiled]] *)
(* [profiled m]: run, and the instructions it ran counted by address, a word's
 * counter each. A loop of its own, as Machine.counted. *)
let profiled (m : Machine.t) : int * int array =
  let n = Array.make (Word.size m.mem / 4) 0 in
  let status =
    Machine.finish (fun () ->
        while true do
          let pc = m.pc lsr 2 in
          Machine.step m;
          n.(pc) <- n.(pc) + 1
        done)
  in
  (status, n)
(*e: function [[MicroMachineUnix.profiled]] *)

(*s: function [[MicroMachineUnix.of_line]] *)
(* A line of micro-ml -map: an address, a name. *)
let of_line (l : string) : (int * string) option =
  match String.index_opt l ' ' with
  | Some i ->
      Some (int_of_string (String.sub l 0 i),
            String.sub l (i + 1) (String.length l - i - 1))
  | None -> None
(*e: function [[MicroMachineUnix.of_line]] *)

(*s: function [[MicroMachineUnix.loaded]] *)
(* [loaded m r acc]: the names of the loader's table from its row at r,
 * after acc's. *)
let rec loaded (m : Machine.t) (r : int) (acc : (int * string) list)
    : (int * string) list =
  if r = 0 then acc
  else
    let s = Word.sub m.mem (r + 12) (Word.load m.mem (r + 8)) in
    loaded m (Word.load m.mem r) ((Word.load m.mem (r + 4), s) :: acc)
(*e: function [[MicroMachineUnix.loaded]] *)

(*s: function [[MicroMachineUnix.names]] *)
(* The functions' names by address, sorted: the image's from map (the
 * lines of micro-ml -map, "" for none), the modules' from the loader's
 * table in memory (Mem.names(), kernel/image/Load.ml). *)
let names (m : Machine.t) (map : string) : (int * string) array =
  let image =
    if map = "" then []
    else List.filter_map of_line (String.split_on_char '\n' (read_file map))
  in
  let a = Array.of_list (image @ loaded m m.names []) in
  Array.sort compare a;
  a
(*e: function [[MicroMachineUnix.names]] *)

(*s: function [[MicroMachineUnix.find]] *)
(* [find ns a lo hi]: the last index under hi whose address is a or
 * below, lo's at least. *)
let rec find (ns : (int * string) array) (a : int) (lo : int) (hi : int)
    : int =
  if hi - lo <= 1 then lo
  else
    let mid = (lo + hi) / 2 in
    if fst ns.(mid) <= a then find ns a mid hi else find ns a lo mid
(*e: function [[MicroMachineUnix.find]] *)

(*s: function [[MicroMachineUnix.report]] *)
(* The counts by function, said on stderr, the most first: an address's
 * function is the last one whose code starts at it or before. *)
let report (m : Machine.t) (map : string) (n : int array) : unit =
  let ns = names m map in
  let by = Hashtbl.create 1024 in
  let total = ref 0 in
  Array.iteri
    (fun i k ->
      if k > 0 then begin
        total := !total + k;
        let name =
          if Array.length ns = 0 || fst ns.(0) > 4 * i then "(no name)"
          else snd ns.(find ns (4 * i) 0 (Array.length ns))
        in
        let before = try Hashtbl.find by name with Not_found -> 0 in
        Hashtbl.replace by name (k + before)
      end)
    n;
  Printf.eprintf "micro-machine: %d instructions, by function (%d names)\n"
    !total (Array.length ns);
  Hashtbl.fold (fun name k l -> (name, k) :: l) by []
  |> List.sort (fun (_, a) (_, b) -> compare b a)
  |> List.iteri (fun i (name, k) ->
      if i < 60 then
        Printf.eprintf "%10d %5.1f%% %s\n" k
          (100. *. float k /. float !total) name)
(*e: function [[MicroMachineUnix.report]] *)

(*s: function [[MicroMachineUnix.write_addresses]] *)
(* -addresses': a line "address count" for each instruction run, and the
 * memory (micro/tests/registers.py). *)
let write_addresses (m : Machine.t) (file : string) (n : int array) : unit =
  let line (i : int) (k : int) : string =
    if k = 0 then "" else Printf.sprintf "%d %d\n" (4 * i) k in
  write_file file (String.concat "" (Array.to_list (Array.mapi line n)));
  write_file (file ^ ".mem") (Word.sub m.mem 0 (Word.size m.mem))
(*e: function [[MicroMachineUnix.write_addresses]] *)

(*s: function [[MicroMachineUnix.report_counts]] *)
(* -count's: the instructions run, then each opcode's, the most first. *)
let report_counts (n : int array) : unit =
  let total = Array.fold_left ( + ) 0 n in
  prerr_endline ("micro-machine: " ^ string_of_int total ^ " instructions");
  let ops = List.mapi (fun i (op, _) -> (n.(i), Opcode.name op)) Opcode.all in
  List.sort (fun a b -> compare b a) ops
  |> List.iter (fun (k, name) ->
         if k > 0 then Printf.eprintf "%10d %s\n" k name)
(*e: function [[MicroMachineUnix.report_counts]] *)

(*****************************************************************************)
(* The JIT *)
(*****************************************************************************)

(*s: function [[MicroMachineUnix.run_jit]] *)
(* -jit's run: by the machine's JIT, if this build has one; what it did,
 * said on stderr if count *)
let run_jit (m : Machine.t) (check : bool) (count : bool) : int =
  let native = match !Machine.jit with
    | Some start -> start m check
    | None -> None in
  match native with
  | Some native ->
      let status = Machine.run_by m native in
      if count then prerr_endline ("micro-machine: " ^ !Machine.jit_counts ());
      status
  | None ->
      prerr_endline ("micro-machine: -jit: no JIT here (micro-machine-jit, on"
                     ^ " an arm host); the interpreter alone");
      Machine.run m
(*e: function [[MicroMachineUnix.run_jit]] *)

(*****************************************************************************)
(* The host: Unix's *)
(*****************************************************************************)

(*s: function [[MicroMachineUnix.console]] *)
(* The console on stdin and stdout, the machine's messages on stderr,
 * after what was printed (a prompt shown before the read waits). *)
let console (m : Machine.t) (save : bool) : unit =
  m.put <- print_char;
  m.get <-
    (fun () ->
      flush stdout;
      try Char.code (input_char stdin)
      with End_of_file -> if save then raise Machine.Pause else -1);
  m.say <- (fun s -> flush stdout; prerr_string s)
(*e: function [[MicroMachineUnix.console]] *)

(*s: function [[MicroMachineUnix.attach]] *)
(* The disk: the file's sectors, a new file of 2 MiB if there is none;
 * each sector written goes to the file at once. *)
let attach (m : Machine.t) (file : string) : unit =
  if not (Sys.file_exists file) then
    write_file file (String.make (2048 * Machine.sector_size) '\000');
  m.disk <- Bytes.of_string (read_file file);
  let o = open_out_gen [ Open_wronly; Open_binary ] 0 file in
  m.written <-
    (fun d ->
      seek_out o d;
      output o m.disk d Machine.sector_size;
      flush o)
(*e: function [[MicroMachineUnix.attach]] *)

(*s: function [[MicroMachineUnix.image_of]] *)
let image_of (file : string) : string =
  let s = read_file file in
  if Filename.check_suffix file ".s" then
    let words = assemble (String.split_on_char '\n' s) in
    let n = 4 * List.length words in
    let mem = Word.make n in
    List.iteri (fun i w -> Word.store mem (4 * i) w) words;
    Word.sub mem 0 n
  else s
(*e: function [[MicroMachineUnix.image_of]] *)

(*s: function [[MicroMachineUnix.wav]] *)
(* The speaker's samples, signed bytes at 8,000 a second, as a WAV
 * file: 8 bits unsigned, one channel. *)
let wav (samples : string) : string =
  let n = String.length samples in
  let le (k : int) (v : int) : string =
    String.init k (fun i -> Char.chr ((v lsr (8 * i)) land 0xff))
  in
  "RIFF" ^ le 4 (36 + n) ^ "WAVEfmt " ^ le 4 16 ^ le 2 1 ^ le 2 1
  ^ le 4 8000 ^ le 4 8000 ^ le 2 1 ^ le 2 8 ^ "data" ^ le 4 n
  ^ String.map (fun c -> Char.chr ((Char.code c + 128) land 0xff)) samples
(*e: function [[MicroMachineUnix.wav]] *)

(*s: function [[MicroMachineUnix.main]] *)
let main () : unit =
  let megs = ref 4 and trace = ref false and file = ref "" in
  (*s: [[MicroMachineUnix.main()]] locals *)
  let save = ref "" and resume = ref false in
  (*x: [[MicroMachineUnix.main()]] locals *)
  let jit = ref false and jit_check = ref false in
  (*x: [[MicroMachineUnix.main()]] locals *)
  let count = ref false and profile = ref false in
  let map = ref "" and addresses = ref "" in
  (*x: [[MicroMachineUnix.main()]] locals *)
  let disk = ref "" in
  (*x: [[MicroMachineUnix.main()]] locals *)
  let window = ref false and events = ref "" in
  let screen = ref "" and size = ref "" in
  (*x: [[MicroMachineUnix.main()]] locals *)
  let audio = ref "" in
  (*x: [[MicroMachineUnix.main()]] locals *)
  let net = ref "" and net_out = ref false and net_trace = ref false in
  (*e: [[MicroMachineUnix.main()]] locals *)
  let rec args (l : string list) : unit =
    match l with
    | "-m" :: n :: rest -> megs := int_of_string n; args rest
    | "-t" :: rest -> trace := true; args rest
    (*s: [[MicroMachineUnix.main()]] options *)
    | "-save" :: f :: rest -> save := f; args rest
    | "-resume" :: rest -> resume := true; args rest
    (*x: [[MicroMachineUnix.main()]] options *)
    | "-jit" :: rest -> jit := true; args rest
    | "-jit-check" :: rest -> jit := true; jit_check := true; args rest
    (*x: [[MicroMachineUnix.main()]] options *)
    | "-count" :: rest -> count := true; args rest
    | "-profile" :: rest -> profile := true; args rest
    | "-map" :: f :: rest -> map := f; args rest
    | "-addresses" :: f :: rest -> addresses := f; args rest
    (*x: [[MicroMachineUnix.main()]] options *)
    | "-d" :: d :: rest -> disk := d; args rest
    (*x: [[MicroMachineUnix.main()]] options *)
    | "-window" :: rest -> window := true; args rest
    | "-events" :: f :: rest -> events := f; args rest
    | "-screen" :: f :: rest -> screen := f; args rest
    | "-size" :: s :: rest -> size := s; args rest
    (*x: [[MicroMachineUnix.main()]] options *)
    | "-audio" :: f :: rest -> audio := f; args rest
    (*x: [[MicroMachineUnix.main()]] options *)
    | "-net" :: d :: rest -> net := d; args rest
    | "-net-out" :: rest -> net_out := true; args rest
    | "-net-trace" :: rest -> net_trace := true; args rest
    (*e: [[MicroMachineUnix.main()]] options *)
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
  let m : Machine.t =
    (*s: [[MicroMachineUnix.main()]] resume the machine saved *)
    if !resume then Machine.resume image !trace else
    (*e: [[MicroMachineUnix.main()]] resume the machine saved *)
    Machine.create !megs image !trace
  in
  console m (!save <> "");
  (*s: [[MicroMachineUnix.main()]] attach the disk *)
  if !disk <> "" then attach m !disk;
  (*e: [[MicroMachineUnix.main()]] attach the disk *)
  (*s: [[MicroMachineUnix.main()]] attach the screen *)
  (match String.split_on_char 'x' !size with
   | [ w; h ] ->
       m.width <- int_of_string w;
       m.height <- int_of_string h
   | _ -> ());
  let d =
    match () with
    | _ when !window -> Some (Display.window m)
    | _ when !events <> "" ->
        Some (Display.events m (read_file !events) (!save <> ""))
    | _ -> None
  in
  if d <> None then Machine.show_again m;
  (*e: [[MicroMachineUnix.main()]] attach the screen *)
  (*s: [[MicroMachineUnix.main()]] attach the clock *)
  (* the host's, but still at 2000 for a test's -events, whose screens
   * are compared *)
  if !events = "" then
    m.time <- (fun () -> int_of_float (Unix.time ()) - 946684800);
  (*e: [[MicroMachineUnix.main()]] attach the clock *)
  (*s: [[MicroMachineUnix.main()]] keep the samples *)
  let heard = Buffer.create 0 in
  if !audio <> "" then begin
    let hear = m.hear in
    m.hear <- (fun s -> Buffer.add_string heard s; hear s)
  end;
  (*e: [[MicroMachineUnix.main()]] keep the samples *)
  (*s: [[MicroMachineUnix.main()]] attach the network *)
  Network.attach m !net !net_out !net_trace;
  (*e: [[MicroMachineUnix.main()]] attach the network *)
  let status =
    try
      match () with
      (*s: [[MicroMachineUnix.main()]] run cases, JIT *)
      | _ when !jit -> run_jit m !jit_check !count
      (*e: [[MicroMachineUnix.main()]] run cases, JIT *)
      (*s: [[MicroMachineUnix.main()]] run cases, profiles *)
      | _ when !profile ->
          let status, n = profiled m in
          report m !map n;
          if !addresses <> "" then write_addresses m !addresses n;
          status
      | _ when !count ->
          let status, n = Machine.counted m in
          report_counts n;
          status
      (*e: [[MicroMachineUnix.main()]] run cases, profiles *)
      | _ -> Machine.run m
    with
    (*s: [[MicroMachineUnix.main()]] save the machine *)
    Machine.Pause -> write_file !save (Machine.state m); 0
    (*e: [[MicroMachineUnix.main()]] save the machine *)
  in
  flush stdout;
  (*s: [[MicroMachineUnix.main()]] write the samples *)
  if !audio <> "" then write_file !audio (wav (Buffer.contents heard));
  (*e: [[MicroMachineUnix.main()]] write the samples *)
  (*s: [[MicroMachineUnix.main()]] write the last picture *)
  (match d with
   | Some d when !screen <> "" -> write_file !screen (Display.last d)
   | _ -> ());
  (*e: [[MicroMachineUnix.main()]] write the last picture *)
  exit status
(*e: function [[MicroMachineUnix.main]] *)

(*s: toplevel [[MicroMachineUnix._1]] *)
let () = main ()
(*e: toplevel [[MicroMachineUnix._1]] *)
(*e: micro/machine/hosts/unix/MicroMachineUnix.ml *)
