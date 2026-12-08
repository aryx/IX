(* disk is abstract: outside Cap, an int is no disk, which is what
 * makes a capability one. *)
type disk
val disk : unit -> disk
