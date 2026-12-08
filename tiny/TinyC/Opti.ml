(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Opti.mli *)
module M = TinyLibMachine

(*****************************************************************************)
(* The switches *)
(*****************************************************************************)

let passes = [ "unused"; "regs"; "alias"; "imm"; "udiv"; "fuse" ]
let enabled : string list ref = ref []
let on (name : string) : bool = List.mem name !enabled

let select (o : string) : bool =
  match o with
  | "3" -> enabled := passes; true
  | "0" -> enabled := []; true
  | _ when List.mem o passes ->
      if not (on o) then enabled := o :: !enabled;
      true
  | _ -> false

(*****************************************************************************)
(* unused: on the stack machine's code *)
(*****************************************************************************)

(* A value dropped does not need what only computed it from the value
 * below with a constant: x++ as a statement is x += 1, then - 1, then
 * dropped, and the - 1 goes (old: Lower's, at each Drop, always). *)
let rec computed (code : Lower.ir list) =
  match code with
  | Lower.Ext _ :: rest -> computed rest
  | Lower.Op (Tree.A (Tree.Add | Tree.Sub), _) :: Lower.Imm _ :: rest ->
      computed rest
  | _ -> code

let unused (code : Lower.ir list) : Lower.ir list =
  if not (on "unused") then code
  else
    List.rev
      (List.fold_left (fun acc i ->
           match i with
           | Lower.Drop -> Lower.Drop :: computed acc
           | _ -> i :: acc)
         [] code)

(*****************************************************************************)
(* regs: which variables in registers *)
(*****************************************************************************)

(* The stack's registers that the function's code never reaches keep its
 * variables, the heaviest first: a first run, with every variable in
 * memory, tells how deep the stack goes (a variable in a register only
 * makes it shallower), and the second run gives the variables the
 * registers above that depth, up to r12 (old: every variable in its
 * frame's slot, a read its address and a load: Machine's loop, its
 * stages 1 and 2). *)
let registers (deepest : unit -> int)
    (vars : (Tree.place * (Types.ty * int)) list)
    : (Tree.place * (int * Types.ty)) list =
  if not (on "regs") then []
  else begin
    let deepest = deepest () in
    List.filteri (fun i _ -> deepest + 1 + i <= 12) vars
    |> List.mapi (fun i (p, (t, _)) -> p, (deepest + 1 + i, t))
  end

(*****************************************************************************)
(* imm and udiv: an operand as the instruction's immediate *)
(*****************************************************************************)

(* When b, the operand, is a constant that fits the immediate of o's
 * instruction: the instruction, and the immediate. A subtraction adds
 * the negation, and == and != compare by an addition of the negation
 * too. *)
let immediate (o : Tree.binop) u (b : int32 option) : (M.alu * int) option =
  match b with
  | None -> None
  | Some c ->
    let within lo hi =
      Int32.compare c (Int32.of_int lo) >= 0
      && Int32.compare c (Int32.of_int hi) < 0 in
    let signed op =
      if within (-0x8000) 0x8000 then Some (op, Int32.to_int c) else None
    and negated op =
      if within (-0x7fff) 0x8001 then Some (op, - (Int32.to_int c)) else None
    and unsigned op =
      if within 0 0x10000 then Some (op, Int32.to_int c) else None
    and shift op = if within 0 32 then Some (op, Int32.to_int c) else None in
    (* udiv: an unsigned / or % by a power of two up to 65536 (the and's
     * immediate), a shift or an and, not a call of __udivmod
     * (nsievebits' i / 32 and i % 32: 60 times gcc -O3's time before,
     * languages/c/tests/speed.sh) *)
    let n = Int32.to_int c in
    let rec log2 n = if n = 1 then 0 else 1 + log2 (n / 2) in
    let power = on "udiv" && within 1 0x10001 && n land (n - 1) = 0 in
    match o with
    | Tree.A Tree.Div when u && power -> Some (M.Shr, log2 n)
    | Tree.A Tree.Mod when u && power -> Some (M.And, n - 1)
    | Tree.A Tree.Add -> signed M.Add
    | Tree.A Tree.Sub -> negated M.Add
    | Tree.A Tree.And -> unsigned M.And
    | Tree.A Tree.Or -> unsigned M.Or
    | Tree.A Tree.Xor -> unsigned M.Xor
    | Tree.A Tree.Shl -> shift M.Shl
    | Tree.A Tree.Shr -> shift (if u then M.Shr else M.Sar)
    | Tree.R Tree.Lt -> signed (if u then M.Sltu else M.Slt)
    | Tree.R Tree.Eq -> negated M.Add
    | Tree.R Tree.Ne -> negated M.Add
    | _ -> None

(*****************************************************************************)
(* fuse: on the last line *)
(*****************************************************************************)

(* A variable's Set after an instruction that computed the value in v, a
 * word: the instruction writes the variable's register r instead *)
let fused (last : M.line option) v r size : M.line option =
  if not (on "fuse") || size <> 4 then None
  else
    match last with
    | Some (M.Instr (M.Alu (op, d, x, y))) when d = v ->
        Some (M.Instr (M.Alu (op, r, x, y)))
    | Some (M.Instr (M.Alui (op, d, x, k))) when d = v ->
        Some (M.Instr (M.Alui (op, r, x, k)))
    | _ -> None

(* a Drop of the top slot, just copied into: the copy was for nothing *)
let dropped_copy (last : M.line option) top : bool =
  on "fuse"
  && (match last with Some (M.Mov (d, _)) -> d = top | _ -> false)
