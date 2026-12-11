(* The capabilities: one abstract type per device. A module reaches a
 * device only if it was handed a value of the device's type, and since
 * micro-ml checks this interface (language.md), outside Cap an int is
 * no disk: the types are the only protection in u-IX's one address
 * space. They cost nothing at run time: a capability is the int 0.
 *
 * Only the boot calls boot() and hands the capabilities to who needs
 * them (System and Console, as env). Mem gets around all of this, and so would an
 * external of one's own or Stdlib's io_: micro/kernel/analyze.dl's
 * rules, checked by mini-analyze (micro/tests/analyze.sh), keep each to
 * the kernel.
 *)

type disk
type screen
type input  (* the keys and the mouse *)

type t = { disk : disk; screen : screen; input : input }

val boot : unit -> t
