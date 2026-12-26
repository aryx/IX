(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* micro-machine as the page runs it, without a page: by js_of_ocaml
 * under node, the console's input from a file, the events from another,
 * the disk in memory (never written back), the clock at 2000, as
 * micro-machine -events. With -jit, the page's JIT
 * (../jit/MicroMachineJitJs.mli), by the page's loop (slice, as
 * MicroMachineWeb's). At the end, the instructions run on stderr and
 * the last screen in a PPM, to compare with micro-machine's own.
 * -check is -jit with the interpreter alone run beside it (twin).
 *   node MicroMachineBench.bc.js [-jit | -check] [-m megs] [-d disk]
 *     [-events file] [-input file] [-screen ppm] image *)

let read_file (f : string) : string =
  In_channel.with_open_bin f In_channel.input_all

(* k instructions or so, by the JIT where it can, else by Machine.step;
 * the JIT asked at the start and after a step that jumped, where its
 * blocks start (as tiny-machine's ticks); the instructions run *)
let regs : int array = Array.make 4 0

(* the instructions run, counted as they run: the machine's stop ends a
 * slice in its middle *)
let count = ref 0

(* -check: a second machine, the interpreter's alone, run along: after
 * each run of the JIT, the same instructions by it, and the registers
 * compared (at the first difference, the block's place said, and an
 * end) *)
let twin : Machine.t option ref = ref None
let checked = ref 0

let compared (m : Machine.t) (pc : int) (ran : int) : unit =
  match !twin with
  | None -> ()
  | Some t ->
      (try for _ = 1 to ran do Machine.step t done
       with e -> prerr_endline ("twin: " ^ Printexc.to_string e));
      (* the memory: the stack's live words (and a little under) after
       * each block, the whole of it every 100,000 blocks *)
      let size = Bytes.length m.mem in
      let lo = max 0 (min m.sp t.sp - 256) in
      let same a n = Bytes.sub m.mem a n = Bytes.sub t.mem a n in
      incr checked;
      if t.pc <> m.pc || t.sp <> m.sp || t.fp <> m.fp
         || not (same lo (size - lo))
         || (!checked mod 100_000 = 0 && not (Bytes.equal m.mem t.mem))
      then begin
        Printf.eprintf
          "check: the block at %d, %d instructions: pc %d sp %d fp %d, \
           the interpreter's pc %d sp %d fp %d\n"
          pc ran m.pc m.sp m.fp t.pc t.sp t.fp;
        prerr_string (MicroMachineJitJs.listing m.mem pc);
        (try
           for a = 0 to size - 1 do
             if Bytes.get m.mem a <> Bytes.get t.mem a then begin
               Printf.eprintf "  the first byte that differs: %d, %d \
                               and the interpreter's %d\n" a
                 (Char.code (Bytes.get m.mem a))
                 (Char.code (Bytes.get t.mem a));
               raise Exit
             end
           done
         with Exit -> ());
        exit 4
      end

let slice (m : Machine.t) (k : int) : int =
  let n = ref 0 and ask = ref true in
  while !n < k do
    let ran =
      if not !ask then 0
      else begin
        let pc0 = m.pc in
        regs.(0) <- m.pc; regs.(1) <- m.sp; regs.(2) <- m.fp;
        regs.(3) <- m.floor;
        let r = MicroMachineJitJs.run m.mem regs (Machine.most m (k - !n)) in
        if r > 0 then begin
          m.pc <- regs.(0); m.sp <- regs.(1); m.fp <- regs.(2);
          Machine.ran m r;
          compared m pc0 r
        end;
        r
      end in
    if ran > 0 then begin n := !n + ran; count := !count + ran end
    else begin
      let pc = m.pc in
      Machine.step m;
      (match !twin with Some t -> Machine.step t | None -> ());
      incr n; incr count;
      ask := m.pc <> pc + 4 && m.pc <> pc + 8
    end
  done;
  !n

let () =
  let megs = ref 4 and jit = ref false and disk = ref "" in
  let events = ref "" and input = ref "" and screen = ref "" in
  let file = ref "" in
  let check = ref false in
  let rec args (l : string list) : unit =
    match l with
    | "-jit" :: rest -> jit := true; args rest
    | "-check" :: rest -> check := true; jit := true; args rest
    | "-m" :: n :: rest -> megs := int_of_string n; args rest
    | "-d" :: d :: rest -> disk := d; args rest
    | "-events" :: f :: rest -> events := f; args rest
    | "-input" :: f :: rest -> input := f; args rest
    | "-screen" :: f :: rest -> screen := f; args rest
    | [ f ] -> file := f
    | _ -> prerr_endline "usage: MicroMachineBench [-jit] ... image"; exit 1
  in
  args (List.tl (Array.to_list Sys.argv));
  let text = if !input = "" then "" else read_file !input in
  let out = Buffer.create 4096 in
  (* a machine and its devices: the console's input, the disk, the
   * events *)
  let make (out : Buffer.t) =
    let m = Machine.create !megs (read_file !file) false in
    m.put <- Buffer.add_char out;
    let at = ref 0 in
    m.get <- (fun () ->
      if !at >= String.length text then -1
      else begin incr at; Char.code text.[!at - 1] end);
    m.say <- prerr_string;
    if !disk <> "" then m.disk <- Bytes.of_string (read_file !disk);
    let d =
      if !events = "" then None
      else Some (Display.events m (read_file !events) false) in
    (m, d) in
  let m, d = make out in
  if !check then begin
    twin := Some (fst (make (Buffer.create 4096)));
    MicroMachineJitJs.single := true
  end;
  if !jit && not (MicroMachineJitJs.start ()) then
    prerr_endline "MicroMachineBench: no JIT here";
  let status =
    Machine.finish (fun () ->
      if !jit then
        while true do ignore (slice m 100_000) done
      else
        while true do Machine.step m; incr count done) in
  print_string (Buffer.contents out);
  Printf.eprintf "micro-machine: %d instructions, status %d\n" !count status;
  (match !twin with
   | Some t ->
       Printf.eprintf "check: %d blocks compared, the memories at the end %s\n"
         !checked (if Bytes.equal m.mem t.mem then "the same" else "DIFFER")
   | None -> ());
  if !jit then begin
    let b, e, st, r = MicroMachineJitJs.stats () in
    Printf.eprintf
      "micro-machine: -jit: %d blocks, %d runs, %d stale; %.0f %s\n"
      b e st r "instructions run by them"
  end;
  (match d with
   | Some d when !screen <> "" ->
       Out_channel.with_open_bin !screen (fun o ->
         output_string o (Display.last d))
   | _ -> ())
