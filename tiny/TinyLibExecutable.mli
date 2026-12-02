(* tiny-machine's files of programs: the objects and the archives that
 * the compilers, tiny-as and tiny-ar write and tiny-ld reads, and the
 * symbols that tiny-ld writes beside or after a program, which tiny-prof
 * and debug read. TinyLibMachine is the machine's code itself: the
 * instructions, the lines of assembly, their encoding; this module is
 * what goes in a file, which the same tools share. It plays the role of
 * m-ix's lib_executable/ (Symbols, Elf_file) and of the part of Plan 9's
 * libmach that knows the format of executables and their symbol tables
 * (principia's debuggers/libmach).
 *
 * Everything here is compiled by tiny-ml too, so that the toolchain runs
 * on tiny-kernel, and a file written on the host is read on tiny-machine
 * and back (plain).
 *)

(*****************************************************************************)
(* The objects *)
(*****************************************************************************)

(* Each format is a module of its functions, encode() to its bytes and
 * decode() from them; its type, when it has one, is beside it here
 * (archive#, manifest#): tiny-ml's modules hold values only.
 *
 * Object.encode() marshals the lines after a magic line and a line of
 * the compile's flags (tiny-cc's -I: what a reader of its source needs,
 * as tiny-ld's manifest says), which Object.flags() reads alone.
 * Object.decode() raises TinyLibMachine.Error on bytes that are not an
 * object, or on an object of an older format. *)
module Object : sig
  val encode : string list -> TinyLibMachine.obj -> Common.blob
  val decode : Common.blob -> TinyLibMachine.obj
  val flags : Common.blob -> string list
end

(* [plain bytes] is a marshalled value's bytes made the same whichever
 * Marshal wrote them: OCaml 5's sets two bits in a large block's
 * header that OCaml 4's and tiny-ml's leave clear, and they are
 * cleared. Object.encode()'s bytes are plain; tiny-ml uses it for a unit's
 * interface. So what the host's tools write and what the same tools
 * write on tiny-machine are the same bytes, with OCaml 4 and 5. *)
val plain : Common.blob -> Common.blob

(* An archive is a library: its members in their order, each an object's
 * bytes (Object.encode()'s) under its name, the base name of the object's
 * file (List.o), all of which tiny-ld links. The members stay bytes:
 * tiny-ar copies them as they are, and tiny-ld reads each with
 * Object.decode(). TinyLibMachine.Error is raised when a member is not an
 * object, a name has a blank, or the bytes are not an archive. *)
type archive = (string * Common.blob) list
module Archive : sig
  val is : Common.blob -> bool
  val encode : archive -> Common.blob
  val decode : Common.blob -> archive
end

(*****************************************************************************)
(* The symbols *)
(*****************************************************************************)

(* A program's labels, as tiny-ld writes them: "address label" lines,
 * the address in hexadecimal, in a map next to the image (-map, read by
 * tiny-prof) or after the image in an a.out (-s, read by debug, as in
 * Plan 9's a.out symbol table). tiny-prof names the function where an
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

type label = string
type address = int                    (* from the start of the image *)
type symbols = (label * address) array  (* sorted by address *)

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
val address : symbols -> string -> int option

(*****************************************************************************)
(* The manifests *)
(*****************************************************************************)

(* What tiny-ld linked into a program, for the tools that read a program
 * whole, mini-analyze first (docs/plans/done/plan_analyzer_build_manifest.md):
 * the objects it took, in their order (in the Buildfile's links, the
 * order the units start in), and the source of each, so that a reader
 * knows the exact files of the program, its platform's among them
 * (TinyLibCore's, TinyLibSystem/tinykernel's), without being told them.
 * tiny-ld writes it with its map (-map: out.manifest), marshalled after
 * a magic line, as an object.
 *
 * An object's path is as tiny-ld was given it; a source is a project
 * path, from the project's top (-project: where it is from tiny-ld's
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

(* a path in the project, from its top (assembler/Asm.ml), or absolute
 * for a file outside it (a lexer a build made elsewhere) *)
type ppath = Ppath of string

type linked = {
  l_object : string;        (* x.o as the linker was given it; a member's name *)
  l_source : ppath option;  (* x.ml, x.c or x.s *)
  l_flags : string list;    (* what reading it needs: a C file's -I, -D *)
  l_taken : taken;
}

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
  val encode : manifest -> string
end
