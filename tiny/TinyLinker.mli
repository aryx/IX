(*s: tiny/TinyLinker.mli *)
(* tiny-lk: links the objects of tiny-as, tiny-cc and tiny-ml into a
 * texe for tiny-kernel, or (-raw) into an image for tiny-machine, as
 * tiny-kernel itself is. Its usage, by examples, is in [help]
 * in TinyLinker.ml (what tiny-lk -h prints).
 *
 * A texe (a tiny executable) is Unix's a.out in spirit, not in format,
 * hence its own name: a header with a magic number, the text's size (as
 * 0410's, the layout with a shared text), and the memory asked for (as
 * the bss's size said it), then the image. But it is four 32-bit words
 * of our own (magic 0x7a0ce6), where V7's a.out has eight 16-bit ones
 * (with the data's and the symbols' sizes and an entry point), and
 * Plan 9's eight 32-bit ones.
 *
 * terminology:
 * A linker does three jobs, which an assembler cannot: it sees one
 * file, and does not know where the others' labels will be.
 * Resolution matches each name used (a reloc's label) with the one
 * place that defines it: one name space, and a name undefined or
 * defined twice is an error. Allocation gives each piece of code and
 * data its address (gather and layout). Relocation fills each place
 * that holds an address, or what is computed from one (a half of it, a
 * branch's offset), once the address is known (fill).
 *
 * The image is a memory image: the bytes as they will be in memory
 * from address 0, which a loader copies there unchanged (tiny-cpu,
 * tiny-machine, or tiny-kernel's exec). The file is the image alone,
 * or a texe: a header, then the image. An address is a place in
 * memory, which is also an offset in the image, since the image is
 * linked at 0: there is no load address. Under tiny-kernel it is a
 * process's address, which the machine adds to its block's start
 * (KMemory). The header is not loaded: exec skips it and copies the
 * image alone, so address 0 holds the image's first word (start.s's
 * first instruction, at offset 16 in the file), never the magic
 * number. And there is no entry point in the header, unlike Plan 9's
 * and Unix's a.out: a program starts at 0.
 *
 * It makes several passes over the items of the objects
 * (TinyLibExecutable.item#, as tiny-as and the compilers assembled them),
 * in the order of the command line, one function each, declared below
 * in that order:
 *
 *     a.o lib.a ...    the files, an archive's members each an object
 *        | read        each object's items: labels, alignments, Chunks
 *        |             of bytes with their relocs, zeros (-debug
 *        |             prints them)
 *        | sectioned   each piece of an object marked with its section
 *        | sweep       leaves out the pieces that nothing reaches,
 *        |             starting from what the objects without pieces
 *        |             name, then what those name, and so on.
 *        |             tiny-ml's functions and static blocks are
 *        |             pieces, so a library costs a program only what
 *        |             it calls
 *        | gather      puts the text pieces first, and the data pieces
 *        |             from the next 4 KB boundary (.text and .data say
 *        |             which kind a piece is)
 *        | layout      gives every line an address, starting from 0,
 *        |             and every label its own address (there is one
 *        |             name space: a label defined twice is an error)
 *        | fill        writes in each reloc's place the label's
 *        |             address, or what is computed from it (a half
 *        |             of it, a branch's offset)
 *     linked           link() is all of them: the image, the labels
 *        | contents    a texe: a header (a magic number, the size of
 *        |             the image, the memory requested, -a n's MB or
 *        |             1, the size of the text), the image, then its
 *        |             labels, except the compilers' local ones
 *        |             (TinyLibExecutable.local()). They are debug's
 *        |             symbol table, like Plan 9's a.out's; the loader
 *        |             stops at the image's end. With -raw, the image
 *        |             alone, the first bytes of memory (the CPU
 *        |             starts at 0)
 *        | map (-map)  one "address label" line per label, sorted by
 *        |             address, for tiny-prof; and x.manifest, the
 *        |             objects linked and their sources
 *     x
 *
 * twin:
 * mini-ld (linker/) is Plan 9's 5l and 7l (principia's linkers/5l),
 * and matches goken's output byte for byte.
 *
 * kept:
 * The three jobs (terminology: above), and the layout's rules from when
 * the assembler did the linking (plan_tiny_self_hosting.md, step 3): a
 * file starts on a word, an .align aligns its address. That linking
 * kept the objects' order, text and data mixed, as tiny-lk's images
 * did until -n, the text first, became the only layout (2026-12-02).
 *
 * dropped:
 * - What 5l does for its machine and system: choosing and encoding the
 *   instructions (here the assembler did it), laying out the code along
 *   its control flow (mini-ld's Follow), literal pools, the prologues
 *   that the linker writes for a TEXT, and the headers of ELF and
 *   Mach-O: a texe's header is four words of our own.
 * - {b The entry point.} V7's and Plan 9's a.out headers say where a
 *   program starts; a texe's does not: every program starts at 0, its
 *   image's first word, so start.s, or the kernel's kentry.s, must be
 *   the first object given. Hence no -T nor -E either (5l's text
 *   address and entry): an image is always linked at 0.
 * - Choosing an archive's members by what the others need (mini-ar's
 *   archives, 5l's and Unix's ld's way): all are linked (twist: below).
 * - mini-ld's -g, which writes the tables from pcs to source lines that
 *   its debugger reads; tiny-kernel's debug and tiny-prof name a
 *   function, never a line.
 * - Names private to a file (5l's name<>) and weak ones: a compiler
 *   makes its statics unique with its file's name, and a name defined
 *   twice is an error.
 *
 * twist:
 * What tiny-lk adds compared to its twin:
 * - {b The sweep}, which neither 5l nor mini-ld has (there, a library
 *   member is taken whole): what nothing reaches is left out.
 * - {b All the members of an archive are linked}, in its order, as if
 *   each object had been given on the command line (the archive is
 *   tiny-ar's, TinyLibExecutable.Archive's format). Since the sweep leaves out
 *   what nothing reaches, there is no need to choose members by what
 *   another member needs, as 5l and Unix's ld do. An archive packages a
 *   library (TinyLibCore/stdlib.a, used by every ML program), in the
 *   order in which its units are initialized.
 * - {b A place is filled by encoding again.} The word is decoded
 *   (TinyLibMachine.decode()), its immediate is replaced, and it is
 *   encoded again. So TinyLibMachine.encode()'s checks report what
 *   does not fit (an addi of an address above 32 KB, a branch too
 *   far), as they did when the assembler linked. There is no table of
 *   where each kind of instruction keeps its field.
 * - A texe has its labels as lines of text, where 5l writes a binary
 *   table (debugging.c's putsymb: a value, a type letter, a name),
 *   followed by a table mapping pcs to source lines.
 *
 * exercises:
 * - folding identical pieces: two pieces with the same bytes and the
 *   same relocations are kept once, found by their hash (gold's --icf).
 *
 * others:
 * Wirth's Oberon (Project Oberon, 1992) links modules as they are
 * loaded, with an object's fixups chained through the code itself.
 * Go's linker descends from Plan 9's, and moved the encoding to its
 * assembler in 2014, for speed.
 *
 * plan9-is-cleaner:
 * Plan 9's assemblers do not encode. An object holds the instructions
 * as they were parsed, and the linker, which knows every address,
 * chooses the form of each one, for example a short or long branch
 * depending on where its target is. Unix's assemblers encode, and leave
 * relocations, with a table per machine of all the ways an address can
 * sit in an instruction. A machine with a single instruction format
 * makes the two the same: the assembler encodes, and the linker's only
 * way to fill a place is to call the encoder. *)

(* Cap.cwd for -map's manifest: it gives its paths from the project's
 * top, so tiny-lk finds where it runs in the project
 * (TinyLibSystem.getcwd()). *)
type caps = < Cap.open_in; Cap.open_out; Cap.cwd; Cap.stdout; Cap.stderr >

type address = int     (* in memory, an offset in the image too *)

(* An object read: its name (x.o, or an archive's member's) and its
 * items. *)
type input = {
  name : string;
  obj : TinyLibExecutable.obj;
  (* for -map's manifest: how it was taken (given, or a member of which
   * archive), and the flags its compile was given (tiny-cc's -I) *)
  taken : TinyLibExecutable.taken;
  flags : string list;
}

(* [read chan]: the objects of a file, one, or an archive's members in
 * its order, as if each were given (a library: none left out, sweep
 * does that). Each item is printed with -debug; an error names the file
 * (Chan.origin). *)
val read : Chan.i -> input list

(*s: signatures [[TinyLinker]] *)
(* [sectioned items]: an object's items, each piece starting with the
 * section it is in (an object starts in the text, and a piece goes on
 * in its object's section), so that sweep keeps or drops a piece whole,
 * with its section. *)
val sectioned : TinyLibExecutable.item list -> TinyLibExecutable.item list

(* [sweep objects]: the objects' items, without the pieces nothing
 * reaches. A piece is what follows a Piece item (tiny-ml's: a function,
 * a static block) up to the next one, or the object's end; an object
 * without one is one piece, kept, as is what comes before an object's
 * first Piece. A piece is kept when a kept one names one of its labels.
 * Each piece kept starts on a word. Raises TinyLibMachine.Error on a
 * label defined twice. *)
val sweep : TinyLibExecutable.obj list -> TinyLibExecutable.item list

(* [gather items]: the text first, then the data from the next 4 KB (a
 * page: the kernel's segments), Unix's 0410; a SectionData left between
 * them, where layout notes the data's start. With no data (a
 * hand-written .s), the text alone, not rounded. *)
val gather : TinyLibExecutable.item list -> TinyLibExecutable.item list
(*e: signatures [[TinyLinker]] *)

(* The first pass: each item placed at its address, each label its own,
 * and the labels in their order, which is their addresses'; where the
 * data starts (0: no data). *)
type layout = {
  labels : (TinyLibExecutable.label, address) Hashtbl.t;
  order : (TinyLibExecutable.label * address) list;
  placed : (address * TinyLibExecutable.item) list;
  data_at : address;
}

(* [layout items]: an Align becomes the Space it takes. *)
val layout : TinyLibExecutable.item list -> layout

(* [fill word_bytes off kind pc v] puts the address v, or what it makes
 * by kind, in the word at off of a Chunk's bytes, the word at pc in the
 * image: Full the whole word; for the others, the word is decoded, its
 * immediate replaced (Hi and Lo a half of v, Pc the words from the next
 * instruction), and encoded again, so that TinyLibMachine.encode() says
 * what does not fit. *)
val fill :
  bytes -> int -> TinyLibMachine.place -> address -> address -> unit

(* addresses is sorted by address (for -map and a texe's labels).
 * data_start is the text's size, 0 with no data. *)
type linked = {
  image : Common.blob;
  addresses : (TinyLibExecutable.label * address) list;
  data_start : address;
}

(* [link objects] is the passes above, in their order: each object
 * sectioned, all swept and gathered, laid out, then each Chunk's relocs
 * filled with its target's address (an undefined label raises
 * TinyLibMachine.Error). For example, two objects, the start and a
 * library's unit of two functions (no data):
 *
 *     start.o  Label "_start"; Chunk (jal lr 0, sys 0;
 *                                     (0, Pc, Name "main"))
 *     lib.o    Piece; Label "main"; Chunk (...)
 *              Piece; Label "unused"; Chunk (...)
 *
 * start.o has no Piece, so it is kept; its reloc names main, so main's
 * piece is kept; nothing names unused, whose piece is swept. layout
 * puts _start at 0, its 8 bytes, then main at 8; fill writes into the
 * jal at 0 the words from the next instruction to main, (8 - 4) / 4 =
 * 1. The image is the 8 bytes then main's. *)
val link : TinyLibExecutable.obj list -> linked

(* Raw_exe (-raw), the image alone, no header, is for tiny-cpu and
 * tiny-machine. Texe n is a texe for tiny-kernel that asks for n bytes
 * of memory (-a's MB, 1 by default): a header of four words (a magic
 * number, the image's size, the memory, the text's size: data_start,
 * which tiny-kernel's segments share and pages protect), the image,
 * linked at 0, then the labels, except the compilers' local ones. *)
type output = Raw_exe | Texe of int

val contents : output -> linked -> Common.blob

(* One line per label, with its address in hexadecimal, sorted by
 * address. *)
val map : linked -> string

(* The arguments start with the program's name; -h tells how. *)
val main : < caps; .. > -> string array -> Exit.t
(*e: tiny/TinyLinker.mli *)
