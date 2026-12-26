(*s: micro/machine/Opcode.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The machine's instructions, shared by micro-ml, which emits them,
 * and micro-machine, which runs them. What each one does is in
 * micro/docs/machine.md.
 *
 * In an image an instruction is a word, its opcode's number and its
 * operand (Compile.write). The number is the opcode's rank in the type, which all
 * lists in the same order, with its name in the assembly text.
 *)

(*****************************************************************************)
(* The instructions *)
(*****************************************************************************)

(*s: type [[Opcode.t]] *)
type t =
  | Const | Local | Setlocal | Global | Setglobal
  | Pop | Dup | Load | Store | Loadx | Storex | Loadb | Storeb
  | Add | Sub | Mul | Div | Mod | Neg | And | Or | Xor | Lsl | Lsr | Asr
  | Eq | Ne | Lt | Le | Gt | Ge
  | Jump | Jumpz | Jumpnz | Jumpi | Call | Ret
  | Sp | Setsp | Fp | Setfp | Ext | Enter | Leave
(*e: type [[Opcode.t]] *)

(*s: constant [[Opcode.all]] *)
(* In the order of the type: an opcode's number is its rank here. *)
let all : (t * string) list =
  [ (Const, "CONST"); (Local, "LOCAL");
    (Setlocal, "SETLOCAL"); (Global, "GLOBAL"); (Setglobal, "SETGLOBAL");
    (Pop, "POP"); (Dup, "DUP"); (Load, "LOAD"); (Store, "STORE");
    (Loadx, "LOADX"); (Storex, "STOREX"); (Loadb, "LOADB");
    (Storeb, "STOREB"); (Add, "ADD"); (Sub, "SUB"); (Mul, "MUL");
    (Div, "DIV"); (Mod, "MOD");
    (Neg, "NEG"); (And, "AND"); (Or, "OR"); (Xor, "XOR"); (Lsl, "LSL");
    (Lsr, "LSR"); (Asr, "ASR"); (Eq, "EQ"); (Ne, "NE"); (Lt, "LT");
    (Le, "LE"); (Gt, "GT"); (Ge, "GE"); (Jump, "JUMP"); (Jumpz, "JUMPZ");
    (Jumpnz, "JUMPNZ"); (Jumpi, "JUMPI"); (Call, "CALL"); (Ret, "RET");
    (Sp, "SP"); (Setsp, "SETSP"); (Fp, "FP"); (Setfp, "SETFP");
    (Ext, "EXT"); (Enter, "ENTER"); (Leave, "LEAVE") ]
(*e: constant [[Opcode.all]] *)

(*****************************************************************************)
(* Numbers and names *)
(*****************************************************************************)

(*s: functions [[Opcode]] numbers and names *)
(* opti: a table, made once: the compiler asks once an instruction, and
 * a walk down all compared 9% of the boot's instructions.
 * old: let rec rank op l i = match l with [] -> failwith "Opcode.code"
 *      | (o, _) :: rest -> if o = op then i else rank op rest (i + 1) *)
let codes_ : (t, int) Hashtbl.t = Hashtbl.create 64
let () = all |> List.iteri (fun i (op, _) -> Hashtbl.replace codes_ op i)

let code (op : t) : int = Hashtbl.find codes_ op

let of_code (n : int) : t = fst (List.nth all n)

let name (op : t) : string = List.assoc op all
(*e: functions [[Opcode]] numbers and names *)

(*s: function [[Opcode.of_name]] *)
let rec find (s : string) (l : (t * string) list) : t =
  match l with
  | [] -> raise Not_found
  | (o, n) :: _ when n = s -> o
  | _ :: rest -> find s rest

(* [of_name s]: the opcode named s in the assembly text; raises
 * Not_found. *)
let of_name (s : string) : t = find s all
(*e: function [[Opcode.of_name]] *)

(*s: function [[Opcode.relative]] *)
(* Whether its operand, a label, is written as the distance from the
 * instruction to it, in words, which fits in the instruction's own. *)
let relative (op : t) : bool = op = Jump || op = Jumpz || op = Jumpnz
(*e: function [[Opcode.relative]] *)

(*****************************************************************************)
(* The devices *)
(*****************************************************************************)

(*s: constant [[Opcode.mailbox]] *)
(* The last word of the address space, past any memory: a message's
 * address stored there is given to its device (machine.md). *)
let mailbox : int = -4
(*e: constant [[Opcode.mailbox]] *)
(*e: micro/machine/Opcode.ml *)
