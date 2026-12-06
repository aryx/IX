(* ... and as it should be: the address the check gives (mem_address,
 * -1 outside the process), whose result is the kernel's *)
external peek : int -> int = "peek"

type space = { base : int; vsize : int }
type proc = { regs : int array; mem : space }

let reg (p : proc) (k : int) : int = p.regs.(k)

let mem_address (sp : space) (va : int) (n : int) : int =
  if va < 0 || n < 0 || va > sp.vsize || n > sp.vsize - va then -1
  else sp.base + va

let sys_peek (p : proc) : int =
  let a = mem_address p.mem (reg p 1) 4 in
  if a < 0 then -1 else peek a

let () =
  let p = { regs = [| 0; 16 |]; mem = { base = 0x100000; vsize = 4096 } } in
  print_int (sys_peek p + Before.sys_peek p + Before.sys_fetch p)
