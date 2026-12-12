(* the runtime's copies of bytes (tiny-ml's word at a time when both
 * ends are as far from a word's start): String.sub, Bytes.blit_string,
 * ^ and String.concat at every offset and length up to 20, each
 * checked byte by byte *)
let src = String.init 40 (fun i -> Char.chr (65 + i))
let bad = ref 0
let check what got want = if got <> want then (incr bad; print_endline what)

let () =
  for o = 0 to 7 do
    for n = 0 to 20 do
      let s = String.sub src o n in
      check "sub" s (String.init n (fun i -> src.[o + i]));
      for d = 0 to 7 do
        let b = Bytes.make 30 '.' in
        Bytes.blit_string src o b d n;
        check "blit" (Bytes.to_string b)
          (String.init 30 (fun i ->
               if i >= d && i < d + n then src.[o + i - d] else '.'))
      done;
      let a = String.sub src 0 o in
      check "^" (a ^ s) (String.init (o + n) (fun i -> src.[i]));
      check "concat" (String.concat "," [ a; s; a ])
        (a ^ "," ^ s ^ "," ^ a)
    done
  done;
  print_int !bad; print_newline ()
