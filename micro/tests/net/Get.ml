(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * Pages got by a program alone, without u-IX's boot: micro-machine run
 * with -net, on Unix (net.sh) and on t-IX (tiny.sh), whose hosts give
 * the same pages, tests/net/www's.
 *)

let () =
  let c : Cap.t = Cap.boot () in
  print_string (Http.get c.net "http://example.com/hello.txt");
  print_string (Http.get c.net "https://example.com/hello.txt");
  let u : string = "http://10.0.0.1/ML" in
  print_string (Html.markdown (Http.parse u) (Http.get c.net u))
