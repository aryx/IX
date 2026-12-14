(* Shifts by a constant (Opti's shift) and lets of a tuple's pattern
 * made by branches (Opti's tuple): the same results as the general
 * code, negative numbers and the order of effects included. *)

let show n = print_int n; print_string " "

(* (lsl and lsr within 31 bits, where OCaml's 63 agree) *)
let shifts x =
  show (x lsl 1); show (x lsl 7); show (x asr 1); show (x asr 8);
  show (x asr 30);
  if x >= 0 then (show (x lsr 1); show (x lsr 8); show (x lsr 29));
  let k = 3 in
  show (x lsl k); show (x asr k);
  print_newline ()

let said = ref []
let say s v = said := s :: !said; v

let decode w =
  let op, x, next =
    if w land 0xff <> 7 then (w land 0xff, w asr 8, 4)
    else begin
      let w2 = w * 3 in
      (w2 land 0xff, (w lsr 8) lor (w2 asr 8), 8)
    end
  in
  op + x + next

let nested b =
  let (a, (c, d)), e =
    if b then (say "a" 1, (say "c" 2, say "d" 3)), say "e" 4
    else
      let z = say "z" 10 in
      ((z, (z + 1, z + 2)), z + 3)
  in
  a + c + d + e

let rec lists n =
  let h, t = if n = 0 then ([], []) else (n :: [], lists (n - 1) :: []) in
  List.length h + List.length t

let () =
  List.iter shifts [ 0; 1; 5; -1; -5; 123456; -123456; 0x3fffff ];
  List.iter (fun w -> show (decode w)) [ 0; 7; 0x1234; 0x12307; 0x7ff07 ];
  print_newline ();
  show (nested true); show (nested false);
  List.iter print_string (List.rev !said);
  print_newline ();
  show (lists 0); show (lists 3);
  print_newline ()
