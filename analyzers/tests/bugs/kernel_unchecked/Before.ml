(* Not a fix of ix's: bugs/kernel.dl's K2 on its own. A system call
 * reads the word at the user's address, va, through the machine's
 * memory, without the process's check: the kernel reads where the user
 * said, its own memory too *)
external peek : int -> int = "peek"

type space = { base : int; vsize : int }
type proc = { regs : int array; mem : space }

let reg (p : proc) (k : int) : int = p.regs.(k)

let sys_fetch (p : proc) : int =
  let va = reg p 1 in
  peek (p.mem.base + va)

let sys_peek (p : proc) : int = peek (reg p 1)

let () =
  let p = { regs = [| 0; 16 |]; mem = { base = 0x100000; vsize = 4096 } } in
  print_int (sys_peek p + sys_fetch p)
