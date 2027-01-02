(* A module that goes around u-IX's types each way micro/kernel/analyze.dl
 * forbids: tests/analyze.sh expects one report a rule. *)
external my_peek : int -> int = "peek"

let read_anywhere (a : int) : int = Mem.peek a + my_peek a

let write_sector (s : int) (a : int) : int = io_ 2 1 s a

let steal () : Cap.t = Cap.boot ()

let peek_init (d : Cap.disk) : string = Files.read (Cap.read d) "init"

let forge () : Cap.disk = magic_ 0

let byte_at (s : string) (i : int) : int = byte_ s i

let last_byte (s : string) (start : int) (n : int) : int =
  if start < 0 || n < 1 || start + n > String.length s then 0
  else byte_ s (start + n - 1)
