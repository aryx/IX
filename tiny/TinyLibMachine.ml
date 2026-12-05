(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyLibMachine.mli *)

(*****************************************************************************)
(* The instructions *)
(*****************************************************************************)

type reg = int
[@@deriving show]

type alu =
  | Add | Sub | Mul | Div | Rem | And | Or | Xor | Shl | Shr | Sar | Slt | Sltu
[@@deriving show]
type cmp = Eq | Ne | Lt | Ge | Ltu | Geu
[@@deriving show]
type size = W | B
[@@deriving show]

type instr =
  | Alu of alu * reg * reg * reg          (* d, a, b *)
  | Alui of alu * reg * reg * int
      (* d, a, imm: add and or xor shl shr sar slt sltu *)
  | Lui of reg * int
  | Load of size * reg * reg * int        (* d, a, offset *)
  | Store of size * reg * reg * int       (* the value's register, a, offset *)
  | Branch of cmp * reg * reg * int
      (* d, a, offset in words, from pc + 4 *)
  | Jal of reg * int
  | Jalr of reg * reg * int
  | Sys of int
[@@deriving show]

(* Array.of_list: tiny-ml does not read [| ... |] *)
let alus =
  Array.of_list [ Add; Sub; Mul; Div; Rem; And; Or; Xor; Shl; Shr; Sar; Slt;
                  Sltu ]
let alu_names =
  Array.of_list [ "add"; "sub"; "mul"; "div"; "rem"; "and"; "or"; "xor";
                  "shl"; "shr"; "sar"; "slt"; "sltu" ]
let cmps = Array.of_list [ Eq; Ne; Lt; Ge; Ltu; Geu ]
let cmp_names = Array.of_list [ "beq"; "bne"; "blt"; "bge"; "bltu"; "bgeu" ]
let index a x = let rec go i = if a.(i) = x then i else go (i + 1) in go 0

(* an immediate form's name: the operation's with an i, except sltiu
 * (as in MIPS) *)
let imm_name op =
  match op with Sltu -> "sltiu" | _ -> alu_names.(index alus op) ^ "i"

(* the immediate forms whose immediate is zero-extended, and the
 * operations that have an immediate form *)
let unsigned_imm op = match op with And | Or | Xor -> true | _ -> false
let has_imm op = match op with Mul | Div | Rem | Sub -> false | _ -> true

let sext16 v = ((v land 0xffff) lxor 0x8000) - 0x8000

(* An instruction's word is an int, and any 32 bits are an Int32 (the
 * .mli says why). *)
type instr_word = int
type word = int32
[@@deriving show]

let sp = 14 and lr = 15

(* the machine's registers of control, by number (TinyMachineDevices's) *)
let csr_names =
  Array.of_list [ "status"; "epc"; "cause"; "tval"; "tvec"; "time"; "timecmp";
                  "base"; "bound"; "core"; "ip"; "ie"; "satp"; "scratch";
                  "rate"; "cores"; "tbase"; "tbound" ]

exception Error of string
let error s = raise (Error s)

(* The machine's own instructions, which TinyMachineDevices runs, not
 * the CPU. A register of control (csr) is given by its number. *)
type machine_instr =
  | Csrr of reg * int                 (* d, csr *)
  | Csrw of int * reg                 (* csr, a *)
  | Eret
  | Wfi
  | Csrrw of reg * int * reg          (* d, csr, a: both at once *)
  | Amoswap of reg * reg * reg        (* d, a, (b) *)
[@@deriving show]

let encode_machine (m : machine_instr) : instr_word =
  let w op d a k = (op lsl 24) lor (d lsl 20) lor (a lsl 16) lor k in
  match m with
  | Csrr (d, c) -> w 0x3a d 0 c
  | Csrw (c, a) -> w 0x3b 0 a c
  | Eret -> w 0x3c 0 0 0
  | Wfi -> w 0x37 0 0 0
  | Csrrw (d, c, a) -> w 0x3e d a c
  | Amoswap (d, a, b) -> w 0x3d d a b

(* Returns None for a word that is not a machine instruction, or that
 * names a register of control the machine does not have. *)
let decode_machine (w : instr_word) : machine_instr option =
  let op = (w lsr 24) land 0xff and d = (w lsr 20) land 15
  and a = (w lsr 16) land 15 and k = w land 0xffff in
  let csr = k < Array.length csr_names in
  match op with
  | 0x3a when csr -> Some (Csrr (d, k))
  | 0x3b when csr -> Some (Csrw (k, a))
  | 0x3c -> Some Eret
  | 0x37 -> Some Wfi
  | 0x3e when csr -> Some (Csrrw (d, k, a))
  | 0x3d -> Some (Amoswap (d, a, k land 15))
  | _ -> None

