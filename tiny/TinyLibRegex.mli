(*s: tiny/TinyLibRegex.mli *)
(* Regular expressions in Plan 9's notation, as ed and sam have them,
 * for the tiny programs that need them: grep (in TinyUtilities.ml)
 * asks whether a line matches, and the editor (TinyEditorLine.ml)
 * asks where the match is and where each group matched in it.
 *
 *     c  \c  \n          a byte, a quoted byte, a newline
 *     .                  any byte but a newline
 *     [a-z]  [^a-z]      a class of bytes, and its complement
 *     ^  $               the start and the end of a line
 *     e*  e+  e?         repeats
 *     e1e2  e1|e2        one after the other, and either one
 *     (e)                a group, referred to by \1 to \9
 *
 * The matcher is a small backtracker that returns the leftmost-longest
 * match, as sam does. It keeps a memo of the (node, position) pairs it
 * has tried, so a pair is tried at most once and a match costs at most
 * the pattern's size times the text's length. search() shares one memo
 * across all the places where a match may start: a node is always
 * followed by the same rest of the pattern, so a pair that failed from
 * one start fails from every other. So a search that fails, and a mere
 * yes or no (matches()), read the line about once, as Thompson's
 * automaton (1968) does.
 *
 * The error messages are sam's: "no operand for `*'", "unmatched `('",
 * "malformed `[]'", and "too many subexpressions" (there are at most
 * nine groups, \1 to \9).
 *
 * twin:
 * m-ix's Regex (in lib_core), used by mini-ed and mini-grep, follows
 * libregexp (principia's lib_strings/libregexp/: regcomp.c, regexec.c)
 * and gives the same answers by the same algorithm: a list of threads
 * advanced one character at a time. sam has a matcher of its own
 * (principia's editors/sam/regexp.c, with execute, and bexecute for a
 * search backward), also based on lists of threads. Ours is a
 * backtracker, which is a shorter program, and the memo keeps it
 * linear. In the corner cases where libregexp's answer depends on
 * the order of its thread list (see Regex.mli), our answer may differ.
 *
 * dropped:
 * - UTF-8: we work on bytes, so . matches one byte and a class holds
 *   bytes, where libregexp and sam decode UTF-8 and match a character
 *   (a Rune) of one to four bytes.
 * - a backward search as fast as the forward one: sam reads the text
 *   backward (bexecute), where search_back() tries every start from the
 *   text's beginning, each with a memo of its own, so its cost grows
 *   with the square of the text before p.
 *)

(*s: signatures [[TinyLibRegex]] *)
type regex

(* Compiles a pattern. It raises Failure with what is wrong in it, in
 * sam's words. *)
val compile : string -> regex

(* Says whether the pattern matches somewhere in the line. *)
val matches : regex -> string -> bool

(* A match: the start and the end of the text it covers, and of each
 * group's, groups.(g) being \g's, as sam's sel[g]: groups.(0) is the
 * whole match, Some span, and a group that did not match, or that the
 * pattern lacks, is None. *)
type found = { span : int * int; groups : (int * int) option array }

(* [search re text p lim] finds the leftmost-longest match that starts
 * in [p, lim] and ends by lim. *)
val search : regex -> string -> int -> int -> found option

(* [search_back re text p] returns the longest of the matches that end
 * nearest before p. *)
val search_back : regex -> string -> int -> found option
(*e: signatures [[TinyLibRegex]] *)
(*e: tiny/TinyLibRegex.mli *)
