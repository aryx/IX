(*s: tiny/TinyAssembler.ml *)
(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * See TinyAssembler.mli
 *)
module M = TinyLibMachine
module E = TinyLibExecutable
module TSys = TinyLibSystem
open Common

(*s: type [[TinyAssembler.caps]] *)
(* What tiny-as asks for: it reads its file and writes its object. *)
type caps = < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr >
(*e: type [[TinyAssembler.caps]] *)

(*s: constant [[TinyAssembler.usage]] *)
let usage = "usage: tiny-as [-o file.o | -S] file.s"
(*e: constant [[TinyAssembler.usage]] *)
(*s: constant [[TinyAssembler.help]] *)
(* What -h prints: what tiny-as does, and examples *)
let help = usage ^ {|

tiny-as assembles tiny-machine's assembly into an object for tiny-lk,
file.o by default. It reads TinyLibMachine's instructions, li, la, call,
ret..., the machine's csrr, csrw, eret, csrrw, amoswap and wfi, and the
directives .word .byte .ascii .asciz .space .align .text .data.

In tiny/tests/TinyCPU_tests/, for example:
  tiny-as hello.s                          hello.o: its words, its labels, the
                                           places a label's address goes
  tiny-lk -o hello hello.o && tiny-cpu hello            Hello, world
An error names the file and the line: hello.s:3: not a register: r16
  tiny-as -S hello.s                       prints the lines as parsed (the
                                           compilers' -S text); they assemble
                                           to the same object
|}
(*e: constant [[TinyAssembler.help]] *)

(*****************************************************************************)
(* Lexing *)
(*****************************************************************************)

(*s: type [[TinyAssembler.token]] *)
(* A line is cut into tokens first, so that what follows matches their
 * shapes, as a parser does, instead of searching the text for a ':', a
 * '(' or a ';' and trimming what is between. A word is a name, a
 * number, a register or a directive. *)
type token =
  | Word of string
  | Str of string     (* "...", its escapes undone *)
  | Chr of char       (* 'c' *)
  | Comma | Colon | Lparen | Rparen
(*e: type [[TinyAssembler.token]] *)

(*s: function [[TinyAssembler.unescape]] *)
(* Undoes a string's escapes, the inverse of TinyLibMachine.quoted(): a
 * backslash and n, t or 0 stand for a newline, a tab or a 0 byte; a
 * backslash and another character, for that character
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
(*e: function [[TinyAssembler.unescape]] *)

(*s: function [[TinyAssembler.word_char]] *)
let word_char (c : char) : bool =
  ('a' <= c && c <= 'z') || ('A' <= c && c <= 'Z') || ('0' <= c && c <= '9')
  || c = '_' || c = '.' || c = '-'
(*e: function [[TinyAssembler.word_char]] *)

(*s: function [[TinyAssembler.mark]] *)
(* Is there one of syncweb's marks at i? They tie a source to its
 * chunks in the literate book, and are C comments in assembly too:
 * a line such as /*s: function [[_start]] */ or /*e: ... */. *)
let mark (s : string) (i : int) : bool =
  i + 3 < String.length s && s.[i] = '/' && s.[i + 1] = '*'
  && (s.[i + 2] = 's' || s.[i + 2] = 'e' || s.[i + 2] = 'x')
  && s.[i + 3] = ':'
(*e: function [[TinyAssembler.mark]] *)

(*s: function [[TinyAssembler.tokens]] *)
(* Returns a line's tokens, up to a ';' (a comment) outside a string;
 * none for a line that is a mark. *)
let tokens (s : string) : token list =
  let n = String.length s in
  (* where the word starting at i ends; where the string's closing quote
   * is *)
  let rec word_end i =
    if i < n && word_char s.[i] then word_end (i + 1) else i in
  let rec quote_end i =
    if i >= n then M.error "a string without its closing quote"
    else if s.[i] = '\\' then quote_end (i + 2)
    else if s.[i] = '"' then i
    else quote_end (i + 1) in
  let rec go i acc =
    if i >= n then List.rev acc
    else
      match s.[i] with
      | ' ' | '\t' | '\r' -> go (i + 1) acc
      | ';' -> List.rev acc
      | '/' when acc = [] && mark s i -> []
      | ',' -> go (i + 1) (Comma :: acc)
      | ':' -> go (i + 1) (Colon :: acc)
      | '(' -> go (i + 1) (Lparen :: acc)
      | ')' -> go (i + 1) (Rparen :: acc)
      | '\'' when i + 2 < n && s.[i + 2] = '\'' ->
          go (i + 3) (Chr s.[i + 1] :: acc)
      | '"' ->
          let j = quote_end (i + 1) in
          go (j + 1) (Str (unescape (String.sub s (i + 1) (j - i - 1))) :: acc)
      | c when word_char c ->
          let j = word_end i in
          go j (Word (String.sub s i (j - i)) :: acc)
      | c -> M.error ("unexpected character: " ^ String.make 1 c)
  in
  go 0 []
(*e: function [[TinyAssembler.tokens]] *)

(*****************************************************************************)
(* Parsing *)
(*****************************************************************************)

(*s: function [[TinyAssembler.args]] *)
(* splits an instruction's or a directive's tokens into its operands *)
let args (ts : token list) : token list list = List_.split_on Comma ts
(*e: function [[TinyAssembler.args]] *)

(* ----------------------------------------------------------------*)
(* parsing integers *)
(* ----------------------------------------------------------------*)

(*s: function [[TinyAssembler.number]] *)
(* A number is a 32-bit word, an int32 (Int32): tiny-ml's ints have 31
 * bits, and a word of tiny-ml's code (a tagged max_int, 2147483647) or
 * of its strings' bytes needs the 32nd. Int32 has no of_string, so
 * number() reads it as an int64 (in decimal, or after 0x, 0o or 0b, as
 * OCaml writes them) and drops its bits past 32. *)
let number (s : string) : int32 option =
  Option.map Int64.to_int32 (Int64.of_string_opt s)
(*e: function [[TinyAssembler.number]] *)

(*s: function [[TinyAssembler.int_of]] *)
(* Returns a number as an int if it fits in 31 bits, that is when its
 * two top bits are the same (-1 or 0 once shifted). *)
let int_of (n : int32) : int =
  let top = Int32.to_int (Int32.shift_right n 30) in
  if top = 0 || top = -1 then Int32.to_int n
  else M.error "number out of range"
(*e: function [[TinyAssembler.int_of]] *)

(* ----------------------------------------------------------------*)
(* parsing operands *)
(* ----------------------------------------------------------------*)

(*s: type [[TinyAssembler.operand]] *)
(* an operand: a number (a character too, 'c'), or a label *)
type operand = Num of int32 | Sym of M.sym
(*e: type [[TinyAssembler.operand]] *)

(*s: function [[TinyAssembler.operand]] *)
(* (a word that starts like a number must be one: 99999999999999999999,
 * past 64 bits, is not a label) *)
let operand (a : token list) : operand =
  match a with
  | [ Chr c ] -> Num (Int32.of_int (Char.code c))
  | [ Word w ] ->
      (match number w with
       | Some n -> Num n
       | None when w.[0] = '-' || (w.[0] >= '0' && w.[0] <= '9') ->
           M.error ("not a number: " ^ w)
       | None -> Sym w)
  | _ -> M.error "not a number or a label"
(*e: function [[TinyAssembler.operand]] *)

(*s: function [[TinyAssembler.target_of]] *)
let target_of (a : operand) : M.target =
  match a with
  | Num n -> M.Address (int_of n)
  | Sym s -> M.Name s
(*e: function [[TinyAssembler.target_of]] *)

(*s: function [[TinyAssembler.reg]] *)
let reg (a : token list) : M.reg =
  match a with
  | [ Word "zero" ] -> 0 | [ Word "sp" ] -> M.sp | [ Word "lr" ] -> M.lr
  | [ Word [%s "r" ^ (n : int)] ] when n >= 0 && n < 16 -> n
  | [ Word w ] -> M.error ("not a register: " ^ w)
  | _ -> M.error "not a register"
(*e: function [[TinyAssembler.reg]] *)

(*s: function [[TinyAssembler.mem]] *)
(* off(ra) or (ra) *)
let mem (a : token list) : M.reg * operand =
  match a with
  | [ Lparen; r; Rparen ] -> reg [ r ], Num Int32.zero
  | [ off; Lparen; r; Rparen ] -> reg [ r ], operand [ off ]
  | _ -> M.error "not a memory operand: off(rN) or (rN)"
(*e: function [[TinyAssembler.mem]] *)

(* ----------------------------------------------------------------*)
(* parsing instructions *)
(* ----------------------------------------------------------------*)

(*s: function [[TinyAssembler.machine_instr]] *)
(* the machine's own instructions, which name their register of
 * control *)
let machine_instr (name : string) (operands : token list list) : M.line =
  let csr a =
    let names = List.mapi (fun k n -> n, k) (Array.to_list M.csr_names) in
    match a with
    | [ Word w ] ->
        (match List.assoc_opt w names with
         | Some k -> k
         | None -> M.error ("not a register of control: " ^ w))
    | _ -> M.error "not a register of control" in
  let r = reg in
  match name, operands with
  | "csrr", [ d; c ] -> M.Machine (M.Csrr (r d, csr c))
  | "csrw", [ c; a ] -> M.Machine (M.Csrw (csr c, r a))
  | "eret", [] -> M.Machine M.Eret
  | "wfi", [] -> M.Machine M.Wfi
  | "csrrw", [ d; c; a ] -> M.Machine (M.Csrrw (r d, csr c, r a))
  | "amoswap", [ d; a; [ Lparen; b; Rparen ] ] ->
      M.Machine (M.Amoswap (r d, r a, r [ b ]))
  | "amoswap", _ -> M.error "amoswap's address: (rN)"
  | _ -> M.error ("bad instruction or operands: " ^ name)
(*e: function [[TinyAssembler.machine_instr]] *)

(*s: type [[TinyAssembler.named]] *)
(* the instructions named by a table: the ALU's, their immediate forms,
 * the branches *)
type named = Op of M.alu | Imm of M.alu | Test of M.cmp
(*e: type [[TinyAssembler.named]] *)

(*s: table [[TinyAssembler.named]] *)
let named = Hashtbl.create 64
let () =
  M.alus |> Array.iter (fun op ->
    Hashtbl.replace named M.alu_names.(M.index M.alus op) (Op op);
    if M.has_imm op then Hashtbl.replace named (M.imm_name op) (Imm op));
  M.cmps |> Array.iter (fun c ->
    Hashtbl.replace named M.cmp_names.(M.index M.cmps c) (Test c))
(*e: table [[TinyAssembler.named]] *)

(*s: function [[TinyAssembler.with_imm]] *)
(* An instruction whose immediate is a, an absolute value: a number goes
 * in the instruction; a label leaves 0 there for the link to fill. *)
let with_imm (f : int -> M.instr) (a : operand) : M.line =
  match a with
  | Num n -> M.Instr (f (int_of n))
  | Sym s -> M.Instr_at (f 0, M.Abs, M.Name s)
(*e: function [[TinyAssembler.with_imm]] *)

(*s: function [[TinyAssembler.with_pc]] *)
(* A jump or a branch to a: its offset is left 0, for the link to fill
 * with the number of words to a. *)
let with_pc (f : int -> M.instr) (a : operand) : M.line =
  M.Instr_at (f 0, M.Pc, target_of a)
(*e: function [[TinyAssembler.with_pc]] *)


(*s: function [[TinyAssembler.instruction]] *)
let instruction (name : string) (operands : token list list) : M.line =
  let r = reg in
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
          let a, off = mem m in
          let s = if name.[2] = 'w' then M.W else M.B in
          with_imm (fun k ->
            if name.[0] = 'l' then M.Load (s, r d, a, k)
            else M.Store (s, r d, a, k)) off
      | "jal", [ d; t ] -> with_pc (fun k -> M.Jal (r d, k)) (operand t)
      | "jalr", [ d; m ] ->
          let a, off = mem m in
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
(*e: function [[TinyAssembler.instruction]] *)

(* ----------------------------------------------------------------*)
(* parsing directives *)
(* ----------------------------------------------------------------*)

(*s: function [[TinyAssembler.count]] *)
(* .space's and .align's number of bytes (not int_of_string, whose
 * Failure would say neither the file nor the line) *)
let count (operands : token list list) : int =
  match operands with
  | [ [ Word w ] ] ->
      (match number w with
       | Some n -> int_of n
       | None -> M.error ("not a number: " ^ w))
  | _ -> M.error "a number expected"
(*e: function [[TinyAssembler.count]] *)

(*s: function [[TinyAssembler.directive]] *)
let directive (d : string) (operands : token list list) : M.line list =
  match d, operands with
  | ".word", _ ->
      List.map (fun a ->
        match operand a with
        | Num n -> M.Word n
        | Sym s -> M.Word_sym s)
        operands
  | ".byte", _ ->
      [ M.Bytes (List.map (fun a ->
          match operand a with
          | Num n -> Int32.to_int n land 0xff
          | Sym _ -> M.error ".byte takes numbers")
          operands) ]
  | ".ascii", [ [ Str s ] ] -> [ M.Ascii s ]
  | ".asciz", [ [ Str s ] ] -> [ M.Ascii (s ^ "\000") ]
  | (".ascii" | ".asciz"), _ -> M.error (d ^ " takes a string")
  | ".space", _ -> [ M.Layout (M.Space (count operands)) ]
  | ".align", _ -> [ M.Layout (M.Align (count operands)) ]
  | ".piece", [] -> [ M.Layout M.Piece ]
  | ".text", [] -> [ M.Layout M.SectionCode ]
  | ".data", [] -> [ M.Layout M.SectionData ]
  | _ -> M.error ("unknown directive or operands: " ^ d)
(*e: function [[TinyAssembler.directive]] *)

(* ----------------------------------------------------------------*)
(* parsing entry point *)
(* ----------------------------------------------------------------*)

(*s: function [[TinyAssembler.parse_line]] *)
(* Parses a line: labels, then an instruction or a directive. *)
let parse_line (text : string) : M.line list =
  let statement = function
    | [] -> []
    | Word d :: rest when d.[0] = '.' -> directive d (args rest)
    | Word name :: rest -> [ instruction name (args rest) ]
    | _ -> M.error "syntax error" in
  let rec line labels = function
    | Word l :: Colon :: rest -> line (M.label l :: labels) rest
    | ts -> List.rev labels @ statement ts in
  line [] (tokens text)
(*e: function [[TinyAssembler.parse_line]] *)

(*****************************************************************************)
(* The pipeline: parse, assemble, write *)
(*****************************************************************************)

(*s: function [[TinyAssembler.at]] *)
(* raises an error at a file's line *)
let at (file : string) (n : int) (e : string) : 'a =
  M.error (file ^ ":" ^ string_of_int n ^ ": " ^ e)
(*e: function [[TinyAssembler.at]] *)

(*s: type [[TinyAssembler.program]] *)
(* See TinyAssembler.mli *)
type program = (M.line * int) list
(*e: type [[TinyAssembler.program]] *)

(*s: function [[TinyAssembler.parse]] *)
(* Parses a file's text line by line with parse_line(), above. Each line
 * of text gives its assembly lines, each paired with the line's number
 * from 1. *)
let parse (chan : Chan.i) : program =
  In_channel.input_all chan.ic
  |> String.split_on_char '\n'
  |> List.mapi (fun i text ->
    try List.map (fun l -> (l, i + 1)) (parse_line text)
    with M.Error e -> at (Chan.origin chan) (i + 1) e)
  |> List.concat
(*e: function [[TinyAssembler.parse]] *)

(*s: function [[TinyAssembler.assemble]] *)
(* The assembling itself is not here but in a library: an assembler's
 * main code, a line turned into its words, is
 * TinyLibExecutable.assemble_line(), and the object is
 * TinyLibExecutable.assemble(), which takes each line through it.
 * tiny-cc and tiny-ml call assemble() too, on the lines they make, with
 * no text between (the twist in TinyAssembler.mli); tiny-as is only the
 * one that reads text. It assembles each line itself so that an error
 * is said with its file and line, then makes the object of the items
 * (of_items(), which adds the Align 4). *)
let assemble (file : Fpath.t) (prog : program) : E.obj =
  prog
  |> List.map (fun (l, n) ->
       try E.assemble_line l with M.Error e -> at (Fpath.to_string file) n e)
  |> E.of_items
(*e: function [[TinyAssembler.assemble]] *)

(*s: function [[TinyAssembler.write]] *)
(* Writes the object, marshalled (TinyLibExecutable.Object.encode()). *)
let write (chan : Chan.o) (items : E.obj) : unit =
  Out_channel.output_string chan.oc (E.Object.encode [] items)
(*e: function [[TinyAssembler.write]] *)

(*****************************************************************************)
(* Entry point *)
(*****************************************************************************)

(*s: function [[TinyAssembler.main]] *)
let main (caps : < caps; .. >) (argv : string array) : Exit.t =
  (* the pipeline: a path, its channel, the program, the object, the
   * object's channel *)
  let assemble_to (f : Fpath.t) (out : Fpath.t) : Exit.t =
    let prog = TSys.with_open_in caps parse f in
    let obj = assemble f prog in
    TSys.with_open_out caps (fun ch -> write ch obj) out;
    Exit.OK in
  (* -S: prints the lines as parsed *)
  let listing (f : Fpath.t) : Exit.t =
    TSys.with_open_in caps parse f
    |> List.iter (fun (l, _) -> TSys.print caps (M.print_line l));
    Exit.OK in
  (* the object of x.s is x.o, in the current directory *)
  let default f = Fpath.set_ext ".o" (Fpath.base f) in
  let assembly f = Filename.check_suffix f ".s" in
  try
    match List.tl (Array.to_list argv) with
    | ("-h" | "--help") :: _ -> TSys.print caps help; Exit.OK
    | [ "-o"; out; f ] when assembly f -> assemble_to (Fpath.v f) (Fpath.v out)
    | [ f ] when assembly f -> assemble_to (Fpath.v f) (default (Fpath.v f))
    | [ "-S"; f ] when assembly f -> listing (Fpath.v f)
    | _ -> TSys.eprint caps (usage ^ "   (-h: how)\n"); Exit.Code 2
  (* (TinyLibSystem.main() prints it after the program's name) *)
  with M.Error e -> Exit.Err e
(*e: function [[TinyAssembler.main]] *)

(*s: toplevel [[TinyAssembler]] *)
let () = TSys.main "tiny-as" main
(*e: toplevel [[TinyAssembler]] *)
(*e: tiny/TinyAssembler.ml *)
