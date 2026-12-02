(* tiny-as: assembles tiny-machine's assembly into an object for
 * tiny-ld, one file at a time. Its usage, by examples, is in [help] in
 * TinyAssembler.ml (what tiny-as -h prints).
 *
 * terminology:
 * An assembler translates mnemonics into words but leaves open the
 * addresses it cannot know; a linker puts the objects one after the
 * other and fills them in; a loader puts the result in memory and
 * jumps to it (here tiny-cpu, tiny-machine, or tiny-kernel's exec).
 * Plan 9 calls its linker the loader (5l, 7l: l for load) and gives it
 * most of the assembler's work: its assemblers do not encode.
 *
 * Read TinyMachine/TinyMachineCPU.mli first. It has the machine, its
 * instructions (addi, lui, ori, beq, jal...) with what their names
 * stand for, the pseudo-instructions
 * that this file adds (li and la, which put a value or a label's
 * address in a register; mov, call, ret, j, nop), and a listing worked
 * out by hand. TinyLibMachine.mli has the rest:
 * - the words of the instructions, which this file makes;
 * - the lines that a text is parsed into (parse() below is the only
 *   code that reads assembly text); the compilers make the same lines;
 * - their encoding, TinyLibMachine.assemble(), which the compilers call
 *   directly.
 * So this program is only for assembly written by hand: the kernel's
 * kentry.s, the runtime's start.s, the steps, the tests.
 *
 * tiny-machine's instructions were designed to keep this assembler
 * simple: there is one format, every instruction is 4 bytes, and every
 * immediate is the low 16 bits of the word. Only the
 * pseudo-instructions are bigger: la, and li unless its number is
 * small, are two words, lui then ori. So the size of a line is known as
 * soon as it is read, from its name and whether its operand is a number
 * or a label, and never depends on a label's address. Its words are
 * made here, at once, except for what the file cannot know: where a
 * label is. That part is left as 0 in the word, and the word's chunk in
 * the object carries a reloc that says what goes there: its offset, its
 * kind of place, and its target.
 *
 *     beq   r1, zero, done        words 30100000, (0, Pc, Name "done")
 *     la    r2, table             words 20200000 17220000,
 *                                 (0, Hi, Name "table"), (4, Lo, ...)
 *     .word main                  a word 0, (0, Full, Name "main")
 *
 * The object is a list of TinyLibMachine's lines, encoded, in the
 * file's order, and marshalled (TinyLibMachine.mli says what each line
 * is; tiny-ld -debug prints them). Every label is global to the
 * program: the link has a single name space, and the compilers write
 * their labels accordingly (tiny-cc's statics carry their file's name,
 * and tiny-ml's labels carry their unit's).
 *
 * twin:
 * mini-asm (assembler/) is Plan 9's 5a and 7a (principia's
 * assemblers/5a), and the two assemblers are opposites. mini-asm
 * encodes nothing: it parses Plan 9's syntax (TEXT, GLOBL, DATA, the
 * destination last) and marshals the instructions as it read them, and
 * the linker chooses the words of each one (the plan9-is-cleaner:
 * paragraph of TinyLinker.mli compares the two roads). Here the words
 * are made at once, the way Unix assemblers do it. On most machines
 * that road has a cost. The object must tell the linker every way an
 * address can sit in an instruction, and the linker needs code for
 * each way: ELF defines more than a hundred kinds of relocation for
 * ARM alone (a branch's 24 bits, a load's 12, an address split in two
 * halves over movw and movt, and so on). Here there are five kinds,
 * Full, Abs, Hi, Lo and Pc, because every immediate is the low 16 bits
 * of its word.
 *
 * Take the two examples above. If the beq is at 0x10 and
 * done ends up at 0x40, the place is Pc, and the linker writes the
 * number of words from the next instruction, (0x40 - 0x14) / 4 = 11,
 * into the low 16 bits: the word becomes 3010000b. If table ends up at
 * 0x12345678, the la's Hi place gets 0x1234 and its Lo place 0x5678.
 * TinyLibMachine.place# has a table of all five.
 *
 * Where mini-asm reads Plan 9's syntax (TEXT, GLOBL, the destination
 * last), tiny-as reads the one of RISC manuals: a label followed by a
 * colon, the destination first, gas's .word and .align, and ';' for
 * comments.
 *
 * kept:
 * What makes it small:
 *
 * - {b Sizes are known before addresses, for free.} No instruction's
 *   size depends on where a label is (there are no short and long
 *   branches: a branch reaches 128 KB, and la reaches any address). So
 *   the assembler never waits for the link to know how big a word is,
 *   and the link never moves anything it placed. On a machine with
 *   short and long branches (the 68020, x86), a branch's size depends
 *   on how far its target is, and that distance depends on the sizes
 *   of the instructions in between. The sizes and the addresses then
 *   depend on each other, and the layout is redone until no branch
 *   grows. Szymanski studied this problem ("span-dependent
 *   instructions", in the references below) and showed that finding
 *   the smallest layout is NP-complete in general. m-ix's
 *   linker/Arm.mli (its road-not-taken: paragraph) tells how Plan 9's
 *   loaders meet it, and why a machine with one size avoids it.
 * - {b An operand tells its kind as soon as it is read.} [instruction]
 *   builds each word with a function of what its operands resolve to,
 *   given the kind of place. A number resolves at once; a label
 *   resolves to 0 and a reloc.
 * - {b The machine's own instructions} (csrr, csrw, eret, csrrw,
 *   amoswap, wfi, which TinyMachineDevices runs) are assembled for any
 *   program. On tiny-cpu, or in a program on tiny-kernel, they are
 *   illegal words, as on a real machine in user mode.
 *
 * dropped:
 * Besides Plan 9's syntax and its two machines, tiny-as drops mini-asm's
 * -data, which puts a file's bytes in the object under a name, and the
 * labels private to a file (5a's name<>). It has no .incbin "file" either
 * (gas's), so tiny-as reads only the file it assembles. A file of bytes
 * goes in as the .s that data2s writes from it (one of TinyUtilities,
 * after Plan 9's), its bytes in .byte lines under a label: TinyKernel's
 * kfontdata.s, the font, some four times the font's size. Without
 * private labels, a hand-written .s must choose names that no other
 * file uses.
 *
 * It also drops mini-asm's preprocessor, #include and #define (Plan 9's
 * assemblers have one built in), so that a hand-written .s writes its
 * numbers where it uses them. And it drops TEXT's frame size (TEXT
 * f(SB), $16), from which Plan 9's linker makes a function's frame:
 * here a function is just a label, and its frame is made by the
 * compiler's instructions.
 *
 * twist:
 * {b The compilers write no assembly text.} tiny-cc and tiny-ml make
 * TinyLibMachine's lines and hand them to TinyLibMachine.assemble(),
 * the encoder tiny-as calls too, then write the object themselves.
 * mini-ml prints its assembly as text and calls mini-asm's parser on
 * it (in its own process, no file between): a printer and a parser
 * that must agree on every instruction, and each compile's code
 * printed and parsed again. Here no compiler's output goes through a
 * parser, and tiny-as is only for assembly written by hand. This is why
 * the assembly's tree, TinyLibMachine.line#, is not defined here, as an
 * assembler's would be, but in TinyLibMachine: it is what the compilers
 * build, and tiny-as is one more program that makes it. The text is
 * still there to be read: -S prints the lines with the printer
 * tiny-as's syntax is made for, and tests/TinyAssembler_test.sh checks,
 * on every .s of tiny/ and on what the compilers write, that the
 * printed text assembles to the same object. So what -S shows is what
 * was encoded.
 *
 * context:
 * People write the .s files (tiny-cc -S and tiny-ml -S print theirs,
 * to be read). tiny-ld reads the objects, both these and the
 * compilers'. tiny-cpu and tiny-machine run the image.
 *
 * cs-history:
 * The first assemblers assembled and loaded in one step: the EDSAC's
 * initial orders (David Wheeler, 1949) read orders punched on paper
 * tape as a letter and a decimal address, and stored them in memory as
 * binary. Object files came later, with libraries and with programs too
 * big to translate again after each change: each part was translated
 * once, its addresses left open, and the parts were bound together
 * later.
 *
 * design:
 * The object is marshalled, as mini-asm's and mini-ld's are. What a
 * text format would show, tiny-ld -debug prints, using the show
 * function on lines that mini-ml derives. A magic line comes first,
 * because tiny-ml's Marshal stops the program on bytes it cannot read.
 *
 * references:
 *  - M. V. Wilkes, D. J. Wheeler and S. Gill, The Preparation of
 *    Programs for an Electronic Digital Computer (1951): the initial
 *    orders
 *  - T. G. Szymanski, "Assembling Code for Machines with Span-dependent
 *    Instructions" (CACM, 1978): the problem a fixed format avoids
 *  - J. R. Levine, Linkers and Loaders (2000)
 *)

(* What tiny-as needs: to read its file and write its object. *)
type caps = < Cap.open_in; Cap.open_out; Cap.stdout; Cap.stderr >

(* The pipeline, one function per step (main opens and closes the
 * files):
 *
 *     x.s           Fpath.t
 *       | opened    Chan.i
 *       | read      program: the parsed lines, each with its line's
 *       |           number (from parse())
 *       | assemble  TinyLibMachine.obj, the object
 *       | write     Chan.o, marshalled
 *     x.o
 *
 * With -S, the lines read are printed back by print_line, the text the
 * compilers' -S writes. TinyAssembler_test.sh checks the law:
 * assembling that text gives the same object as the original file.
 *)
 
(* [parse text] returns a line's labels, then its instruction or
 * directive (.word a, b gives one Word for each). A ; starts a comment.
 * Raises TinyLibMachine.Error. *)
val parse : string -> TinyLibMachine.line list

(* A program: the assembly parsed, its AST. Each line that parse made
 * comes with the number of the line of text it came from, from 1 (a
 * line of text gives none when blank or a comment, and several for
 * labels before an instruction), as xix's Ast_asm.lines and m-ix's
 * Asm.obj items pair each line with its line. *)
type program = (TinyLibMachine.line * int) list

(* [read chan]: an error is reported with the file (Chan.origin) and the
 * line. *)
val read : Chan.i -> program

(* [assemble file prog] turns a program into an object
 * (TinyLibMachine.obj): one list of lines in the file's order, with an
 * Align 4 first (TinyLibMachine.assemble()), where each instruction and
 * each piece of data has become a Chunk, its bytes, with a reloc where
 * a label's address goes. A Label, an Align, a Space or a section stays
 * as it is, because the link places them. The lines' numbers only serve the
 * errors, which say "file:n: ...". So
 *
 *     (Label "loop", 3); (Instr (addi r1, r1, -1), 3);
 *     (Branch_to (bne r1, r0, "loop"), 4)
 *
 * becomes
 *
 *     Align 4; Label "loop"; Chunk (the word 1111ffff, no reloc);
 *     Chunk (the word 31100000, (0, Pc, Name "loop"))
 *
 * and the link writes the branch's offset into the second word's 0. *)
val assemble : Fpath.t -> program -> TinyLibMachine.obj

(* The object is marshalled by TinyLibExecutable.Object.encode(), which
 * is the form tiny-ld reads. *)
val write : Chan.o -> TinyLibMachine.obj -> unit

(* The arguments start with the program's name; -h tells how. *)
val main : < caps; .. > -> string array -> Exit.t
