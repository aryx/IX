(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Arm32_code.mli *)

(*****************************************************************************)
(* Arm's instructions *)
(*****************************************************************************)

type size = Byte | Word

type cond = EQ | NE | HS | LO | HI | LS | GE | LT | GT | LE | AL

type shift = Lsl | Lsr | Asr | Ror

type op2 =
  | Imm of int
  | Reg of int
  | Shift_imm of int * shift * int
  | Shift_reg of int * shift * int

type dop = And | Eor | Sub | Rsb | Add | Cmp | Orr | Mov | Bic | Mvn

type ins =
  | Dp of cond * dop * int * int * op2
  | Mul of int * int * int
  | Load of size * int * int * int
  | Store of size * int * int * int
  | Load_index of size * int * int * int
  | Store_index of size * int * int * int
  | Branch of cond * int
  | Jump of int
  | Label of int

let cond_bits (c : cond) : int =
  match c with
  | EQ -> 0 | NE -> 1 | HS -> 2 | LO -> 3 | HI -> 8 | LS -> 9 | GE -> 10
  | LT -> 11 | GT -> 12 | LE -> 13 | AL -> 14
let cond_name (c : cond) : string =
  match c with
  | EQ -> "EQ" | NE -> "NE" | HS -> "HS" | LO -> "LO" | HI -> "HI"
  | LS -> "LS" | GE -> "GE" | LT -> "LT" | GT -> "GT" | LE -> "LE" | AL -> ""
let dop_bits (o : dop) : int =
  match o with
  | And -> 0 | Eor -> 1 | Sub -> 2 | Rsb -> 3 | Add -> 4 | Cmp -> 10 | Orr -> 12
  | Mov -> 13 | Bic -> 14 | Mvn -> 15
let dop_name (o : dop) : string =
  match o with
  | And -> "AND" | Eor -> "EOR" | Sub -> "SUB" | Rsb -> "RSB"
  | Add -> "ADD" | Cmp -> "CMP" | Orr -> "ORR"
  | Mov -> "MOVW" | Bic -> "BIC" | Mvn -> "MVN"
let shift_bits (s : shift) : int =
  match s with Lsl -> 0 | Lsr -> 1 | Asr -> 2 | Ror -> 3
let shift_name (s : shift) : string =
  match s with Lsl -> "<<" | Lsr -> ">>" | Asr -> "->" | Ror -> "@>"

(* (in Int32: an int of 31 bits would lose the top bit of the rotation.
 * What Int32's loop finds is remembered: the values it is for are few, a
 * mask's and negative offsets, and it costs 660 instructions under
 * mini-5i) *)
let rotated_others : (int, int) Hashtbl.t = Hashtbl.create 64

let rec rotated (v : int) : int =
  if v >= 0 && v < 256 then v
  else if v > 0 && v < 0x40000000 then begin
    (* (opti: without Int32, each a block allocated on arm32; v's bits
     * are below the 31st, so its 8 are not around the word's end: they
     * start at its lowest bit set, rounded down to even, the
     * rotation's smallest, as Int32's loop below finds it: the
     * encoding of toolchain.keys's blocks 1.86 s before, 1.69 s) *)
    let rec low t = if (v lsr t) land 1 = 1 then t else low (t + 1) in
    let e = low 0 land lnot 1 in
    if v lsr e < 256 then (((32 - e) / 2) lsl 8) lor (v lsr e) else -1
  end else
  match Hashtbl.find_opt rotated_others v with
  | Some r -> r
  | None -> let r = rotated32 v in Hashtbl.replace rotated_others v r; r

and rotated32 (v : int) : int =
  let v = Int32.of_int v in
  let rec go r =
    if r = 16 then -1
    else
      (* v rotated left by 2r: the 8 bits, when it fits *)
      let x = Int32.logor (Int32.shift_left v (2 * r))
                (Int32.shift_right_logical v (32 - (2 * r))) in
      (* (ints compared: Int32s are compared by mini-ml's polymorphic
       * compare) *)
      if Int32.to_int (Int32.shift_right_logical x 8) = 0
      then (r lsl 8) lor Int32.to_int x else go (r + 1) in
  if Int32.to_int (Int32.shift_right_logical v 8) = 0 then Int32.to_int v
  else go 1

(* A word is written as its 28 low bits and its condition's 4: no int of
 * 31 bits holds the word (an Int32 is a block allocated for each). *)

(* the condition of the instruction's word *)
let ins_cond (i : ins) : cond =
  match i with Dp (c, _, _, _, _) | Branch (c, _) -> c | _ -> AL

(* the word of condition c and low bits at [here], little-endian *)
let put_word (b : Bytes.t) (here : int) (c : cond) (low : int) : unit =
  Bytes.set_uint16_le b here (low land 0xffff);
  Bytes.set_uint16_le b (here + 2) ((low lsr 16) lor (cond_bits c lsl 12))

let op2_bits (o : op2) : int =
  match o with
  | Imm v ->
      let r = rotated v in
      if r < 0 then failwith (Printf.sprintf "jit: no immediate %d" v);
      (1 lsl 25) lor r
  | Reg r -> r
  | Shift_imm (r, s, n) -> ((n land 31) lsl 7) lor (shift_bits s lsl 5) lor r
  | Shift_reg (r, s, rs) -> (rs lsl 8) lor (shift_bits s lsl 5) lor 0x10 lor r

(* the instruction at [here] (bytes), the labels at [at]: its word's low
 * 28 bits *)
let encode_ins (at : int array) (here : int) (i : ins) : int =
  match i with
  | Dp (_, op, rd, rn, o) ->
      let s = if op = Cmp then 1 lsl 20 else 0 in
      let rd = if op = Cmp then 0 else rd in
      let rn = if op = Mov || op = Mvn then 0 else rn in
      (dop_bits op lsl 21) lor s lor (rn lsl 16) lor (rd lsl 12) lor op2_bits o
  | Mul (rd, rn, rm) -> (rd lsl 16) lor (rm lsl 8) lor 0x90 lor rn
  | Load (sz, rd, rn, off) | Store (sz, rd, rn, off) ->
      let l = match i with Load _ -> 1 lsl 20 | _ -> 0 in
      let b = if sz = Byte then 1 lsl 22 else 0 in
      let up = if off >= 0 then 1 lsl 23 else 0 in
      (1 lsl 26) lor (1 lsl 24) lor up lor b lor l lor (rn lsl 16)
      lor (rd lsl 12) lor abs off
  | Load_index (sz, rd, rn, rm) | Store_index (sz, rd, rn, rm) ->
      let l = match i with Load_index _ -> 1 lsl 20 | _ -> 0 in
      let b = if sz = Byte then 1 lsl 22 else 0 in
      (0x78 lsl 20) lor b lor l lor (rn lsl 16) lor (rd lsl 12) lor rm
  | Branch (_, l) -> (0xa lsl 24) lor (((at.(l) - here - 8) asr 2) land 0xffffff)
  | Jump r -> (* (as mini-asm: pc = r + 0) *)
      (1 lsl 25) lor (dop_bits Add lsl 21) lor (r lsl 16) lor (15 lsl 12)
  | Label _ -> assert false

let reg (r : int) : string = "R" ^ string_of_int r

let op2_text (o : op2) : string =
  match o with
  | Imm v -> "$" ^ string_of_int v
  | Reg r -> reg r
  | Shift_imm (r, s, n) -> reg r ^ shift_name s ^ string_of_int n
  | Shift_reg (r, s, rs) -> reg r ^ shift_name s ^ reg rs

(* Plan 9's text: the operands from the source to the destination *)
let text_ins (i : ins) : string =
  let dot c = if c = AL then "" else "." ^ cond_name c in
  match i with
  | Dp (c, (Mov | Mvn as op), rd, _, o) ->
      Printf.sprintf "\t%s%s\t%s, %s\n" (dop_name op) (dot c) (op2_text o)
        (reg rd)
  | Dp (c, Cmp, _, rn, o) ->
      Printf.sprintf "\tCMP%s\t%s, %s\n" (dot c) (op2_text o) (reg rn)
  | Dp (c, op, rd, rn, o) ->
      Printf.sprintf "\t%s%s\t%s, %s, %s\n" (dop_name op) (dot c) (op2_text o)
        (reg rn) (reg rd)
  | Mul (rd, rn, rm) ->
      Printf.sprintf "\tMUL\t%s, %s, %s\n" (reg rm) (reg rn) (reg rd)
  | Load (sz, rd, rn, off) ->
      Printf.sprintf "\t%s\t%d(%s), %s\n" (if sz = Word then "MOVW" else "MOVBU")
        off (reg rn) (reg rd)
  | Store (sz, rd, rn, off) ->
      Printf.sprintf "\t%s\t%s, %d(%s)\n" (if sz = Word then "MOVW" else "MOVB")
        (reg rd) off (reg rn)
  | Load_index (sz, rd, rn, rm) ->
      Printf.sprintf "\t%s\t%s<<0(%s), %s\n"
        (if sz = Word then "MOVW" else "MOVBU") (reg rm) (reg rn) (reg rd)
  | Store_index (sz, rd, rn, rm) ->
      Printf.sprintf "\t%s\t%s, %s<<0(%s)\n"
        (if sz = Word then "MOVW" else "MOVB") (reg rd) (reg rm) (reg rn)
  | Branch (c, l) -> Printf.sprintf "\tB%s\tL%d\n" (cond_name c) l
  | Jump r -> Printf.sprintf "\tB\t(%s)\n" (reg r)
  | Label l -> Printf.sprintf "L%d:\n" l

(* The instructions as bytes, little-endian, at an address of their own:
 * a label's offset, then the words *)
let assemble (code : ins list) : string =
  let labels = List.fold_left (fun n i ->
      match i with Label l -> max n (l + 1) | _ -> n) 0 code in
  let at = Array.make labels 0 in
  let n = List.fold_left (fun here i ->
      match i with Label l -> at.(l) <- here; here | _ -> here + 4) 0 code in
  let b = Bytes.create n in
  ignore (List.fold_left (fun here i ->
      match i with
      | Label _ -> here
      | _ -> put_word b here (ins_cond i) (encode_ins at here i); here + 4)
    0 code);
  Bytes.to_string b

let text (name : string) (code : ins list) : string =
  String.concat ""
    (Printf.sprintf "\tTEXT\t%s(SB), $-4\n" name :: List.map text_ins code)

let check (encode : string -> string) (name : string) (code : ins list)
    (bytes : string) : unit =
  let t = text name code in
  let theirs = encode t in
  (* (mini-ld's text ends at a multiple of 8 bytes, zeros after) *)
  let n = String.length bytes in
  let extra = String.length theirs - n in
  let padded = extra >= 0 && extra <= 4 && String.sub theirs 0 n = bytes
               && String.sub theirs n extra = String.make extra '\000' in
  if not padded then begin
    prerr_string t;
    let n = min (String.length bytes) (String.length theirs) in
    let rec first i =
      if i < n && String.sub bytes i 4 = String.sub theirs i 4 then first (i + 4)
      else i in
    let i = first 0 in
    let words s =
      String.concat " " (List.init (String.length s / 4) (fun k ->
        Printf.sprintf "%08lx" (String.get_int32_le s (4 * k)))) in
    prerr_endline ("mine:  " ^ words bytes);
    prerr_endline ("mini-asm's: " ^ words theirs);
    let get s =
      if i < String.length s then Printf.sprintf "%08lx" (String.get_int32_le s i)
      else "none" in
    failwith (Printf.sprintf
      "-jit-check: %s: at %d, %s where mini-asm's is %s (%d bytes, %d)"
      name i (get bytes) (get theirs) (String.length bytes) (String.length theirs))
  end

(*****************************************************************************)
(* The code as it is written *)
(*****************************************************************************)

type gen = { mutable code : ins list; mutable labels : int }

let emit (g : gen) (i : ins) : unit = g.code <- i :: g.code
let label (g : gen) : int =
  let l = g.labels in g.labels <- l + 1; l
let dp (g : gen) (op : dop) (rd : int) (rn : int) (o : op2) : unit =
  emit g (Dp (AL, op, rd, rn, o))

(* (by arm's immediates: a byte at a time, or the complement's) *)
let const (g : gen) (r : int) (v : int) : unit =
  let bytes v =
    let first = ref true in
    List.iter (fun sh ->
      let b = v land (0xff lsl sh) in
      if b <> 0 || (sh = 24 && !first) then begin
        if !first then dp g Mov r 0 (Imm b) else dp g Orr r r (Imm b);
        first := false
      end) [ 0; 8; 16; 24 ] in
  if v >= 0 && rotated v >= 0 then dp g Mov r 0 (Imm v)
  else if v < 0 then begin
    bytes (lnot v);
    dp g Mvn r 0 (Reg r)
  end
  else bytes v

let add_const (g : gen) (r : int) (k : int) : unit =
  if k = 0 then ()
  else if k > 0 && rotated k >= 0 then dp g Add r r (Imm k)
  else if k < 0 && rotated (-k) >= 0 then dp g Sub r r (Imm (-k))
  else begin const g 3 k; dp g Add r r (Reg 3) end
