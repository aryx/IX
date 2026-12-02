(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* Plan 9's assembly language, for arm and arm64. These are the
 * instructions that mini-asm reads and writes, unencoded, into an object
 * file, and that mini-ld lays out and encodes.
 *
 *     TEXT  strchr(SB), $8           a function, and the size of its frame
 *     MOVW  c+4(FP), R6              an argument: FP is the caller's frame
 *     MOVW  $table(SB), R1           an address: SB is the static base
 *     MOVW.EQ R1, R2                 a condition, as a suffix (arm)
 *     BNE   2(PC)                    a branch, counted in instructions
 *     DATA  msg+0(SB)/8, $"Hello, w" initialized data
 *     GLOBL msg(SB), $14             the size of msg
 *
 * {b Why the assembler only parses, and the linker encodes.} This is
 * Plan 9's design (the toolchain of Thompson and Pike). xix follows it,
 * and ix keeps it because it is the smallest:
 *
 * - {b No relocations.} The linker encodes after it has laid out the
 *   whole program, so every address is known when a word is made.
 *   Objects carry no relocation records, and the linker has no
 *   relocation machinery, which is most of a Unix linker's complexity.
 * - {b One encoder per machine.} The C compiler writes these same
 *   instruction lists into an object, as 5c does, without printing
 *   assembly. The encoder is written once, in the linker, and both
 *   paths share it, instead of having one in the assembler and another
 *   in the compiler.
 * - {b Decisions are made once, with everything known.} They are which
 *   form a branch takes, where the literal pools go, how a large
 *   constant is built (an immediate where the machine has a form that
 *   holds it, else a load from a literal pool, on arm and on arm64), and
 *   what a function's prologue is. With the encoding in the assembler,
 *   each would need a guess now and a fixup later.
 * - {b The machine is in one place.} This module and the parser are the
 *   same for both targets except for a table of register names. Which
 *   instructions exist, with which operands, is decided by the linker's
 *   module for each machine (linker/Arm, linker/Arm64). That is where
 *   having two targets forces the code to say what is general.
 *
 * The costs do not matter here. An object is not machine code, so it
 * can only be listed, not disassembled. And the linker redoes the
 * encoding at each link, which is why Go moved it back into its compiler
 * and assembler in Go 1.3 (2014), for Google's large programs.
 *
 * evolution:
 * This toolchain has had three lives. Thompson wrote it for Plan 9 (his
 * paper of 1990 takes the MIPS and the 68020 as its examples), and
 * machines were added to it one after another. Go started from those
 * sources: its first releases had Plan 9's 6a, 6c and 6l in them, with
 * the Go compiler beside them writing the same objects, and Go's
 * assembler still uses this language, pseudo-registers and all. Its
 * linker gave the encoding back to the compiler in Go 1.3 (see the
 * paragraph above). And 9front keeps the original, with a 7 for arm64,
 * where Plan 9's 7 was the Alpha.
 *
 * {b One instruction type serves both machines} (xix has a typed tree
 * per machine). An instruction has an opcode, its dot suffixes, and
 * operands from one set. The linker's classifier rejects what a machine
 * cannot encode.
 *
 * Where it stands: this file is the contract between four programs.
 * Parser_asm makes these items from a .s file, and mini-cc and mini-ml
 * make them from C and ML. mini-ar keeps objects in a library. Link
 * reads them into Program's instructions, which are these items plus
 * what linking adds (an address, a branch's target). The object file is
 * the value marshalled with a version number in front, so a program
 * built with another day's types says so and does not crash.
 *
 * terminology:
 * The four pseudo-registers. SB, FP, SP and PC in an operand are not
 * registers of the machine but four ways of naming a place, which the
 * linker turns into a real register and an offset once it knows the
 * layout:
 * - name(SB), the static base, is a global, by its name;
 * - name+4(FP), the frame pointer, is an argument, counted from the
 *   caller's side of the frame, and the name is only a comment;
 * - name-4(SP) is a local, counted from the top of the frame;
 * - 2(PC) is an instruction, counted from this one.
 * So a function can be written without knowing the size of its own
 * frame, which is on its TEXT line, and nothing changes in its body when
 * that size does. (On arm the real SB is R12, set once to the start of
 * the data, and SP is R13.)
 *
 * terminology:
 * TEXT, DATA and GLOBL stand for the three segments, whose names are
 * kept from the a.out of the first Unix (Exe.mli draws them). The text
 * is the code, read-only and shared. The data is what has an initial
 * value in the file. The bss, which a GLOBL with no DATA makes, is only
 * a size, zeroed when the program starts.
 *
 * others:
 * The operands go from left to right, with the destination last, on
 * every machine: MOVW $1, R0 puts 1 in R0. That is the order of the
 * PDP-11's assembler and of AT&T's syntax for the 386; ARM's own
 * manuals, and Intel's, put the destination first (mov r0, #1). The
 * opcodes are Plan 9's too, and they are the same on all its machines
 * where they can be (MOVW is a load, a store or a move depending on its
 * operands, where ARM has ldr, str and mov). This is what lets one
 * compiler's back end be ported by changing little.
 *
 * References: Ken Thompson, "Plan 9 C Compilers" (Summer 1990 UKUUG
 * Conference, London), the design paper of this split, where the loader
 * "combines the roles of second half of the assembler, global
 * optimizer, and loader", with the MIPS and the 68020 as examples;
 * Rob Pike, "A Manual for the Plan 9 assembler", for the syntax, the
 * pseudo-registers FP and SB, and the remark that the assemblers "are
 * really just variations of a single program", which one instruction
 * type makes literal; Russ Cox, "Go 1.3 Linker Overhaul" (2013), for
 * the move back, where the compiler and the assembler do the encoding
 * once per package because linking large programs redid it. *)

(* (No Asm.mli: the module is its types, and what goes with them.) *)

type arch = Arm | Arm64

(* a global name; [static] for name<>(SB), local to its file *)
type name = { sym : string; static : bool }

(* what a memory reference is relative to *)
type base = R of int | SB | FP | SP | PC

(* << >> -> @> *)
type shift_kind = Lsl | Lsr | Asr | Ror
(* old: an int, 0 to 3, the one the machines encode, indexing a table
 * of the arrows to print *)

(* a shift's count: a constant, or a register's *)
type shift_by = By_imm of int | By_reg of int
type shift = { reg : int; kind : shift_kind; by : shift_by }

type mem = {
  base : base;
  name : name option;        (* sym+off(SB) (and BL f(SB) is a call), or a
                                comment in name+off(FP) *)
  off : int64;
  index : shift option;      (* (R1)(R2), R2<<2(R1) *)
}

type operand =
  | Reg of int               (* R3; on arm64 31 is ZR or RSP, by context *)
  | FReg of int              (* F3 *)
  | Special of string        (* CPSR, FPCR, ...: registers without a number *)
  | Spr of int64             (* SPR(0x182000): a system register of arm64's, by its bits in MRS and MSR *)
  | Imm of int64             (* $42 *)
  | Fimm of float            (* $1.5 *)
  | Str of string            (* $"text" *)
  | Mem of mem               (* 8(R1), x+4(SB), c+4(FP), s-4(SP) *)
  | Addr of mem              (* $x(SB), $s-4(SP): the address itself *)
  | Shifted of shift         (* R1<<2 *)
  | Regs of int list         (* [R0-R3] *)
  | Pair of int * int        (* (R1, R2) *)
  | Target of int            (* a branch: an index into the object's items *)

type instr = { op : string; suffixes : string list; args : operand list }

type item =
  | Text of name * int * int64          (* flag, frame size *)
  | Globl of name * int * int64         (* flag, size *)
  | Data of name * int64 * int * operand (* offset, width, value *)
  | Ins of instr

(* the history (5a's AHISTORY): where each file starts, a global line
 * (an item's line, counted over the preprocessed text), and where it
 * ends (None), a #include's inside its includer's; what the linker's
 * symbol table names an instruction's file and line by *)
(* and acid's declarations of the file's types, each once (mini-cc -g:
 * Acid's; mini-ld -g puts them in the program); and the compile's flags
 * a reader of the source needs, mini-cc's -I (each a project path) and
 * -D, as flags: mini-ld -map's manifest says them, mini-analyze's C
 * front end reads the file so *)
type obj = { arch : arch; file : Fpath.t; items : (item * int) array (* and its line *);
             history : (string option * int) list; acid : string list;
             flags : string list }

(* the conditions both machines test, as 5a and 7a name them (CS and
 * CC are HS and LO); shared by the assembler, the linkers and the
 * compiler *)
(* old: strings in each, and in each linker a table inverting them *)
type cond = EQ | NE | HS | LO | MI | PL | VS | VC | HI | LS | GE | LT | GT | LE

(* the opposite condition *)
let invert = function
  | EQ -> NE | NE -> EQ | HS -> LO | LO -> HS | MI -> PL | PL -> MI | VS -> VC | VC -> VS
  | HI -> LS | LS -> HI | GE -> LT | LT -> GE | GT -> LE | LE -> GT

(* the code both machines give it (arm's always is 14) *)
let cond_bits = function
  | EQ -> 0 | NE -> 1 | HS -> 2 | LO -> 3 | MI -> 4 | PL -> 5 | VS -> 6 | VC -> 7
  | HI -> 8 | LS -> 9 | GE -> 10 | LT -> 11 | GT -> 12 | LE -> 13

let string_of_cond = function
  | EQ -> "EQ" | NE -> "NE" | HS -> "HS" | LO -> "LO" | MI -> "MI" | PL -> "PL" | VS -> "VS" | VC -> "VC"
  | HI -> "HI" | LS -> "LS" | GE -> "GE" | LT -> "LT" | GT -> "GT" | LE -> "LE"

let cond_of_string =
  let all = List.map (fun c -> string_of_cond c, c) [ EQ; NE; HS; LO; MI; PL; VS; VC; HI; LS; GE; LT; GT; LE ] in
  function "CS" -> Some HS | "CC" -> Some LO | s -> List.assoc_opt s all

(* the objects: marshalled, with a version, as xix's; 4: a shift's
 * count By_imm or By_reg, not a polymorphic variant;
 * 5: an operand may be a system register (Spr); 6: the version and the
 * source first, a value of their own (source) *)
let version = 6

(* an object as version 6 has it: its version and its source, a first
 * value, which mini-ml -start reads alone (Marshal_.first: the unit a
 * program starts), then [obj] but its history, which follows it in the
 * file as a value of its own (2026-10-29), so that an object made
 * before is read (with no history): the tools and the objects of a
 * checkout's _mk change at different times (an object of C is not made
 * again when mini-cc is). Version 5, the version and the object one
 * value, its source a field, is read too (stored5).
 * old (5): an older linker read a newer object, the bytes after its
 * first value not looked at; not version 6's *)
type stored = { s_arch : arch; s_items : (item * int) array }

(* No_sharing: an object's bytes its value's alone, not which of its
 * parts are one block in memory, which depends on the compiler that
 * built the tool (mini-cc by OCaml and by mini-ml: the same code, 5 of
 * libc's objects not the same bytes, plan_self_hosting.md), for 5% more *)
let stored (o : obj) = { s_arch = o.arch; s_items = o.items }
(* (the declarations a third value, after the history, which is then
 * written even if empty: the same way, an object without them read; the
 * compile's flags a fourth, the declarations then written too) *)
let history_bytes (o : obj) =
  if o.history = [] && o.acid = [] && o.flags = [] then ""
  else
    Marshal_.to_string o.history [ Marshal.No_sharing ]
    ^ (if o.acid = [] && o.flags = [] then "" else Marshal_.to_string o.acid [ Marshal.No_sharing ])
    ^ (if o.flags = [] then "" else Marshal_.to_string o.flags [ Marshal.No_sharing ])

(* the value at [pos], then the history and the declarations if there
 * are bytes after it *)
let with_history (b : string) pos (file : Fpath.t) (st : stored) : obj =
  let next = pos + Marshal.total_size (Bytes.unsafe_of_string b) pos in
  let history = if next < String.length b then (Marshal.from_string b next : (string option * int) list) else [] in
  let next = if next < String.length b then next + Marshal.total_size (Bytes.unsafe_of_string b) next else next in
  let acid = if next < String.length b then (Marshal.from_string b next : string list) else [] in
  let next = if next < String.length b then next + Marshal.total_size (Bytes.unsafe_of_string b) next else next in
  let flags = if next < String.length b then (Marshal.from_string b next : string list) else [] in
  { arch = st.s_arch; file; items = st.s_items; history; acid; flags }

(* [in_project caps project file]: an object's source by its path in the
 * project, from its top (the compilers' -project, from here: mkconfig's
 * $TOP), so that the object says its source wherever it was compiled
 * and the tree is (mini-ld -map's manifest reads it; make self compares
 * the card's objects with the host's); as given when no project is said.
 * A file outside the project (a build's lexer outside the tree) by its
 * absolute path. *)
let in_project (caps : < Cap.readdir; Cap.cwd; .. >)
    (project : string) (file : Fpath.t) : Fpath.t =
  if project = "" then file
  else
    let cwd = FS.getcwd caps () in
    let absolute (p : string) : string =
      FS.cleanname (if Filename.is_relative p then Filename.concat cwd p else p) in
    let top = absolute project ^ "/" and f = absolute (Fpath.to_string file) in
    let n = String.length top in
    if String.length f > n && String.sub f 0 n = top then Fpath.v (String.sub f n (String.length f - n))
    else Fpath.v f

(* the files through the capabilities
 * old: Marshal.to_string (version, o) [] *)
let save caps file (o : obj) =
  FS.write caps file
    (Marshal_.to_string (version, o.file) [ Marshal.No_sharing ]
     ^ Marshal_.to_string (stored o) [ Marshal.No_sharing ] ^ history_bytes o)

(* (a file that is not one, its header's magic number and size checked
 * first: Marshal.from_string's own errors are Invalid_argument, read as
 * a bug of the linker, docs/plans/bugs/ix.md) *)
let marshalled (b : string) : bool =
  String.length b >= Marshal.header_size
  && (match Marshal.total_size (Bytes.unsafe_of_string b) 0 with
      | n -> n <= String.length b
      | exception Failure _ -> false)

(* an object from its file's bytes ([name]: the file's, for the errors).
 * A library's member is those bytes too (Link), so that mini-ar puts
 * an object in a library as it is.
 * old: a member the object without the version (to_bytes, of_bytes):
 * mini-ar u wrote each object as a value again to take the version
 * out, 40% of its instructions on lib_core.a, 3.9 s on mini-9pi *)
(* an object of version 5, its source a field of the first value: one
 * made before is read (its source with the whole value) *)
type stored5 = { s5_arch : arch; s5_file : Fpath.t; s5_items : (item * int) array }

(* the first value: the version, and the source (6), or the object (5) *)
let first name (b : string) : int * Obj.t =
  if not (marshalled b) then failwith (name ^ ": not an object");
  let v, (x : Obj.t) = Marshal.from_string b 0 in
  if v <> version && v <> 5 then failwith (name ^ ": an object of another version (to make again: remove it)");
  (v, x)

let of_saved name (b : string) : obj =
  match first name b with
  | 5, x ->
      let st : stored5 = Obj.obj x in
      with_history b 0 st.s5_file { s_arch = st.s5_arch; s_items = st.s5_items }
  | _, x ->
      let pos = Marshal.total_size (Bytes.unsafe_of_string b) 0 in
      if not (pos + Marshal.header_size <= String.length b) then failwith (name ^ ": not an object");
      with_history b pos (Obj.obj x : Fpath.t) (Marshal.from_string b pos : stored)

let load caps file : obj = of_saved (Fpath.to_string file) (FS.read caps file)

(* the object's source, from its first value alone (version 6) *)
let source caps file : Fpath.t =
  let name = Fpath.to_string file in
  match Marshal_.first caps name with
  | exception (End_of_file | Failure _) -> failwith (name ^ ": not an object")
  | b -> (
      match first name b with
      | 5, x -> (Obj.obj x : stored5).s5_file
      | _, x -> (Obj.obj x : Fpath.t))

(* (an item as text, the linker's messages and listing: Show_asm) *)
