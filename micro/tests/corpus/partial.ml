(* A match that misses a case: u-ML compiles it, and the value no case
 * matches raises Match_failure. tiny-ml refuses such a match, so this
 * program is one of the corpus that are not tiny-ml's (corpus.sh skips
 * the files that say "not tiny-ml"). *)
let only_small (n : int) : string = match n with 1 -> "one" | 2 -> "two"

let () =
  print_string (only_small 2);
  (try print_string (only_small 3)
   with Match_failure _ -> print_string " missed");
  print_newline ()
