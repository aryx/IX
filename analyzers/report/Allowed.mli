(* The reports a binding accepts, by its [@@allow "what: why"]
 * (Annotations.allows): the filter of -caps's, -bugs's and -dead's
 * reports, each by its file, its line and its message. What is the
 * analysis (dead accepts every -dead report on the binding's lines), or
 * the first word of the message (swallowed accepts -bugs's swallowed
 * reports, and no other). Its why is for the reader: the code says why
 * the report was accepted, where a recording's line would not.
 *
 *     let rec go (l : entry list) = ... go rest ...
 *     [@@allow "stack: a menu's entries, a dozen at most"]
 *
 * A report on no line (0), or of a file no [@@allow] is in, is kept.
 * An [@@allow] that accepts nothing is not reported (yet: a run sees one
 * program, and another may need it; plan_analysis_annotations.md). *)

(* [allowed analysis file line message]: whether an [@@allow] accepts
 * it. The file as the report says it, a path from the project's top
 * or longer: the same file as the parser's if one ends with the
 * other. *)
val allowed : string -> string -> int -> string -> bool

(* the same of a report as a line, "file:line: message" (-bugs's);
 * one of another form is kept *)
val allowed_line : string -> string -> bool
