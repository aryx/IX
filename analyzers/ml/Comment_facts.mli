(* What comments say, as facts, for mini-analyze -comments
 * (analyzers/datalog/comments.dl, docs/plans/plan_analyzer_comments.md),
 * so that a comment the code has left behind is reported:
 * - each function a comment names as Module.f(), the parentheses saying
 *   it is a function, each type as Module.t#, each field as
 *   Module.t#field, and what that module declares;
 * - each See X.mli, and whether X has an interface;
 * - a .mli's header, [archive caps files]: ..., the comment that ends
 *   on the line above a val, and that val: its name, its arrows.
 *
 *   (* main() turns it into bytes with TinyLibExecutable.Archive.encode() *)
 *
 *   comment_ref('tiny/TinyArchiver.mli', 36, 'TinyLibExecutable',
 *               'TinyLibExecutable.Archive.encode').
 *   unit_found('tiny/TinyArchiver.mli', 'TinyLibExecutable',
 *              'tiny/TinyLibExecutable.mli').
 *   declared('tiny/TinyLibExecutable.mli',
 *            'TinyLibExecutable.Archive.encode').
 *
 *   (* [archive caps files]: the archive of the objects in files, ... *)
 *   val archive : < Cap.open_in; .. > -> Fpath.t list -> archive
 *
 *   header('tiny/TinyArchiver.mli', 34, 'archive', 2).
 *   header_of('tiny/TinyArchiver.mli', 34, 'archive', 2).
 *
 * A name is a symbol, as SCIP's (Sourcegraph's index format, whose
 * Type# this # is): M.f a value, M.t# a type, M.t#x a record's field;
 * a comment's and a unit's are compared as strings. A unit is looked up
 * where the compiler would: beside the comment's file, then in the
 * program's directories, its library's; else anywhere in the project
 * (a comment may name a unit its program does not link: Mini_opti's
 * See Vorbis.mli). Its names are its .mli's and its .ml's (a module's
 * inside as M.Sub.f): a comment may name a private function, its own
 * unit's or another's (KCalls.with_room()).
 *
 * Only the qualified names: a bare f() or t# is as often C's (Plan 9's
 * alloc()) or another tool's as the file's own. A name with a space
 * before its parentheses, f (), is code quoted, not a reference.
 *
 * others:
 * Javadoc's {@link Class#method} and rustdoc's [`Type::method`] are
 * links the doc tool checks, odoc's {!Module.f} too; Javadoc's @param
 * names are checked against the method's (doclint), as the header's
 * arguments here. Here it is plain text, and the analyzer reads it as
 * the comment's writer wrote it. *)

(* a comment: its first and last lines, its text with its delimiters *)
type comment = { first : int; last : int; body : string }

(* a file's text scanned: each Module.f(), Module.t# and Module.t#x in
 * its comments, as symbols (M.f, M.t#, M.t#x), and each See X.mli (X),
 * with their lines; its comments. Strings and characters
 * are skipped, in the code and in comments, as OCaml's lexer does, so
 * that a "(*" in a string opens nothing. *)
type scanned = {
  refs : (int * string) list;
  sees : (int * string) list;
  comments : comment list;
}

val scan : string -> scanned

(* [header body]: the name and the number of arguments of a comment
 * starting [name args...] (a word in parentheses or quotes one: [f (a,
 * b)], [command t "UID SEARCH"]); None for another comment, a name
 * alone ([m] is a variable as often), or an operator's *)
val header : string -> (string * int) option

(* [facts caps dirs files fact]: the facts of each file in files (an .ml,
 * with its .mli beside it), and those of the units they name, found in
 * a file's directory or dirs *)
val facts :
  < Cap.open_in; Cap.readdir; .. > -> Fpath.t list -> string list ->
  (string -> Closure_facts.arg list -> unit) -> unit
