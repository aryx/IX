(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See MicroMachineJitArm.mli *)

(* (arm's instructions, on nearly every line of the way in and out) *)
open Arm32_code

module T = Translate
module Word = Machine.Word

(* a place the interpreter reached so many times is translated *)
let hot = 50
(* the code's region; when it is full every block is forgotten *)
let code_size = 16 lsl 20

let made_n = ref 0
let entered_n = ref 0
let refused_n = ref 0
let written_n = ref 0
(* the instructions run by the code (a float: past 2^30) *)
let ran = ref 0.

let counts () : string =
  Printf.sprintf "the JIT: %d blocks, %d entered, %d refused, %d written over"
    !made_n !entered_n !refused_n !written_n
  ^ Printf.sprintf "; instructions run by them: %.0f" !ran

(*****************************************************************************)
(* The way in and the way out *)
(*****************************************************************************)

(* Entered as a closure of mini-ml's (R0 the closure, R1 its argument,
 * the triple of the area, the memory and the table, each a Bigarray: a
 * record whose field 0 is its data; taken at each entry, since the
 * collector moves a small one). *)
let enter_code () : ins list =
  let g = { code = []; labels = 0 } in
  let word r n at = emit g (Load (Word, r, n, at)) in
  word 2 1 0; word T.area_r 2 0;
  word 2 1 4; word T.mem_r 2 0;
  word 2 1 8; word T.table_r 2 0;
  emit g (Store (Word, 10, T.area_r, T.r10_at));
  emit g (Store (Word, 12, T.area_r, T.r12_at));
  emit g (Store (Word, 14, T.area_r, T.r14_at));
  word T.limit_r T.area_r T.limit_words_at;
  word T.sp_r T.area_r T.sp_at;
  word T.fp_r T.area_r T.fp_at;
  dp g Add T.sp_r T.sp_r (Reg T.mem_r);
  dp g Add T.fp_r T.fp_r (Reg T.mem_r);
  word 2 T.area_r T.floor_at;
  dp g Add 2 T.mem_r (Reg 2);
  emit g (Store (Word, 2, T.area_r, T.bottom_at));
  word 3 T.area_r T.size_at;
  dp g Add 2 T.mem_r (Shift_imm (3, Lsl, 2));
  emit g (Store (Word, 2, T.area_r, T.end_at));
  word T.ran_r T.area_r T.ran_at;
  word 0 T.area_r T.pc_at;
  emit g (Load_index (Word, 1, T.table_r, 0));
  emit g (Jump 1);
  List.rev g.code

(* R0 the pc; mini-ml's registers back, and its return (unit, 1) *)
let exit_code () : ins list =
  let g = { code = []; labels = 0 } in
  emit g (Store (Word, 0, T.area_r, T.pc_at));
  dp g Sub T.sp_r T.sp_r (Reg T.mem_r);
  dp g Sub T.fp_r T.fp_r (Reg T.mem_r);
  emit g (Store (Word, T.sp_r, T.area_r, T.sp_at));
  emit g (Store (Word, T.fp_r, T.area_r, T.fp_at));
  emit g (Store (Word, T.ran_r, T.area_r, T.ran_at));
  emit g (Load (Word, 10, T.area_r, T.r10_at));
  emit g (Load (Word, 12, T.area_r, T.r12_at));
  emit g (Load (Word, 14, T.area_r, T.r14_at));
  dp g Mov 0 0 (Imm 1);
  emit g (Jump 14);
  List.rev g.code

(*****************************************************************************)
(* The blocks *)
(*****************************************************************************)

type jit = {
  mem : Word.mem;
  limit : int;
  area : Word.bytes_;
  (* the blocks by their start: the end of their words *)
  ends : (int, int) Hashtbl.t;
  (* the places counted, a slot an address, and how often reached *)
  places : int array;
  counts : int array;
  base : int;  (* the region's address *)
  put : int -> string -> unit;
  (* the region's bytes that the way in, out and the routines take *)
  mutable first : int;
  mutable next : int;  (* where the next block's code goes *)
  mutable enter : Word.bytes_ * Word.bytes_ * Word.bytes_ -> unit;
}

let slots = 65536
let slot (pc : int) : int = ((pc lsr 2) lxor (pc lsr 18)) land (slots - 1)

let get (j : jit) (at : int) : int = Int32.to_int (Word.get32 j.area at)
let put (j : jit) (at : int) (v : int) : unit =
  Word.set32 j.area at (Int32.of_int v)

(* the code's bytes in the region: their address *)
let load (j : jit) (bytes : string) : int =
  let at = j.next in
  j.put at bytes;
  j.next <- at + ((String.length bytes + 15) land lnot 15);
  j.base + at

let forget (j : jit) (start : int) : unit =
  Hashtbl.remove j.ends start;
  Word.set_entry j.mem start 1

(* the word at a is written: the blocks that have it forgotten (they
 * start at most a block's length before it) *)
let written (j : jit) (a : int) : unit =
  let a = a land lnot 3 in
  let first = max 0 (a - (8 * (T.longest + 1))) in
  let p = ref a in
  while !p >= first do
    (match Hashtbl.find_opt j.ends !p with
     | Some last when last > a -> incr written_n; forget j !p
     | _ -> ());
    p := !p - 4
  done;
  Word.set_entry j.mem a 0

let flush (j : jit) : unit =
  let p = ref j.mem.lo in
  while !p < j.mem.hi do Word.set_entry j.mem !p 0; p := !p + 4 done;
  Hashtbl.reset j.ends;
  j.next <- j.first

(* a block made at pc, if its instructions can be: whether it is *)
let make (j : jit) (m : Machine.t) : bool =
  let pc = m.pc in
  match T.translate j.mem j.limit pc (m.fp - m.sp) with
  | None -> false
  | Some (code, last) ->
      incr made_n;
      let bytes = assemble code in
      if j.next + String.length bytes > code_size then flush j;
      let at = load j bytes in
      let p = ref pc in
      while !p < last do
        if Word.entry j.mem !p = 0 then Word.set_entry j.mem !p 1;
        p := !p + 4
      done;
      Word.set_entry j.mem pc at;
      Hashtbl.replace j.ends pc last;
      if j.mem.hi = 0 then j.mem.lo <- pc;
      j.mem.lo <- min j.mem.lo pc;
      j.mem.hi <- max j.mem.hi last;
      true

(* whether the interpreter was at pc hot times: the first of a run's
 * instructions is, before the others *)
let is_hot (j : jit) (pc : int) : bool =
  let s = slot pc in
  if j.places.(s) <> pc then begin
    j.places.(s) <- pc; j.counts.(s) <- 1; false
  end else begin
    j.counts.(s) <- j.counts.(s) + 1;
    if j.counts.(s) < hot then false else (j.counts.(s) <- 0; true)
  end

(* The code counts the instructions it runs up from [first], and leaves
 * at a block's end once the count is not below 0: before the timer's
 * trap is a block away, whose last instructions are Machine.step's, so
 * that the trap comes where the interpreter's does. *)
let enter (j : jit) (m : Machine.t) : unit =
  incr entered_n;
  let first = - (Machine.most m (1 lsl 28) - T.most) in
  put j T.ran_at first;
  put j T.floor_at m.floor;
  put j T.pc_at m.pc;
  put j T.sp_at m.sp;
  put j T.fp_at m.fp;
  j.enter (j.area, j.mem.ba, j.mem.table);
  m.pc <- get j T.pc_at;
  m.sp <- get j T.sp_at;
  m.fp <- get j T.fp_at;
  let n = get j T.ran_at - first in
  Machine.ran m n;
  ran := !ran +. float_of_int n;
  (* out at a block's start: it refused, or its first instruction left *)
  if (not !T.single || n = 0) && T.plain j.limit m.pc
     && Word.entry j.mem m.pc > 1 then begin
    incr refused_n;
    forget j m.pc
  end

(* Machine.run_by's: from m.pc, the blocks there are; where they lead to
 * none, the place is counted too, and perhaps made one *)
let rec native (j : jit) (m : Machine.t) : unit =
  let pc = m.pc in
  if T.plain j.limit pc && m.sp land 3 = 0
     && Machine.most m max_int > T.most then
    if Word.entry j.mem pc > 1 || (is_hot j pc && make j m) then begin
      enter j m;
      if m.pc <> pc && not !T.single then native j m
    end

(*****************************************************************************)
(* The check *)
(*****************************************************************************)

(* -jit-check: a second machine, the interpreter's, follows the first.
 * After the code ran n instructions it runs n too, and must have the
 * same registers and stack's top. Between, what the interpreter steps
 * on the first it steps as well; but a device's call is made once, and
 * its outcome copied: the registers, its answer, at the message's
 * address + 12, and the memory it may have written (a disk's sector, a
 * packet, at one of its two arguments; the copier's box, all its rows,
 * from the second). *)
exception Posted of int

let step_twin (twin : Machine.t) (m : Machine.t) : unit =
  try Machine.step twin
  with Posted a ->
    let args = [ Word.load twin.mem a; Word.load twin.mem (a + 4) ] in
    let op = Word.load twin.mem (a + 8) and dev = Word.load twin.mem (a + 12) in
    twin.pc <- m.pc; twin.sp <- m.sp; twin.fp <- m.fp;
    twin.floor <- m.floor; twin.vector <- m.vector;
    twin.refuge <- m.refuge; twin.timer <- m.timer;
    Word.store twin.mem (a + 12) (Word.load m.mem (a + 12));
    let copy (a : int) (n : int) : unit =
      if a >= 0 && a + n <= m.limit then
        Word.of_string (Word.sub m.mem a n) 0 twin.mem a n in
    List.iter (fun a -> copy a 2048) args;
    if dev = 10 && op > 0 then
      copy (List.nth args 0)
        ((((op lsr 12) - 1) * (List.nth args 1 asr 8)) + (op land 0xfff))

let rec list (j : jit) (pc : int) (last : int) : unit =
  match T.decode j.mem j.limit pc with
  | Some i when pc < last ->
      prerr_endline (Printf.sprintf "  %d: %s %d" pc (Opcode.name i.op) i.x);
      list j (pc + (4 * i.words)) last
  | _ -> ()

(* the machine's registers and the stack's top, to compare and to say *)
let picture (m : Machine.t) : string =
  let top (i : int) : string =
    let a = m.sp + (4 * i) in
    if a + 4 <= Word.size m.mem then string_of_int (Word.load m.mem a)
    else "-" in
  Printf.sprintf "pc %d sp %d fp %d, the stack %s" m.pc m.sp m.fp
    (String.concat " " (List.init 8 top))

(* the twin after the n instructions of the block at from: when the two
 * differ, the block said, its instructions and arm's *)
let follow (j : jit) (twin : Machine.t) (m : Machine.t) (n : int)
    (from : int) (distance : int) : unit =
  for _i = 1 to n do Machine.step twin done;
  if picture m <> picture twin then begin
    (match T.translate j.mem j.limit from distance with
     | Some (code, last) ->
         list j from last;
         prerr_string (text "block" code)
     | None -> ());
    prerr_endline (Printf.sprintf "-jit-check: %d instructions from %d" n from);
    prerr_endline ("the code:        " ^ picture m);
    prerr_endline ("the interpreter: " ^ picture twin);
    exit 3
  end

(* native, block by block, the twin after it *)
let checked (j : jit) (m : Machine.t) : Machine.t -> unit =
  T.single := true;
  let megs = Word.size m.mem / (1024 * 1024) in
  let twin : Machine.t = Machine.create megs "" false in
  twin.post <- (fun _ a -> raise (Posted a));
  for i = 0 to (Word.size m.mem / 4) - 1 do
    Word.set32 twin.mem.ba (4 * i) (Word.get32 m.mem.ba (4 * i))
  done;
  twin.pc <- m.pc; twin.sp <- m.sp; twin.fp <- m.fp;
  let started = ref false in
  fun m ->
    if !started then step_twin twin m;
    started := true;
    let rec blocks () : unit =
      let from = m.pc and before = !ran in
      let distance = m.fp - m.sp in
      native j m;
      let n = int_of_float (!ran -. before) in
      follow j twin m n from distance;
      if n > 0 then blocks () in
    blocks ()

let start (m : Machine.t) (check : bool) : (Machine.t -> unit) option =
  if not Code_memory.available || Sys.word_size <> 32 then None
  else begin
    let area = Word.zeros T.area_size in
    let base, put_code = Code_memory.region code_size in
    let j = { mem = m.mem; limit = m.limit; area; ends = Hashtbl.create 4096;
              places = Array.make slots (-1); counts = Array.make slots 0;
              base; put = put_code; first = 0; next = 0;
              enter = (fun _ -> ()) } in
    put j T.size_at (Word.size m.mem / 4);
    put j T.limit_words_at (m.limit / 4);
    put j T.exit_at (load j (assemble (exit_code ())));
    let way_in = load j (assemble (enter_code ())) in
    j.enter <- Obj.obj (Code_memory.closure way_in);
    List.iter (fun (op, code) ->
      put j (List.assoc op T.routines) (load j (assemble code)))
      (Routines.make check);
    j.first <- j.next;
    m.mem.written <- written j;
    Machine.jit_counts := counts;
    Some (if check then checked j m else native j)
  end

let () = Machine.jit := Some start
