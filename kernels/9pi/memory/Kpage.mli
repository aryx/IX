(* A page as a right (plan_kernel_caps.md, C3): the pages a driver
 * allocates for itself, Kfs's cache and the speaker's DMA blocks, as
 * values, not addresses. Only the allocation needs the driver's cap;
 * the page then is the right to its own 4 KB and no more: every access
 * is checked within it, and Error raised out of it.
 *
 *     let page = Kpage.alloc caps Kpage.fs in     only if caps has
 *     ...                                         Kcap.fs
 *     Kpage.read page off n                       off + n <= 4096
 *
 * Kphys (C2) says which kind of memory a function means, at any
 * address: a process's pages stay so (Fault's tables hold addresses),
 * and the DMA buffers and the screen, at fixed addresses, are ranges
 * checked by Kphys. A page's address itself (pa()) is for what must
 * have one: a DMA's control block, a bus address.
 *
 * Like tiny-kernel's pages, and Mach's and seL4's untyped memory made
 * frames: a capability is a reference to an object, and the object
 * here is a page.
 *)

(* who a page is for: the allocation's cap *)
type 'c owner
val fs : < Kcap.fs; .. > owner
val sound : < Kcap.sound; .. > owner

type t

(* a zeroed page (Mmu.kalloc()), or None when there is none *)
val alloc : 'c -> 'c owner -> t option
val free : t -> unit
val pa : t -> int

(* [read p off n], [write p off s], [write_sub p off s from n] (s's n
 * bytes from from), [set32 p off v]: Machine.Phys's, within the page *)
val read : t -> int -> int -> string
val write : t -> int -> string -> unit
val write_sub : t -> int -> string -> int -> int -> unit
val set32 : t -> int -> int -> unit
