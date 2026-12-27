(*s: tiny/TinyLibMachine.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyLibMachine.mli *)

(*****************************************************************************)
(* The instructions *)
(*****************************************************************************)

type reg = [%mli]
[@@deriving show]

type alu = [%mli]
[@@deriving show]
type cmp = [%mli]
[@@deriving show]
type size = [%mli]
[@@deriving show]

type instr = [%mli]
[@@deriving show]

(*s: constant [[TinyLibMachine.alus]] *)
(* Array.of_list: tiny-ml does not read [| ... |] *)
let alus =
  Array.of_list [ Add; Sub; Mul; Div; Rem; And; Or; Xor; Shl; Shr; Sar; Slt;
                  Sltu ]
(*e: constant [[TinyLibMachine.alus]] *)
(*s: constant [[TinyLibMachine.alu_names]] *)
let alu_names =
  Array.of_list [ "add"; "sub"; "mul"; "div"; "rem"; "and"; "or"; "xor";
                  "shl"; "shr"; "sar"; "slt"; "sltu" ]
(*e: constant [[TinyLibMachine.alu_names]] *)
(*s: constant [[TinyLibMachine.cmps]] *)
let cmps = Array.of_list [ Eq; Ne; Lt; Ge; Ltu; Geu ]
(*e: constant [[TinyLibMachine.cmps]] *)
(*s: constant [[TinyLibMachine.cmp_names]] *)
let cmp_names = Array.of_list [ "beq"; "bne"; "blt"; "bge"; "bltu"; "bgeu" ]
(*e: constant [[TinyLibMachine.cmp_names]] *)
(*s: function [[TinyLibMachine.index]] *)
let index a x = let rec go i = if a.(i) = x then i else go (i + 1) in go 0
(*e: function [[TinyLibMachine.index]] *)

(*s: function [[TinyLibMachine.imm_name]] *)
(* an immediate form's name: the operation's with an i, except sltiu
 * (as in MIPS) *)
let imm_name op =
  match op with Sltu -> "sltiu" | _ -> alu_names.(index alus op) ^ "i"
(*e: function [[TinyLibMachine.imm_name]] *)

(*s: function [[TinyLibMachine.unsigned_imm]] *)
(* the immediate forms whose immediate is zero-extended, and the
 * operations that have an immediate form *)
let unsigned_imm op = match op with And | Or | Xor -> true | _ -> false
(*e: function [[TinyLibMachine.unsigned_imm]] *)
(*s: function [[TinyLibMachine.has_imm]] *)
let has_imm op = match op with Mul | Div | Rem | Sub -> false | _ -> true
(*e: function [[TinyLibMachine.has_imm]] *)

(*s: function [[TinyLibMachine.sext16]] *)
let sext16 v = ((v land 0xffff) lxor 0x8000) - 0x8000
(*e: function [[TinyLibMachine.sext16]] *)

type instr_word = [%mli]
type word = [%mli]
[@@deriving show]

(*s: constant [[TinyLibMachine.sp]] *)
let sp = 14 and lr = 15
(*e: constant [[TinyLibMachine.sp]] *)

(*s: constant [[TinyLibMachine.csr_names]] *)
(* the machine's registers of control, by number (TinyMachineDevices's) *)
let csr_names =
  Array.of_list [ "status"; "epc"; "cause"; "tval"; "tvec"; "time"; "timecmp";
                  "base"; "bound"; "core"; "ip"; "ie"; "satp"; "scratch";
                  "rate"; "cores"; "tbase"; "tbound" ]
(*e: constant [[TinyLibMachine.csr_names]] *)

(*s: exception [[TinyLibMachine.Error]] *)
exception Error of string
(*e: exception [[TinyLibMachine.Error]] *)
(*s: function [[TinyLibMachine.error]] *)
let error s = raise (Error s)
(*e: function [[TinyLibMachine.error]] *)

type machine_instr = [%mli]
[@@deriving show]

(*s: function [[TinyLibMachine.encode_machine]] *)
let encode_machine (m : machine_instr) : instr_word =
  let w op d a k = (op lsl 24) lor (d lsl 20) lor (a lsl 16) lor k in
  match m with
  | Csrr (d, c) -> w 0x3a d 0 c
  | Csrw (c, a) -> w 0x3b 0 a c
  | Eret -> w 0x3c 0 0 0
  | Wfi -> w 0x37 0 0 0
  | Csrrw (d, c, a) -> w 0x3e d a c
  | Amoswap (d, a, b) -> w 0x3d d a b
(*e: function [[TinyLibMachine.encode_machine]] *)

(*s: function [[TinyLibMachine.decode_machine]] *)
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
(*e: function [[TinyLibMachine.decode_machine]] *)

(*s: function [[TinyLibMachine.hex]] *)
(* a number in hexadecimal: 0x and its digits *)
let hex n = Printf.sprintf "0x%x" n
(*e: function [[TinyLibMachine.hex]] *)

(*s: function [[TinyLibMachine.encode]] *)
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
(*e: function [[TinyLibMachine.encode]] *)

(*s: function [[TinyLibMachine.decode]] *)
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
(*e: function [[TinyLibMachine.decode]] *)

(*s: function [[TinyLibMachine.reg_name]] *)
(* a register's name: zero, sp, lr, or r1 to r13 *)
let reg_name (r : reg) =
  if r = 0 then "zero" else if r = sp then "sp" else if r = lr then "lr"
  else "r" ^ string_of_int r
(*e: function [[TinyLibMachine.reg_name]] *)

(*s: function [[TinyLibMachine.text]] *)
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
(*e: function [[TinyLibMachine.text]] *)

(*s: function [[TinyLibMachine.listing]] *)
(* An instruction as a listing shows it, pc being its address: a
 * branch's or a jal's target is shown as an address. *)
let listing pc i =
  let target off = Some (hex (pc + 4 + (4 * off))) in
  match i with
  | Branch (_, _, _, off) -> text i (target off)
  | Jal (_, off) -> text i (target off)
  | _ -> text i None
(*e: function [[TinyLibMachine.listing]] *)

(*s: function [[TinyLibMachine.machine_text]] *)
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
(*e: function [[TinyLibMachine.machine_text]] *)

(*****************************************************************************)
(* The lines of assembly *)
(*****************************************************************************)

type sym = [%mli]
[@@deriving show]

type layout = [%mli]
[@@deriving show]

type line = [%mli]

and place = [%mli]
and target = [%mli]
[@@deriving show]


(*s: function [[TinyLibMachine.reg]] *)
(* (a register by its name) *)
let reg = reg_name
(*e: function [[TinyLibMachine.reg]] *)

(*s: function [[TinyLibMachine.word]] *)
(* a word, signed, in decimal *)
let word (v : word) = Int32.to_string v
(*e: function [[TinyLibMachine.word]] *)

(*s: function [[TinyLibMachine.target_text]] *)
let target_text (t : target) =
  match t with Name s -> s | Address n -> string_of_int n
(*e: function [[TinyLibMachine.target_text]] *)

(*s: function [[TinyLibMachine.quoted]] *)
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
(*e: function [[TinyLibMachine.quoted]] *)

(*s: function [[TinyLibMachine.label]] *)
let label (s : sym) : line = Layout (Label s)
(*e: function [[TinyLibMachine.label]] *)

(*s: function [[TinyLibMachine.print_line]] *)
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
(*e: function [[TinyLibMachine.print_line]] *)
(*e: tiny/TinyLibMachine.ml *)
