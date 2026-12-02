(* mini-analyze -comments' report (analyzers/datalog/comments.dl): a
 * function, a type or a field a comment names, Module.f(), Module.t#,
 * Module.t#field, that is not where it says; a See X.mli with no X.mli;
 * a .mli's header that is not its val's. A line each, the file as
 * Comment_facts was given it:
 *
 *   TinyArchiver.ml:16: comment: TinyLinker.read() is not in
 *     tiny/TinyLinker.mli
 *   TinyArchiver.mli:6: comment: TinyLibExec.Archive.encode(): no unit
 *     TinyLibExec found
 *   TinyArchiver.mli:31: comment: TinyLibExecutable.archives# is not in
 *     tiny/TinyLibExecutable.mli
 *   TinyArchiver.ml:16: comment: TinyArchiver.usage(), not a function
 *     in tiny/TinyArchiver.ml
 *   TinyArchiver.ml:4: comment: See TinyArchive.mli, there is none
 *   TinyArchiver.mli:34: comment: [archives ...], no val archives under it
 *   TinyArchiver.mli:34: comment: [archive ...] gives 3 arguments,
 *     archive takes 2
 *)

(* the report, printed; its lines (-summary's said facts) *)
val comments_report : < Cap.stdout; .. > -> Datalog.t -> string list
