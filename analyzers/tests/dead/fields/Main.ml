(* two record types with a field of one name: each type's field its
 * own place. adapter's ep0 is written and never read, ep's is read:
 * by the label alone, fld:ep0, the read of e.ep0 kept adapter's alive
 * (Etherusb's adapter and Devusb's ep in mini-9pi; OCaml saw it, its
 * type private to its unit). e.ep0 is resolved by the type of e: the
 * last type declared with ep0 is adapter *)
type ep = { id : int; ep0 : int }
type adapter = { name : string; ep0 : int }

let e : ep = { id = 1; ep0 = 2 }
let a : adapter = { name = "eth"; ep0 = 3 }

let () = print_int e.ep0; print_int e.id; print_string a.name

(* mutable fields: count is set, limit only read (never set, OCaml's
 * warning 69, which needs the type private to its unit), hits is set
 * in a function nothing calls (never set by live code) *)
type stats = { mutable count : int; mutable limit : int; mutable hits : int }

let s : stats = { count = 0; limit = 10; hits = 0 }

let reset (x : stats) = x.hits <- 0

let () =
  s.count <- s.count + 1;
  print_int (s.count + s.limit + s.hits)
