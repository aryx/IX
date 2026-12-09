(* A document's file: the looks of a text (Texts.look) stored as
 * Markdown's few marks, so that a page is still a text file that cat
 * shows and any editor edits, and no second format is needed:
 *
 *     # A heading            the line a heading
 *     **strong**, *emphasis* and `code`
 *
 * The marks do not cross a line: write() closes them at its end and
 * opens them again on the next, and read() takes a mark that does not
 * close on its line as a character. A pair of * meant as stars is read
 * as marks, as in Markdown; inside code, nothing is a mark but `. What
 * write() writes, read() reads back the same.
 *
 * An element is written as the phrase that made it, {{Calc.element ()}},
 * not Markdown's; read() runs it again through the toplevel (Command),
 * and keeps it as text when it fails.
 *)

(* Whether the file is a document: its name ends in .md. *)
val is_doc : string -> bool

val read : string -> Texts.t
val write : Texts.t -> string
