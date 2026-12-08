(* The files, as far as the trial's commands need them. Its Files.ml is a
 * stand-in, a table of names, not the file system on Disk that stage 5
 * writes. *)

type t = { name : string; contents : string }

(* open_ d name; raises Not_found. *)
val open_ : Cap.disk -> string -> t

(* store d name contents: the bytes written. *)
val store : Cap.disk -> string -> string -> int
