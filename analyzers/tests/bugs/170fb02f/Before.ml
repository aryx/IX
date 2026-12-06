(* 170fb02f^, tiny/TinyKernel: KMemory.mem_address checked a system
 * call's buffer by va + n, both the user's registers: past 2^30 the sum
 * is negative in the Pi 1's 31-bit ints, and a write of 0x3fffffff
 * bytes at 0x3ffff000 passed and took the kernel's memory *)
type space = { base : int; vsize : int }
type proc = { regs : int array; mem : space }

let reg (p : proc) (k : int) : int = p.regs.(k)

let mem_address (sp : space) (va : int) (n : int) : int =
  if va < 0 || va + n > sp.vsize then -1 else sp.base + va

let sys_write (p : proc) : int =
  let va = reg p 2 and n = reg p 3 in
  mem_address p.mem va n

let () =
  let p =
    { regs = [| 0; 1; 0x3ffff000; 0x3fffffff |];
      mem = { base = 0; vsize = 4096 } } in
  print_int (sys_write p)
