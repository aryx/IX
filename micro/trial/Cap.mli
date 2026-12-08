(* The capabilities: one abstract type per device. A module reaches a
 * device only if it was handed a value of the device's type, and the
 * types are the only protection in u-IX's one address space. They cost
 * nothing at run time: a capability is the int 0.
 *
 * Only the boot calls boot(), once, and hands the capabilities to who
 * needs them (Env.t, for the commands). That nobody else calls it is a
 * check to write later; on the host, the tests call it.
 *)

type disk
type screen

val boot : unit -> disk * screen
