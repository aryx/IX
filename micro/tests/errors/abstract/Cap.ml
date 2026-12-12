(* Disk_ ends in _: it is this module's own, so no other makes a disk,
 * which is what makes a capability one. *)
type disk = Disk_

let disk () : disk = Disk_
