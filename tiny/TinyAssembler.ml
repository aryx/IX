(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See TinyAssembler.mli
 *)
module M = TinyLibMachine
module E = TinyLibExecutable
module TSys = TinyLibSystem

(* what tiny-as asks for: its file read, its object written *)
type caps = < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr >

let usage = "usage: tiny-as [-o file.o | -S] file.s"
(* -h: how, by examples, each one as it runs *)
let help = usage ^ {|

tiny-machine's assembly (TinyLibMachine's instructions, li, la, call, ret...,
the machine's csrr, csrw, eret, csrrw, amoswap, wfi, and .word .byte .ascii
.asciz .space .align .text .data) to an object, file.o by default, for
tiny-ld. In tiny/tests/TinyCPU_tests/, for example:
  tiny-as hello.s                          hello.o: its words, its labels, the
                                           places a label's address goes
  tiny-ld -o hello hello.o && tiny-cpu hello            Hello, world
An error names the file and the line: hello.s:3: not a register: r16
  tiny-as -S hello.s                       the lines as parsed, printed again
                                           (the compilers' -S text): they assemble
                                           to the same object
|}

(*****************************************************************************)
(* Parsing *)
(*****************************************************************************)

(* ----------------------------------------------------------------*)
(* parsing integers *)
(* ----------------------------------------------------------------*)

(* A number is a 32-bit word, an int32 (Int32): tiny-ml's ints have 31
 * bits, and a word of tiny-ml's code (a tagged max_int, 2147483647) or
 * of its strings' bytes needs the 32nd. Int32 has no of_string, so
 * [number] reads it as an int64 (in decimal, or after 0x, 0o or 0b, as
 * OCaml writes them) and drops its bits past 32. *)
let number (s : string) : int32 option =
  Option.map Int64.to_int32 (Int64.of_string_opt s)

(* a number as an int, when it fits in 31 bits (its two top bits the
 * same: -1 or 0 once shifted) *)
let int_of (n : int32) : int =
  let top = Int32.to_int (Int32.shift_right n 30) in
  if top = 0 || top = -1 then Int32.to_int n
  else M.error "number out of range"

(* ----------------------------------------------------------------*)
(* parsing operands *)
(* ----------------------------------------------------------------*)

(* an operand: a number (a character too, 'c'), or a label *)
type operand = Num of int32 | Sym of M.sym

(* (a word that starts as a number does must be one: 99999999999999999999,
 * past 64 bits, is no label) *)
let operand (s : string) : operand =
  let s = String.trim s in
  if String.length s = 3 && s.[0] = '\'' && s.[2] = '\'' then
    Num (Int32.of_int (Char.code s.[1]))
  else
    match number s with
    | Some n -> Num n
    | None when s <> "" && (s.[0] = '-' || (s.[0] >= '0' && s.[0] <= '9'))
      -> M.error ("not a number: " ^ s)
    | None -> Sym s

let target_of (a : operand) : M.target =
  match a with
  | Num n -> M.Address (int_of n)
  | Sym s -> M.Name s

let parse_reg (s : string) : M.reg =
  match String.trim s with
  | "zero" -> 0 | "sp" -> M.sp | "lr" -> M.lr
  | s when String.length s >= 2 && s.[0] = 'r' ->
      (match int_of_string_opt (String_.drop_prefix s 1) with
       | Some n when n >= 0 && n < 16 -> n
       | _ -> M.error ("not a register: " ^ s))
  | s -> M.error ("not a register: " ^ s)

(* "off(ra)" or "(ra)" *)
let mem_operand (s : string) : M.reg * operand =
  let s = String.trim s in
  match String.index_opt s '(' with
  | Some i when s.[String.length s - 1] = ')' ->
      let off = String.trim (String.sub s 0 i) in
      parse_reg (String.sub s (i + 1) (String.length s - i - 2)),
      (if off = "" then Num Int32.zero else operand off)
  | _ -> M.error ("not a memory operand: " ^ s)

