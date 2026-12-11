(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See Opcode.mli
 *)

type t =
  | Halt | Const | Local | Setlocal | Arg | Clo | Env | Global | Setglobal
  | Pop | Dup | Field | Setfield | Getidx | Setidx | Getbyte | Setbyte
  | Alloc | Make | Makestr | Tag | Size | Isint
  | Add | Sub | Mul | Div | Mod | Neg | And | Or | Xor | Lsl | Lsr | Asr
  | Eq | Ne | Lt | Le | Gt | Ge
  | Jump | Jumpz | Jumpnz | Call | Tailcall | Ret
  | Pushtrap | Poptrap | Raise | Io | Peek | Poke | Peekb | Pokeb | Sp
  | Obj | Addr | Blit | Fill

(* In the order of the type: an opcode's number is its rank here. *)
let all : (t * string) list =
  [ (Halt, "HALT"); (Const, "CONST"); (Local, "LOCAL");
    (Setlocal, "SETLOCAL"); (Arg, "ARG"); (Clo, "CLO"); (Env, "ENV");
    (Global, "GLOBAL"); (Setglobal, "SETGLOBAL"); (Pop, "POP");
    (Dup, "DUP"); (Field, "FIELD"); (Setfield, "SETFIELD");
    (Getidx, "GETIDX"); (Setidx, "SETIDX"); (Getbyte, "GETBYTE");
    (Setbyte, "SETBYTE"); (Alloc, "ALLOC"); (Make, "MAKE");
    (Makestr, "MAKESTR"); (Tag, "TAG"); (Size, "SIZE"); (Isint, "ISINT");
    (Add, "ADD"); (Sub, "SUB"); (Mul, "MUL"); (Div, "DIV"); (Mod, "MOD");
    (Neg, "NEG"); (And, "AND"); (Or, "OR"); (Xor, "XOR"); (Lsl, "LSL");
    (Lsr, "LSR"); (Asr, "ASR"); (Eq, "EQ"); (Ne, "NE"); (Lt, "LT");
    (Le, "LE"); (Gt, "GT"); (Ge, "GE"); (Jump, "JUMP"); (Jumpz, "JUMPZ");
    (Jumpnz, "JUMPNZ"); (Call, "CALL"); (Tailcall, "TAILCALL"); (Ret, "RET");
    (Pushtrap, "PUSHTRAP"); (Poptrap, "POPTRAP"); (Raise, "RAISE");
    (Io, "IO"); (Peek, "PEEK"); (Poke, "POKE"); (Peekb, "PEEKB");
    (Pokeb, "POKEB"); (Sp, "SP"); (Obj, "OBJ"); (Addr, "ADDR");
    (Blit, "BLIT"); (Fill, "FILL") ]

let rec rank (op : t) (l : (t * string) list) (i : int) : int =
  match l with
  | [] -> failwith "Opcode.code"
  | (o, _) :: rest -> if o = op then i else rank op rest (i + 1)

let code (op : t) : int = rank op all 0

let of_code (n : int) : t = fst (List.nth all n)

let name (op : t) : string = List.assoc op all

let rec find (s : string) (l : (t * string) list) : t =
  match l with
  | [] -> raise Not_found
  | (o, n) :: rest -> if n = s then o else find s rest

let of_name (s : string) : t = find s all
