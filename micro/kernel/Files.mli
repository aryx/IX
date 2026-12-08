(* The files: a flat directory of names, where a name may hold '/'
 * ("lib/List.ml"), which gives directories without their code, as
 * Plan 9's archives and Oberon's first file system did. A file is its
 * bytes in sectors one after the other, so it is read and written
 * whole, by sectors, and its place is found first fit.
 *
 *     sector 0       the magic "uIX1"
 *     sectors 1-16   the directory: 256 entries of 64 bytes,
 *                    a name (56 bytes, NUL padded), the first sector,
 *                    the length in bytes (little-endian words)
 *     sectors 17-    the files' bytes
 *
 * No B-tree, no sector table, no cache: the directory is read from the
 * disk at each call, so two modules using Files at once (the image's
 * and a loaded one) see the same files. A file rewritten bigger moves,
 * and the holes it leaves are filled by the next files that fit; a
 * disk full of holes would want them moved together, not done.
 *)

exception Disk_full
exception Bad_name of string

(* Whether the disk has a file system; format() makes an empty one. *)
val formatted : Cap.disk -> bool
val format : Cap.disk -> unit

(* read d name: the file's bytes; Not_found when there is none. *)
val read : Cap.disk -> string -> string

(* write d name text: the file name made or replaced. Bad_name when
 * the name is empty or longer than 56 bytes; Disk_full when no room is
 * left, for its bytes or in the directory. *)
val write : Cap.disk -> string -> string -> unit

val exists : Cap.disk -> string -> bool
val remove : Cap.disk -> string -> unit

(* The files' names, in the directory's order. *)
val list : Cap.disk -> string list
