(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* Arm32_code's words against mini-asm's and mini-ld's: each form of its
 * instructions, with every condition, operation and shift, and
 * immediates and offsets at the edges, its text assembled and encoded
 * by them (Arm32_code.check, which fails on a difference). What a JIT's
 * -jit-check does for the code of one run. *)

open Arm32_code

(* the text read and encoded at 0, as TinyMachineJitArm.encode_text *)
let encode (caps : < Cap.open_in; .. >) (text : string) : string =
  Arm.rotate := true;
  let obj =
    Parser_asm.parse (caps :> < Cap.open_in >) Asm.Arm (Fpath.v "jit.s") text in
  let (t : Arm.op Program.t) = Link.create Asm.Arm ~text_start:0 in
  Link.load_objects t ~decode:Arm.decode [ obj ];
  Arm.prepare t;
  Link.resolve t;
  Link.layout_data t;
  Link.drop_nops t;
  Arm.rewrite t;
  Arm.layout t;
  Bytes.to_string (Arm.encode t)

let conds = [ EQ; NE; HS; LO; HI; LS; GE; LT; GT; LE; AL ]
let shifts = [ Lsl; Lsr; Asr; Ror ]
let sizes = [ Byte; Word ]

let operands : op2 list =
  List.map (fun v -> Imm v) [ 0; 1; 255; 256; 1020; 0xff0000; 0x3000000 ]
  @ [ Reg 0; Reg 14 ]
  @ List.concat_map (fun s ->
      [ Shift_imm (3, s, 1); Shift_imm (0, s, 31); Shift_reg (2, s, 12) ])
      shifts

let forms : (string * ins list) list =
  [ ("operations",
     List.concat_map (fun op ->
       List.map (fun o -> Dp (AL, op, 3, 11, o)) operands)
       [ And; Eor; Sub; Rsb; Add; Cmp; Orr; Mov; Bic; Mvn ]);
    ("conditions", List.map (fun c -> Dp (c, Mov, 2, 0, Imm 1)) conds);
    ("branches",
     (Label 0 :: List.map (fun c -> Branch (c, 0)) conds)
     @ List.map (fun c -> Branch (c, 1)) conds @ [ Label 1; Jump 1; Jump 14 ]);
    ("multiplies", [ Mul (2, 0, 1); Mul (14, 3, 12) ]);
    ("loads_stores",
     List.concat_map (fun s ->
       List.concat_map (fun at -> [ Load (s, 2, 11, at); Store (s, 5, 9, at) ])
         [ 0; 4; -4; 4095; -4095 ]
       @ [ Load_index (s, 2, 8, 0); Store_index (s, 14, 7, 1) ]) sizes) ]

let () = Cap.main (fun caps ->
  List.iter (fun (name, code) ->
    check (encode caps) name code (assemble code);
    print_endline ("ok    " ^ name)) forms)
