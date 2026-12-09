(* Version control by snapshots: commit keeps the disk's files as they
 * are, in one file vcs/n, and any snapshot's file can be read back.
 * A snapshot keeps the bytes of the files changed since the one before
 * it, and only the names of the others, as Plan 9's dump keeps a day's
 * blocks once (Quinlan's Venti, without the hashes): what does not
 * change costs nothing more. No branches, no merge, no diff of lines:
 * t-IX's tiny-git in a page, for one person's disk.
 *
 *     vcs/n:  the message '\n'
 *             then for each file:  its name '\n'
 *                                  "=" '\n'  (the bytes of vcs/n-1)
 *                               or its length '\n' its bytes
 *)

(* commit env message: the files (but vcs/'s) kept in a new snapshot;
 * its number, from 1. The message is one line. *)
val commit : Cap.t -> string -> int

(* The snapshots, "n message" each, the first first. *)
val log : Cap.t -> string list

(* changed env n: how the files differ from snapshot n's, a line each:
 * "new f", "changed f" or "gone f". *)
val changed : Cap.t -> int -> string list

(* get env n f: f's bytes in snapshot n; Not_found if f was not in it. *)
val get : Cap.t -> int -> string -> string

(* restore env n f: f written back as it was in snapshot n. *)
val restore : Cap.t -> int -> string -> unit
