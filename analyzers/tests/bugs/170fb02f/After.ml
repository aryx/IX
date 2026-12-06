(* 170fb02f, tiny/TinyKernel: KMemory.inside() compares n <= limit - va,
 * no sum of the user's; a sum after it, of a range it checked, cannot
 * wrap (kernel.dl's checks_range, as mem_pieces's text and data) *)
type space = { base : int; vsize : int }
type proc = { regs : int array; mem : space }

let reg (p : proc) (k : int) : int = p.regs.(k)

let inside (va : int) (n : int) (limit : int) : bool =
  va >= 0 && n >= 0 && va <= limit && n <= limit - va

let mem_address (sp : space) (va : int) (n : int) : int =
  if not (inside va n sp.vsize) then -1
  else if va < 1024 && va + n > 1024 then -2
  else sp.base + va

let sys_write (p : proc) : int =
  let va = reg p 2 and n = reg p 3 in
  mem_address p.mem va n

let () =
  let p =
    { regs = [| 0; 1; 0x3ffff000; 0x3fffffff |];
      mem = { base = 0; vsize = 4096 } } in
  print_int (sys_write p)