(* a number in hexadecimal: 0x and its digits *)
let hex n = Printf.sprintf "0x%x" n

(* The opcodes: 0x01-0x0d are the ALU's, 0x11-0x1d its immediate forms,
 * then come the others. 0 is no instruction, so that zeroed memory
 * stops a program. The opcodes stop at 0x3f, which keeps instr_word an
 * int. *)
let encode i : instr_word =
  let w op d a imm =
    (op lsl 24) lor (d lsl 20) lor (a lsl 16) lor (imm land 0xffff) in
  let fits16 v = v >= -0x8000 && v < 0x8000 in
  match i with
  | Alu (op, d, a, b) -> w (1 + index alus op) d a b
  | Alui (op, d, a, imm) ->
      if not (if unsigned_imm op then imm >= 0 && imm < 0x10000
              else fits16 imm) then
        error ("immediate " ^ string_of_int imm ^ " out of range");
      w (0x11 + index alus op) d a imm
  | Lui (d, imm) -> w 0x20 d 0 imm
  | Load (s, d, a, off) ->
      if not (fits16 off) then
        error ("offset " ^ string_of_int off ^ " out of range");
      w (if s = W then 0x21 else 0x22) d a off
  | Store (s, d, a, off) ->
      if not (fits16 off) then
        error ("offset " ^ string_of_int off ^ " out of range");
      w (if s = W then 0x23 else 0x24) d a off
  | Branch (c, d, a, off) ->
      if not (fits16 off) then error "branch too far";
      w (0x30 + index cmps c) d a off
  | Jal (d, off) ->
      if not (fits16 off) then error "jump too far";
      w 0x38 d 0 off
  | Jalr (d, a, off) -> w 0x39 d a off
  | Sys n -> w 0x3f 0 0 n

let decode (w : instr_word) =
  let op = (w lsr 24) land 0xff and d = (w lsr 20) land 15
  and a = (w lsr 16) land 15 and imm = w land 0xffff in
  match op with
  | _ when op >= 0x01 && op <= 0x0d ->
      Some (Alu (alus.(op - 1), d, a, imm land 15))
  | _ when op >= 0x11 && op <= 0x1d && has_imm alus.(op - 0x11) ->
      let alu = alus.(op - 0x11) in
      Some (Alui (alu, d, a, if unsigned_imm alu then imm else sext16 imm))
  | 0x20 -> Some (Lui (d, imm))
  | 0x21 -> Some (Load (W, d, a, sext16 imm))
  | 0x22 -> Some (Load (B, d, a, sext16 imm))
  | 0x23 -> Some (Store (W, d, a, sext16 imm))
  | 0x24 -> Some (Store (B, d, a, sext16 imm))
  | _ when op >= 0x30 && op <= 0x35 ->
      Some (Branch (cmps.(op - 0x30), d, a, sext16 imm))
  | 0x38 -> Some (Jal (d, sext16 imm))
  | 0x39 -> Some (Jalr (d, a, sext16 imm))
  | 0x3f -> Some (Sys imm)
  | _ -> None

