(*s: tiny/TinyLibMachine.mli *)
(* tiny-machine's libmach: what every program that reads or writes the
 * machine's code shares. It plays the role of Plan 9's libmach, which
 * the debuggers and nm share (principia's debuggers/libmach: decoding
 * instructions, the format of executables, the symbol tables): its
 * instructions' part; the files, the objects, the archives and the
 * symbols, are TinyLibExecutable's, and so is assembling the lines
 * into an object. This module has two parts:
 *
 *     the instructions     instr, and their words: encode, decode, and
 *                          their text and listing (tiny-cpu -l, debug)
 *     the lines            line: the assembly that the compilers make
 *                          (TinyC/Machine.ml, TinyML/Machine.ml) and
 *                          that tiny-as parses; print_line gives its
 *                          text (-S)
 *
 * TinyMachine/TinyMachineCPU.mli says what each instruction does and
 * why the machine is made so; what this file needs of it is below,
 * with the instructions. The interpreter of the CPU is not here:
 * it relies on OCaml's 32-bit loads, which make the machine fast.
 * Everything here is compiled by tiny-ml too, so that the toolchain
 * runs on tiny-kernel.
 *
 * twin:
 * m-ix has no one module for this: encoding and decoding a word are
 * done by two programs with two different types. mini-ld's Arm encodes
 * the opcodes (those of 5.out.h), and mini-5i's Arm32_isa decodes a
 * word into a variant of its own, checked against objdump. Here one
 * type serves both directions (instr, and machine_instr for the
 * machine's own), so the law of the listing (stated in TinyMachineCPU:
 * a listing reassembled gives the same words) is a test of this file.
 *)

(*****************************************************************************)
(* The instructions *)
(*****************************************************************************)