(* ----------------------------------------------------------------*)
(* parsing instructions *)
(* ----------------------------------------------------------------*)

(* the machine's own instructions: a register of control by its name *)
let machine_instr (name : string) (operands : string list) : M.line =
  let csr s =
    match List.assoc_opt (String.trim s)
            (List.mapi (fun k n -> n, k) (Array.to_list M.csr_names)) with
    | Some k -> k | None -> M.error ("not a register of control: " ^ s) in
  let r = parse_reg in
  match name, operands with
  | "csrr", [ d; c ] -> M.Machine (M.Csrr (r d, csr c))
  | "csrw", [ c; a ] -> M.Machine (M.Csrw (csr c, r a))
  | "eret", [] -> M.Machine M.Eret
  | "wfi", [] -> M.Machine M.Wfi
  | "csrrw", [ d; c; a ] -> M.Machine (M.Csrrw (r d, csr c, r a))
  | "amoswap", [ d; a; b ] ->
      let b = String.trim b in
      if String.length b < 2 || b.[0] <> '(' || b.[String.length b - 1] <> ')'
      then M.error "amoswap's address: (rN)";
      M.Machine (M.Amoswap (r d, r a, r (String.sub b 1 (String.length b - 2))))
  | _ ->
      M.error ("bad instruction: " ^ name ^ " " ^ String.concat ", " operands)

(* the instructions named by a table: the ALU's, their immediate forms,
 * the branches *)
type named = Op of M.alu | Imm of M.alu | Test of M.cmp

let named = Hashtbl.create 64
let () =
  M.alus |> Array.iter (fun op ->
    Hashtbl.replace named M.alu_names.(M.index M.alus op) (Op op);
    if M.has_imm op then Hashtbl.replace named (M.imm_name op) (Imm op));
  M.cmps |> Array.iter (fun c ->
    Hashtbl.replace named M.cmp_names.(M.index M.cmps c) (Test c))

(* an instruction whose immediate is a, absolute: the number in it, or
 * 0 and the label for the link *)
let with_imm (f : int -> M.instr) (a : operand) : M.line =
  match a with
  | Num n -> M.Instr (f (int_of n))
  | Sym s -> M.Instr_at (f 0, M.Abs, M.Name s)

(* a jump or a branch to a: 0, and the words to it for the link *)
let with_pc (f : int -> M.instr) (a : operand) : M.line =
  M.Instr_at (f 0, M.Pc, target_of a)


let instruction (name : string) (operands : string list) : M.line =
  let r = parse_reg in
  match Hashtbl.find_opt named name, operands with
  | Some (Op op), [ d; a; b ] -> M.Instr (M.Alu (op, r d, r a, r b))
  | Some (Imm op), [ d; a; v ] ->
      with_imm (fun k -> M.Alui (op, r d, r a, k)) (operand v)
  | Some (Test c), [ d; a; t ] ->
      (match operand t with
       | Sym s -> M.Branch_to (c, r d, r a, s)
       | n -> with_pc (fun k -> M.Branch (c, r d, r a, k)) n)
  | _ ->
      match name, operands with
      | "lui", [ d; v ] ->
          (match operand v with
           | Num n -> M.Instr (M.Lui (r d, int_of n land 0xffff))
           | a -> with_imm (fun k -> M.Lui (r d, k)) a)
      | ("ldw" | "ldb" | "stw" | "stb"), [ d; m ] ->
          let a, off = mem_operand m in
          let s = if name.[2] = 'w' then M.W else M.B in
          with_imm (fun k ->
            if name.[0] = 'l' then M.Load (s, r d, a, k)
            else M.Store (s, r d, a, k)) off
      | "jal", [ d; t ] -> with_pc (fun k -> M.Jal (r d, k)) (operand t)
      | "jalr", [ d; m ] ->
          let a, off = mem_operand m in
          with_imm (fun k -> M.Jalr (r d, a, k)) off
      | "sys", [ n ] -> with_imm (fun k -> M.Sys k) (operand n)
      (* the pseudo-instructions (la of a number is li's) *)
      | ("li" | "la"), [ d; v ] ->
          (match operand v with
           | Num n -> M.Li (r d, n)
           | Sym s -> M.La (r d, s))
      | "mov", [ d; a ] -> M.Mov (r d, r a)
      | "call", [ t ] ->
          (match operand t with
           | Sym s -> M.Call s
           | n -> with_pc (fun k -> M.Jal (M.lr, k)) n)
      | "j", [ t ] ->
          (match operand t with
           | Sym s -> M.Jump s
           | n -> with_pc (fun k -> M.Jal (0, k)) n)
      | "ret", [] -> Ret
      | "nop", [] -> M.Instr (M.Alui (M.Add, 0, 0, 0))
      | _ -> machine_instr name operands

(* ----------------------------------------------------------------*)
(* parsing directives *)
(* ----------------------------------------------------------------*)

(* a string's escapes undone, the inverse of TinyLibMachine.quoted():
 * backslash and n, t or 0, or the character after it as itself
 *
 *     unescape {|a\tb\n\0|}     "a", a tab, "b", a newline, a 0 byte
 *     unescape {|say \"hi\"|}   {|say "hi"|}
 *     unescape {|a\\b \q|}      {|a\b q|}  *)
let unescape (s : string) : string =
  let b = Buffer.create (String.length s) in
  let rec go i =
    if i < String.length s then
      if s.[i] = '\\' && i + 1 < String.length s then
        (Buffer.add_char b
           (match s.[i + 1] with
            | 'n' -> '\n' | 't' -> '\t' | '0' -> '\000' | c -> c);
         go (i + 2))
      else (Buffer.add_char b s.[i]; go (i + 1)) in
  go 0; Buffer.contents b

(* .space's and .align's number of bytes (not int_of_string, whose
 * Failure would say neither the file nor the line) *)
let count (s : string) : int =
  match number (String.trim s) with
  | Some n -> int_of n
  | None -> M.error ("not a number: " ^ String.trim s)

let directive (d : string) (operands : string) : M.line list =
  match d with
  | ".word" ->
      List.map (fun a ->
        match operand a with
        | Num n -> M.Word n
        | Sym s -> M.Word_sym s)
        (String.split_on_char ',' operands)
  | ".byte" ->
      [ M.Bytes (List.map (fun a ->
          match operand a with
          | Num n -> Int32.to_int n land 0xff
          | Sym _ -> M.error ".byte takes numbers")
          (String.split_on_char ',' operands)) ]
  | ".ascii" | ".asciz" ->
      let a = String.trim operands in
      if String.length a < 2 || a.[0] <> '"' || a.[String.length a - 1] <> '"'
      then M.error ("not a string: " ^ a);
      let s = unescape (String.sub a 1 (String.length a - 2)) in
      [ M.Ascii (if d = ".asciz" then s ^ "\000" else s) ]
  | ".space" -> [ M.Space (count operands) ]
  | ".align" -> [ M.Align (count operands) ]
  | ".piece" -> [ M.Piece ]
  | ".text" -> [ M.SectionCode ]
  | ".data" -> [ M.SectionData ]
  | _ -> M.error ("unknown directive " ^ d)

(* ----------------------------------------------------------------*)
(* parsing entry point *)
(* ----------------------------------------------------------------*)

(* a line: labels, then an instruction or a directive; ';' starts a comment *)
let parse (text : string) : M.line list =
  let text = match String.index_opt text ';' with
    | Some i when not (String.contains (String.sub text 0 i) '"') ->
        String.sub text 0 i
    | _ -> text in
  let rec go s acc =
    let s = String.trim s in
    match String.index_opt s ':' with
    | Some i when not (String.contains (String.sub s 0 i) ' ')
                  && not (String.contains (String.sub s 0 i) '"') ->
        go (String.sub s (i + 1) (String.length s - i - 1))
          (M.Label (String.sub s 0 i) :: acc)
    | _ when s = "" -> List.rev acc
    | _ ->
        let first c =
          match String.index_opt s c with
          | Some i -> i
          | None -> String.length s in
        let i = min (first ' ') (first '\t') in
        let name = String.sub s 0 i
        and rest = String.sub s i (String.length s - i) in
        let operands =
          List.map String.trim
            (if String.trim rest = "" then []
             else String.split_on_char ',' rest) in
        List.rev acc
        @ (if name.[0] = '.' then directive name rest
           else [ instruction name operands ]) in
  go text []

(*****************************************************************************)
(* The pipeline: read, assemble, write *)
(*****************************************************************************)

(* an error at a file's line *)
let at (file : string) (n : int) (e : string) : 'a =
  M.error (file ^ ":" ^ string_of_int n ^ ": " ^ e)

(* See TinyAssembler.mli *)
type program = (M.line * int) list

(* A file's text parsed (parse(), above), line by line: each line of
 * text gives its lines, each with the line's number from 1 *)
let read (chan : Chan.i) : program =
  In_channel.input_all chan.ic
  |> String.split_on_char '\n'
  |> List.mapi (fun i text ->
    try List.map (fun l -> (l, i + 1)) (parse text)
    with M.Error e -> at (Chan.origin chan) (i + 1) e)
  |> List.concat

(* The assembling itself is not here but in a library: an assembler's
 * main code, a line turned into its words, is
 * TinyLibMachine.assemble_line(), and the object is
 * TinyLibMachine.assemble(), which takes each line through it. tiny-cc
 * and tiny-ml call assemble() too, on the lines they make, with no text
 * between (the twist in TinyAssembler.mli); tiny-as is only the one
 * that reads text. It assembles each line first so that an error is
 * said with its file and line; assemble() then finds them assembled,
 * as Chunks it leaves as they are, and adds the Align 4. *)
let assemble (file : Fpath.t) (prog : program) : M.obj =
  prog
  |> List.map (fun (l, n) ->
       try M.assemble_line l with M.Error e -> at (Fpath.to_string file) n e)
  |> M.assemble

(* the object written, marshalled (TinyLibExecutable.Object.encode()) *)
let write (chan : Chan.o) (items : M.obj) : unit =
  Out_channel.output_string chan.oc (E.Object.encode [] items)

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  (* the pipeline: a path, its channel, the program, the object, the
   * object's channel *)
  let assemble_to (f : Fpath.t) (out : Fpath.t) : Exit.t =
    let prog = TSys.with_open_in caps read f in
    let obj = assemble f prog in
    TSys.with_open_out caps (fun ch -> write ch obj) out;
    Exit.OK in
  (* -S: the lines read, printed *)
  let listing (f : Fpath.t) : Exit.t =
    TSys.with_open_in caps read f
    |> List.iter (fun (l, _) -> TSys.print caps (M.print_line l));
    Exit.OK in
  (* x.s's object: x.o, here *)
  let default f = Fpath.set_ext ".o" (Fpath.base f) in
  let assembly f = Filename.check_suffix f ".s" in
  try
    match List.tl (Array.to_list argv) with
    | ("-h" | "--help") :: _ -> TSys.print caps help; Exit.OK
    | [ "-o"; out; f ] when assembly f -> assemble_to (Fpath.v f) (Fpath.v out)
    | [ f ] when assembly f -> assemble_to (Fpath.v f) (default (Fpath.v f))
    | [ "-S"; f ] when assembly f -> listing (Fpath.v f)
    | _ -> TSys.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
  (* (said after the program's name by TSys.main) *)
  with M.Error e -> Exit.Err e

let () = TSys.main "tiny-as" main
