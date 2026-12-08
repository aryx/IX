(* The texts, as far as the trial's commands need them: a stand-in over
 * a string, not the document model of stage 6. *)

type t

val of_file : Files.t -> t

val contents : t -> string

(* search t word from: the first position at or after from where word
 * starts. *)
val search : t -> string -> int -> int option