(* Every instruction is one 32-bit word (TinyMachineCPU.mli has the
 * format and each instruction):
 *
 *     31      24 23  20 19  16 15                0
 *     |  opcode  |  d   |  a   |   immediate / b |
 *
 * d is the destination, the register written (add d, a, b is d = a +
 * b); a and b are the sources. The text says the destination first, as
 * RISC manuals do (RISC-V, MIPS) and Intel's syntax for the x86, where
 * AT&T's syntax (gas's on Unix) and Plan 9's put it last. A store and
 * a branch write no register: their d is one more source, the value
 * stored (stw d, offset(a)) or the one compared (beq d, a, label).
 *
 * An immediate is a number written in the instruction itself, as 8 in
 * addi sp, sp, 8, rather than in a register; it has the low 16 bits
 * of the word, all that the opcode and two registers leave. So a
 * number or an address that needs more is the work of two
 * instructions: lui (load upper immediate) puts its high 16 bits in the
 * upper half of a register, zeroing the lower half, then ori (or
 * immediate: a bitwise or with the immediate) puts its low 16 bits in
 * that lower half. The assembly's li (load immediate: a number into a
 * register) and la (load address: a label's address into a register)
 * are that pair, Li and La in the lines below; li of a number that fits
 * 16 bits is one addi. encode reports an immediate that does not fit
 * its 16 bits (a load's offset, a branch too far).
 * alus and cmps are in the order of their opcodes. *)

(*s: type [[TinyLibMachine.reg]] *)
type reg = int
(*e: type [[TinyLibMachine.reg]] *)

(*s: types [[TinyLibMachine]] operations *)
type alu =
  | Add | Sub | Mul | Div | Rem
  | And | Or | Xor
  | Shl | Shr | Sar | Slt | Sltu
type cmp = Eq | Ne | Lt | Ge | Ltu | Geu
type size = W | B
(*e: types [[TinyLibMachine]] operations *)

(*s: type [[TinyLibMachine.instr]] *)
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
(*e: type [[TinyLibMachine.instr]] *)

val alus : alu array
val alu_names : string array
val cmps : cmp array
val cmp_names : string array

val index : 'a array -> 'a -> int
val imm_name : alu -> string

val unsigned_imm : alu -> bool
val has_imm : alu -> bool
val sext16 : int -> int

(*s: types [[TinyLibMachine]] words *)
(* The word of an instruction is an int on purpose: its opcode is under
 * 0x40, so it fits tiny-ml's 31-bit ints. The CPU decodes a word at
 * each step, and an Int32 is boxed in OCaml and is two 16-bit pieces in
 * tiny-ml. Any other 32 bits (an li's number, a .word, an illegal
 * instruction with any opcode) are an Int32, as they may not fit. *)
type instr_word = int
type word = int32
(*e: types [[TinyLibMachine]] words *)

val encode : instr -> instr_word
val decode : instr_word -> instr option

(* zero, sp, lr, or r1 to r13. zero is r0, which always reads 0 (a
 * write to it is lost): mov d, a is addi d, a, 0, and j and ret are
 * jal and jalr with zero as their d, the return address thrown away. *)
val reg_name : reg -> string

(* [text i imm]: imm, when given (a label, an address), replaces the
 * immediate or offset. It is the only printer of instr, used for
 * listings and by print_line; machine_text is the machine_instrs'. *)
val text : instr -> string option -> string

(* [listing pc i]: i's text, at the address pc, a branch's or jal's
 * target shown as an address. *)
val listing : int -> instr -> string

val sp : reg
val lr : reg
val csr_names : string array          (* by number, for csrr and csrw *)

(* An error in a program's text, reported to the user. *)
exception Error of string
val error : string -> 'a

(*s: type [[TinyLibMachine.machine_instr]] *)
(* These are run by TinyMachineDevices; the CPU's decode does not know
 * them, and decode_machine is theirs. A register of control (csr) is
 * given by its number. *)
type machine_instr =
  | Csrr of reg * int                 (* d, csr *)
  | Csrw of int * reg                 (* csr, a *)
  | Eret
  | Wfi
  | Csrrw of reg * int * reg          (* d, csr, a: both at once *)
  | Amoswap of reg * reg * reg        (* d, a, (b) *)
(*e: type [[TinyLibMachine.machine_instr]] *)

val encode_machine : machine_instr -> instr_word
(* None for a word that is not one, or that names a register of control
 * the machine does not have (beyond csr_names) *)
val decode_machine : instr_word -> machine_instr option
val machine_text : machine_instr -> string  (* their text, as text gives *)

val hex : int -> string               (* 0x1f *)


(*****************************************************************************)
(* The lines of assembly *)
(*****************************************************************************)

(*s: type [[TinyLibMachine.sym]] *)
type sym = string  (* a label's name, TinyLibExecutable.label *)
[@@deriving show]
(*e: type [[TinyLibMachine.sym]] *)

(*s: type [[TinyLibMachine.layout]] *)
(* The lines that lay out memory: the object keeps them as they are,
 * for the link, because an address is only known once every object is
 * placed. *)
type layout =
  | Label of sym                      (* an address the link chooses *)
  | Align of int                      (* the padding depends on the
                                       * final address *)
  | Space of int                      (* zeros *)
  | Piece
      (* .piece: the link leaves out what follows, up to the next piece,
       * when nothing reaches it (tiny-ml's functions and static
       * blocks) *)
  | SectionCode                       (* .text *)
  | SectionData                       (* .data *)
[@@deriving show]
(*e: type [[TinyLibMachine.layout]] *)

(*s: type [[TinyLibMachine.line]] *)
(* A line of assembly, as a compiler makes it or the assembler reads it,
 * and its text:
 *
 *     the line                               its text
 *     Layout (Label "f")                     f:
 *     Instr (Alui (Add, sp, sp, -8))         addi sp, sp, -8
 *     Instr (Load (W, 1, 1, 0))              ldw r1, 0(r1)
 *     Instr_at (Load (W, 1, 2, 0), Abs, Name "x")
 *                                            ldw r1, x(r2)
 *     La (1, "f.s1")                         la r1, f.s1
 *     Branch_to (Eq, 1, 0, "f.L3")           beq r1, zero, f.L3
 *     Call "print"                           call print
 *     Machine (Csrr (1, 0))                  csrr r1, status
 *     Word_sym "f.s1"                        .word f.s1
 *
 * Assembling a line (TinyLibExecutable.assemble_line()) gives the
 * object's item: the words of an instruction or the bytes of a datum,
 * or, for a Layout, the same layout, which the link places. *)
type line =
  (* the machine's instructions, each one word *)
  | Instr of instr
  | Instr_at of instr * place * target  (* with 0 where the link writes *)
  | Machine of machine_instr

  (* the assembly's alone: the pseudo-instructions, which stand for one
   * or two of the machine's (li of a number that fits 16 bits is one
   * addi, of a larger one lui and ori; ret is jalr zero, lr, 0)... *)
  | Li of reg * word
  | La of reg * sym                   (* a label's address *)
  | Mov of reg * reg                  (* d, a *)
  | Call of sym
  | Jump of sym                       (* j *)
  | Branch_to of cmp * reg * reg * sym
  | Ret
  (* ... and the data, which become their bytes *)
  | Bytes of int list
  | Ascii of string                   (* .ascii, or .asciz with its 0 *)
  | Word of word                      (* .word of a number *)
  | Word_sym of sym                   (* .word of a label's address *)

  (* ... and what lays out memory, kept for the link *)
  | Layout of layout
(*e: type [[TinyLibMachine.line]] *)

(*s: type [[TinyLibMachine.place]] *)
(* Where a label's address goes. The assembler cannot know it: the link
 * chooses the addresses, once it has every object. So the assembler
 * writes 0 there, and the object says the place, its kind (how the
 * address is put in the word) and its target; the link fills it. With
 * msg a label that the link puts at 0x12345678:
 *
 *     the assembly     the words, with 0s       the place, and its 0
 *     la r1, msg       lui r1, 0                Hi    0x1234, the high half
 *                      ori r1, r1, 0            Lo    0x5678, the low half
 *     call f           jal lr, 0                Pc    the words from the
 *     beq r1, zero, f  beq r1, zero, 0                next instruction to f
 *     ldw r1, x(r2)    ldw r1, 0(r2)            Abs   x, in the 16 bits of
 *                                                     the immediate
 *     .word msg        0                        Full  0x12345678, all 32
 *                                                     bits of the word
 *
 * Five kinds are enough because every immediate is the low 16 bits of
 * its word (above). *)
and place = Full | Abs | Hi | Lo | Pc
(*e: type [[TinyLibMachine.place]] *)

(*s: type [[TinyLibMachine.target]] *)
(* For a branch to an Address, the link writes the offset to it. *)
and target = Name of sym | Address of int
[@@deriving show]  (* TinyLibExecutable.show_item() prints with them *)
(*e: type [[TinyLibMachine.target]] *)

(* The line of a label, Layout (Label s), which the compilers make
 * often. *)
val label : sym -> line

(* The text of a line, with its newline; an instruction or a directive
 * comes after a tab. *)
val print_line : line -> string
(*e: tiny/TinyLibMachine.mli *)
