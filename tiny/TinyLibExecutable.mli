(*s: tiny/TinyLibExecutable.mli *)
(* tiny-machine's files of programs: the objects and the archives that
 * the compilers, tiny-as and tiny-ar write and tiny-lk reads, and the
 * symbols that tiny-lk writes beside or after a program, which tiny-prof
 * and debug read. TinyLibMachine is the machine's code itself: the
 * instructions and their encoding, the lines of assembly; this module
 * is what goes in a file, which the same tools share. It has four
 * parts:
 *
 *     the objects     item: the lines assembled (assemble), what an
 *                     object holds
 *     the files       an object's bytes (Object) and an archive's
 *                     (Archive): magic lines, marshalled values
 *     the symbols     a program's labels and their addresses, as text
 *                     (labels, find)
 *     the manifests   what tiny-lk linked, for mini-analyze
 *
 * Everything here is compiled by tiny-ml too, so that the toolchain runs
 * on tiny-kernel, and a file written on the host is read on tiny-machine
 * and back (plain).
 *
 * twin:
 * m-ix's lib_executable/ (Symbols, Elf_file, Manifest), and the part of
 * Plan 9's libmach that knows the format of executables and their
 * symbol tables (principia's debuggers/libmach). In m-ix the objects
 * are the assembler's (Asm.obj#), and mini-ld turns them into
 * instructions' words; here an object's words are made at once (the
 * twist of TinyAssembler.mli).
 *)

(*****************************************************************************)
(* The objects *)
(*****************************************************************************)

(* An object is what the compilers and tiny-as write and tiny-lk reads:
 * a list of items in the file's order, where each instruction and each
 * piece of data of the assembly has become a Chunk, its bytes in
 * memory's order, and a Layout (a Label, an Align, a Space, a Piece or
 * a section) stays as the line was, because the link places it. A reloc is a
 * place in a Chunk where the link writes a label's address: its offset
 * in the Chunk's bytes, its kind of place and its target
 * (TinyLibMachine.place# has the five kinds by example). So the lines
 *
 *     Layout (Label "loop"); Instr (addi r1, r1, -1);
 *     Branch_to (bne r1, r0, "loop")
 *
 * become the items
 *
 *     Layout (Align 4); Layout (Label "loop");
 *     Chunk (the word 1111ffff, no reloc);
 *     Chunk (the word 31100000, (0, Pc, Name "loop"))
 *
 * and the link writes the branch's offset into the second word's 0. *)

(* a label's name, in an object as in a program's symbols below *)
type label = TinyLibMachine.sym

type reloc = int * TinyLibMachine.place * TinyLibMachine.target

type item =
  | Chunk of string * reloc list      (* bytes in memory's order *)
  | Layout of TinyLibMachine.layout   (* kept as the line was *)

(*s: type [[TinyLibExecutable.obj]] *)
type obj = item list
(*e: type [[TinyLibExecutable.obj]] *)

(* [assemble_line l]: a pseudo-instruction (li, la, call, j, mov, ret)
 * as the machine's instructions it stands for, each one's word by
 * TinyLibMachine.encode(), the data (.word, .byte, .ascii) as its
 * bytes. Raises TinyLibMachine.Error when an operand does not fit its
 * field. *)
val assemble_line : TinyLibMachine.line -> item

(* [of_items items]: the object, an Align 4 first, so that a file
 * starts on a word whatever the previous one ended with. [assemble
 * lines] is of_items of each line assembled, what the compilers call;
 * tiny-as assembles each line itself, to say an error with its line. *)
val of_items : item list -> obj
val assemble : TinyLibMachine.line list -> obj

(* The low byte comes first, as in memory. *)
val word_bytes : TinyLibMachine.word -> string
val show_item : item -> string        (* as OCaml writes it, for -debug *)

(*****************************************************************************)
(* The files *)
(*****************************************************************************)

(* Each format is a module of its functions, encode() to its bytes and
 * decode() from them; its type, when it has one, is beside it here
 * (archive#, manifest#): tiny-ml's modules hold values only.
 *
 * Object.encode() marshals the items after a magic line and a line of
 * the compile's flags (tiny-cc's -I: what a reader of its source needs,
 * as tiny-lk's manifest says), which Object.flags() reads alone.
 * Object.decode() raises TinyLibMachine.Error on bytes that are not an
 * object, or on an object of an older format. *)
module Object : sig
  val encode : string list -> obj -> Common.blob
  val decode : Common.blob -> obj
  val flags : Common.blob -> string list
end

(* [plain bytes] is a marshalled value's bytes made the same whichever
 * Marshal wrote them: OCaml 5's sets two bits in a large block's
 * header that OCaml 4's and tiny-ml's leave clear, and they are
 * cleared. Object.encode()'s bytes are plain; tiny-ml uses it for a unit's
 * interface. So what the host's tools write and what the same tools
 * write on tiny-machine are the same bytes, with OCaml 4 and 5. *)
val plain : Common.blob -> Common.blob

(*s: type [[TinyLibExecutable.archive]] *)
(* An archive is a library: its members in their order, each an object's
 * bytes (Object.encode()'s) under its name, the base name of the object's
 * file (List.o), all of which tiny-lk links. The members stay bytes:
 * tiny-ar copies them as they are, and tiny-lk reads each with
 * Object.decode(). TinyLibMachine.Error is raised when a member is not an
 * object, a name has a blank, or the bytes are not an archive. *)
type archive = (string * Common.blob) list
(*e: type [[TinyLibExecutable.archive]] *)
module Archive : sig
  val is : Common.blob -> bool
  val encode : archive -> Common.blob
  val decode : Common.blob -> archive
end

(*****************************************************************************)
(* The symbols *)
(*****************************************************************************)

(* A program's labels, as tiny-lk writes them: "address label" lines,
 * the address in hexadecimal, in a map next to the image (-map, read by
 * tiny-prof) or after the image in a texe (read by debug, as in Plan 9's
 * a.out symbol table). tiny-prof names the function where an
 * instruction was counted; debug names where a program stopped and
 * finds where to set a breakpoint (b main).
 *
 * A label that a compiler makes inside a function (tiny-ml's
 * TinyBrowser.L12, tiny-cc's tm.L51) is left out: an address after it
 * belongs to the function before it. The labels of a loop in assembly
 * (row_copy2) are kept, as they tell which loop.
 *
 * mini-ld in m-ix writes no symbol table. Plan 9's 5l writes a binary
 * one (principia's linkers/5l, debugging.c): a value, a type letter (T,
 * D, B) and a name per symbol, then a table from pcs to source lines,
 * which libmach reads for db and acid. Here a label is a line of text,
 * with no kind and no source lines. *)

(*s: types [[TinyLibExecutable]] symbols *)
type address = int                    (* from the start of the image *)
type symbols = (label * address) array  (* sorted by address *)
(*e: types [[TinyLibExecutable]] symbols *)

(* Whether a compiler made the label inside a function. *)
val local : label -> bool

(* Gives browse for TinyBrowser.f151_browse; an anonymous function keeps
 * its whole name. *)
val clean : label -> string

(* Reads the "address label" lines, leaving out the local labels. *)
val labels : string -> symbols

(* The function pc is in (the last label at or before it), its name
 * cleaned, and its address. *)
val find : symbols -> address -> (string * address) option

(* A label's address, found by its name or its cleaned name (main,
 * browse). *)
val address : symbols -> string -> address option

(*****************************************************************************)
(* The manifests *)
(*****************************************************************************)

(* What tiny-lk linked into a program, for the tools that read a program
 * whole, mini-analyze first (docs/plans/done/plan_analyzer_build_manifest.md):
 * the objects it took, in their order (in the Buildfile's links, the
 * order the units start in), and the source of each, so that a reader
 * knows the exact files of the program, its platform's among them
 * (TinyLibCore's, TinyLibSystem/tinykernel's), without being told them.
 * tiny-lk writes it with its map (-map: out.manifest), marshalled after
 * a magic line, as an object.
 *
 * An object's path is as tiny-lk was given it; a source is a project
 * path, from the project's top (-project: where it is from tiny-lk's
 * directory, . by default; the kernel's link, in TinyKernel/, says ..),
 * as mini-ld's are. A source is found beside its object, x.o's x.ml,
 * x.c or x.s, and an
 * archive member's beside the archive (TinyLibCore/stdlib.a's List.o is
 * TinyLibCore/List.ml); a start object (rc.start.o), which tiny-ml made
 * from the units' names, has none. Each with its compile's flags, what
 * reading it needs (tiny-cc's -I runtime/c, from the project's top, its
 * object's flags line); an ML unit none, t-IX generating no source and
 * compiling each unit the same way. lib_executable/Manifest has the same
 * types, mini-ld's; the constructors and fields are prefixed,
 * tiny-ml's being one name space. *)

type taken =
  | Command_line            (* given to the linker *)
  | Archive_member of string  (* a member of this archive *)

(*s: types [[TinyLibExecutable]] manifest units *)
(* a path in the project, from its top (assembler/Asm.ml), or absolute
 * for a file outside it (a lexer a build made elsewhere) *)
type ppath = Ppath of string

type linked = {
  l_object : string;        (* x.o as the linker was given it; a member's name *)
  l_source : ppath option;  (* x.ml, x.c or x.s *)
  l_flags : string list;    (* what reading it needs: a C file's -I, -D *)
  l_taken : taken;
}
(*e: types [[TinyLibExecutable]] manifest units *)

type manifest = {
  m_program : string;       (* the output's name, rc *)
  m_units : linked list;    (* in the link's order *)
}

(* [manifest program objects source]: each object with its compile's
 * flags; source gives an object's source *)
val manifest :
  string -> (string * taken * string list) list ->
  (string -> taken -> string option) -> manifest

module Manifest : sig
  val encode : manifest -> Common.blob
end
(*e: tiny/TinyLibExecutable.mli *)
