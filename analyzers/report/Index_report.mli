(* mini-analyze -index's report (analyzers/datalog/index.dl): each
 * definition and each use of a program's names, a line each, in the
 * format of syncweb's own indexer, a program's defs_and_uses.list:
 *
 *     DEF:Function:micro/kernel/image/Heap.ml:140:Heap.copy
 *     USE:Function:micro/kernel/image/Heap.ml:141:Mem.peek
 *
 * syncweb_indexer makes such a list from the .cmt files that OCaml
 * writes. But a .cmt file can be read only by the version of OCaml that
 * wrote it, and there is one only for a program that OCaml compiles.
 * mini-ml's front end reads the sources, u-IX's and t-IX's too, whose
 * standard libraries are their own.
 *
 * A type that has the name of a value of its unit is written T__Heap.t:
 * syncweb then keeps it out of its links, where [<Heap.t()>] is the
 * function (with the two it would stop: "ambiguity for def"). *)

(* the lines printed, by file, then by line, a line's definitions first *)
val index_report : < Cap.stdout; .. > -> Datalog.t -> unit