(* a register's name: zero, sp, lr, or r1 to r13 *)
let reg_name (r : reg) =
  if r = 0 then "zero" else if r = sp then "sp" else if r = lr then "lr"
  else "r" ^ string_of_int r

(* An instruction's text, with its registers by their names. Its
 * immediate or offset is shown as the given text when there is one (a
 * label's name, an address). This is the one printer of instr, used by
 * listings (listing(), below) and by the assembly (print_line()). *)
let text (i : instr) (imm_text : string option) : string =
  let r = reg_name in
  let imm k = match imm_text with Some s -> s | None -> string_of_int k in
  let mem off a = imm off ^ "(" ^ r a ^ ")" in
  match i with
  | Alu (op, d, a, b) ->
      alu_names.(index alus op) ^ "\t" ^ r d ^ ", " ^ r a ^ ", " ^ r b
  | Alui (op, d, a, k) ->
      imm_name op ^ "\t" ^ r d ^ ", " ^ r a ^ ", " ^ imm k
  | Lui (d, k) ->
      "lui\t" ^ r d ^ ", "
      ^ (match imm_text with Some s -> s | None -> hex k)
  | Load (s, d, a, off) ->
      (if s = W then "ldw" else "ldb") ^ "\t" ^ r d ^ ", " ^ mem off a
  | Store (s, d, a, off) ->
      (if s = W then "stw" else "stb") ^ "\t" ^ r d ^ ", " ^ mem off a
  | Branch (c, d, a, off) ->
      cmp_names.(index cmps c) ^ "\t" ^ r d ^ ", " ^ r a ^ ", " ^ imm off
  | Jal (d, off) -> "jal\t" ^ r d ^ ", " ^ imm off
  | Jalr (d, a, off) -> "jalr\t" ^ r d ^ ", " ^ mem off a
  | Sys k -> "sys\t" ^ imm k

(* An instruction as a listing shows it, pc being its address: a
 * branch's or a jal's target is shown as an address. *)
let listing pc i =
  let target off = Some (hex (pc + 4 + (4 * off))) in
  match i with
  | Branch (_, _, _, off) -> text i (target off)
  | Jal (_, off) -> text i (target off)
  | _ -> text i None

(* a machine instruction's text, with its register of control by
 * name *)
let machine_text (m : machine_instr) =
  let r = reg_name and csr c = csr_names.(c) in
  match m with
  | Csrr (d, c) -> "csrr\t" ^ r d ^ ", " ^ csr c
  | Csrw (c, a) -> "csrw\t" ^ csr c ^ ", " ^ r a
  | Eret -> "eret"
  | Wfi -> "wfi"
  | Csrrw (d, c, a) -> "csrrw\t" ^ r d ^ ", " ^ csr c ^ ", " ^ r a
  | Amoswap (d, a, b) ->
      "amoswap\t" ^ r d ^ ", " ^ r a ^ ", (" ^ r b ^ ")"

(*****************************************************************************)
(* The lines of assembly *)
(*****************************************************************************)

type sym = string
[@@deriving show]

(* (TinyLibMachine.mli says each, in its groups; place and target
 * after line, as there) *)
type layout =
  | Label of sym
  | Align of int
  | Space of int
  | Piece
  | SectionCode
  | SectionData
[@@deriving show]

type line =
  | Instr of instr
  | Instr_at of instr * place * target
  | Machine of machine_instr

  | Li of reg * word
  | La of reg * sym
  | Mov of reg * reg
  | Call of sym
  | Jump of sym
  | Branch_to of cmp * reg * reg * sym
  | Ret
  | Bytes of int list
  | Ascii of string
  | Word of word
  | Word_sym of sym

  | Layout of layout

(* Where a label's address goes in an instruction or a word, and what
 * goes there (TinyLibMachine.mli has them by example). Full is all 32
 * bits of a word. *)
and place = Full | Abs | Hi | Lo | Pc
and target = Name of sym | Address of int
[@@deriving show]


(* (a register by its name) *)
let reg = reg_name

(* a word, signed, in decimal *)
let word (v : word) = Int32.to_string v

let target_text (t : target) =
  match t with Name s -> s | Address n -> string_of_int n

(* a string as .ascii writes it, with its quotes, backslashes,
 * newlines, tabs and 0 bytes escaped *)
let quoted s =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter (fun c ->
    match c with
    | '"' -> Buffer.add_string b "\\\""
    | '\\' -> Buffer.add_string b "\\\\"
    | '\n' -> Buffer.add_string b "\\n"
    | '\t' -> Buffer.add_string b "\\t"
    | '\000' -> Buffer.add_string b "\\0"
    | c -> Buffer.add_char b c) s;
  Buffer.add_char b '"';
  Buffer.contents b

let label (s : sym) : line = Layout (Label s)

let print_line (l : line) =
  let ins s = "\t" ^ s ^ "\n" in
  match l with
  | Instr i -> ins (text i None)
  | Instr_at (i, _, t) -> ins (text i (Some (target_text t)))
  | Machine m -> ins (machine_text m)
  | Li (d, v) -> ins ("li\t" ^ reg d ^ ", " ^ word v)
  | La (d, s) -> ins ("la\t" ^ reg d ^ ", " ^ s)
  | Mov (d, a) -> ins ("mov\t" ^ reg d ^ ", " ^ reg a)
  | Call s -> ins ("call\t" ^ s)
  | Jump s -> ins ("j\t" ^ s)
  | Branch_to (c, d, a, s) ->
      ins (cmp_names.(index cmps c) ^ "\t" ^ reg d ^ ", " ^ reg a
           ^ ", " ^ s)
  | Ret -> ins "ret"
  | Bytes l -> ins (".byte\t" ^ String.concat ", " (List.map string_of_int l))
  | Ascii s -> ins (".ascii\t" ^ quoted s)
  | Word v -> ins (".word\t" ^ word v)
  | Word_sym s -> ins (".word\t" ^ s)
  | Layout (Label s) -> s ^ ":\n"
  | Layout (Align k) -> ins (".align\t" ^ string_of_int k)
  | Layout (Space k) -> ins (".space\t" ^ string_of_int k)
  | Layout Piece -> ins ".piece"
  | Layout SectionCode -> ins ".text"
  | Layout SectionData -> ins ".data"
