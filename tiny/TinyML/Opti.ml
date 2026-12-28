(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See Opti.mli *)
module M = TinyLibMachine

(*****************************************************************************)
(* The switches *)
(*****************************************************************************)

let passes = [ "funs"; "known"; "static"; "erase"; "alloc"; "index"; "switch"; "branch"; "inline";
  "apply"; "shift";
  "tuple" ]
let enabled : string list ref = ref []
let on (name : string) : bool = List.mem name !enabled

let select (o : string) : bool =
  match o with
  | "3" -> enabled := passes; true
  | "0" -> enabled := []; true
  | _ when List.mem o passes ->
      if not (on o) then enabled := o :: !enabled;
      true
  | _ -> false

(*****************************************************************************)
(* funs: on the tree *)
(*****************************************************************************)

(* fun x -> function ..., one function of both, as OCaml makes it: not a
 * closure allocated at each call of the first (old: in Parser's
 * fun_of, always) *)
let rec expr (e : Tree.expr) : Tree.expr =
  let cases cs = List.map (fun (p, g, b) -> p, Option.map expr g, expr b) cs
  and fields fs = List.map (fun (l, e) -> l, expr e) fs in
  match e with
  | Tree.Const _ | Tree.Var _ -> e
  | Tree.Fun (names, body) -> (
      match expr body with
      | Tree.Fun (more, body)
        when List.length names + List.length more <= 10
             && not (List.exists (fun x -> List.mem x names) more) ->
          Tree.Fun (names @ more, body)
      | body -> Tree.Fun (names, body))
  | Tree.Con (c, es) -> Tree.Con (c, List.map expr es)
  | Tree.Tuple es -> Tree.Tuple (List.map expr es)
  | Tree.App (f, es) -> Tree.App (expr f, List.map expr es)
  | Tree.Let (r, bs, b) ->
      Tree.Let (r, List.map (fun (p, e) -> p, expr e) bs, expr b)
  | Tree.Match (e, cs) -> Tree.Match (expr e, cases cs)
  | Tree.Try (e, cs) -> Tree.Try (expr e, cases cs)
  | Tree.If (a, b, c) -> Tree.If (expr a, expr b, expr c)
  | Tree.Seq (a, b) -> Tree.Seq (expr a, expr b)
  | Tree.While (a, b) -> Tree.While (expr a, expr b)
  | Tree.For (x, a, b, up, body) -> Tree.For (x, expr a, expr b, up, expr body)
  | Tree.Record (fs, order) -> Tree.Record (fields fs, order)
  | Tree.With (e, fs, idxs, n) -> Tree.With (expr e, fields fs, idxs, n)
  | Tree.Dot (e, l, i) -> Tree.Dot (expr e, l, i)
  | Tree.SetDot (e, l, i, v) -> Tree.SetDot (expr e, l, i, expr v)
  | Tree.Annot (e, t) -> Tree.Annot (expr e, t)

let funs (items : (Tree.item * int) list) : (Tree.item * int) list =
  if not (on "funs") then items
  else
    List.map (fun (it, l) ->
        match it with
        | Tree.ILet (r, bs) ->
            Tree.ILet (r, List.map (fun (p, e) -> p, expr e) bs), l
        | _ -> it, l)
      items

(*****************************************************************************)
(* erase: decided on the types, made by Compile *)
(*****************************************************************************)

(* the unit's toplevel functions' erased parameters, by the function's
 * list of parameters' names (the same list, ==, that Compile meets)
 * (old: in Types, always) *)
let erased : (string list * bool list) list ref = ref []

let start_unit () = erased := []

let erasure (it : Tree.item) (added : (string * Tree.ty) list) =
  if on "erase" then
    match it with
    | Tree.ILet (_, bs) ->
        List.iter (fun (p, e) ->
            match p, e with
            | Tree.PVar x, Tree.Fun (xs, _) -> (
                match List.assoc_opt x added with
                | Some t ->
                    let l = Types.erased_params (List.length xs) t in
                    if l <> [] then erased := (xs, l) :: !erased
                | None -> ())
            | _ -> ()) bs
    | _ -> ()

let erased_of (xs : string list) : bool list =
  match List.find_opt (fun (ys, _) -> ys == xs) !erased with
  | Some (_, l) -> l
  | None -> []

let erasing_entry lab n (er : bool list) : Machine.ir list =
  List.filter_map (fun i ->
      if List.nth er (i - 1) then None else Some (Machine.Get i))
    (List.init n (fun k -> n - k))
  @ [ Machine.Get 0;
      Machine.Call (Machine.Direct lab, Types.passed n er, true) ]

(*****************************************************************************)
(* alloc and index: in the lowering *)
(*****************************************************************************)

let emit = Machine.emit and ins = Machine.ins and lab = Machine.lab
and label = Machine.label
let r13 = Machine.r13 and lr = Machine.lr and vsp = Machine.vsp
and sp = Machine.sp

(* A block of n fields, in r13, the stack's registers kept. The block
 * is taken from the heap here, by the runtime's ml_heap (ml.c): its
 * next word moved past the block, the header written. ml_alloc is
 * called only when a stack is past its limit or the block does not
 * fit, to say the overflow or to collect. ml_alloc, called for every
 * block, was 14% of make self's instructions (plan_tiny_self_speed.md,
 * step 4), and its call spilled the stack's registers and read them
 * back.
 *
 * old: Machine.alloc_c(), always (now -O0's). *)
let alloc (st : Machine.state) tag n =
  if n > 1000 then Machine.alloc_c st tag n
  else begin
    let slow = label () and done_ = label () in
    emit st (M.La (lr, "ml_heap"));
    ins st (M.Load (M.W, r13, lr, 8));
    emit st (M.Branch_to (M.Ltu, r13, vsp, lab slow));
    ins st (M.Load (M.W, r13, lr, 12));
    emit st (M.Branch_to (M.Ltu, sp, r13, lab slow));
    ins st (M.Load (M.W, r13, lr, 0));
    ins st (M.Alui (M.Add, r13, r13, 4 * (n + 1)));
    ins st (M.Load (M.W, lr, lr, 4));
    emit st (M.Branch_to (M.Ltu, lr, r13, lab slow));
    emit st (M.La (lr, "ml_heap"));
    ins st (M.Store (M.W, r13, lr, 0));
    ins st (M.Alui (M.Add, r13, r13, -4 * n));
    emit st (M.Li (lr, Int32.of_int ((n lsl 10) lor tag)));
    ins st (M.Store (M.W, lr, r13, -4));
    emit st (M.Jump (lab done_));
    emit st (M.label (lab slow));
    Machine.alloc_c st tag n;
    emit st (M.label (lab done_))
  end

(* A string's length and its bytes are read inline rather than by a
 * call of the runtime: a call for each byte was a quarter of the time
 * a browser took to read a page (plan_tiny_browser.md, section 12).
 * The length comes from the block's header and its last byte, as in
 * runtime/ml/ml.c's length. Only r13 and lr are free here (lr
 * is saved by the prologue). *)

(* the length of the string in register s, untagged, into r13; lr used *)
let length_of (st : Machine.state) s =
  ins st (M.Load (M.W, r13, s, -4));
  ins st (M.Alui (M.Shr, r13, r13, 10));
  ins st (M.Alui (M.Shl, r13, r13, 2));
  ins st (M.Alu (M.Add, lr, s, r13));
  ins st (M.Load (M.B, lr, lr, -1));
  ins st (M.Alu (M.Sub, r13, r13, lr));
  ins st (M.Alui (M.Add, r13, r13, -1))

let string_length (st : Machine.state) =
  length_of st st.msp;
  emit st (M.Mov (st.msp, r13));
  Machine.tag_int st st.msp

(* s.[i]: s is on top of the stack, i below it, and the byte takes i's
 * register. The index is checked against the length; only an index out
 * of bounds calls ml_string_get, which reports the error. *)
let string_get (st : Machine.state) =
  let s = st.msp and i = st.msp - 1 in
  let slow = label () and done_ = label () in
  length_of st s;
  ins st (M.Alui (M.Sar, lr, i, 1));
  emit st (M.Branch_to (M.Geu, lr, r13, lab slow));
  ins st (M.Alu (M.Add, lr, s, lr));
  ins st (M.Load (M.B, i, lr, 0));
  Machine.tag_int st i;
  emit st (M.Jump (lab done_));
  emit st (M.label (lab slow));
  Machine.call_c st "ml_string_get" 2;
  emit st (M.label (lab done_))

(* Bytes.set b i c as s.[i]: b on top, i below it, c below i, and ()
 * in c's register. The call of ml_bytes_set, with length and wosize,
 * was four for each word micro-machine stores on t-IX
 * (micro/docs/plans/done/plan_micro_under_tiny.md, D4). *)
let bytes_set (st : Machine.state) =
  let s = st.msp and i = st.msp - 1 and c = st.msp - 2 in
  let slow = label () and done_ = label () in
  length_of st s;
  ins st (M.Alui (M.Sar, lr, i, 1));
  emit st (M.Branch_to (M.Geu, lr, r13, lab slow));
  ins st (M.Alu (M.Add, lr, s, lr));
  ins st (M.Alui (M.Sar, c, c, 1));
  ins st (M.Store (M.B, c, lr, 0));
  emit st (M.Li (c, Int32.one));
  emit st (M.Jump (lab done_));
  emit st (M.label (lab slow));
  Machine.call_c st "ml_bytes_set" 3;
  emit st (M.label (lab done_))

(* ml_bytes_get_word and set_word, a word of bytes (runtime/ml/ml.c,
 * externals of micro/machine/hosts/tix/MachineWord.ml), as one load or store, when
 * i+3 is below the length and i a multiple of 4 (tiny-cpu ignores a word
 * address's low bits): i+3 in lr, which fails the first test when i is far
 * negative and the second when i is -1, -2 or -3. Else the runtime's
 * call, byte by byte, or the error. micro-machine's words, read and
 * written byte by byte, were 65% of its instructions on t-IX. The
 * unsafe ones, whose caller checked i (micro-machine's get and set,
 * as OCaml's %caml_bytes_get32u), test only that i is a multiple of 4:
 * the length was 13 of get's 55 instructions. *)
let word_at (st : Machine.state) s i slow checked =
  if checked then length_of st s;
  ins st (M.Alui (M.Sar, lr, i, 1));
  ins st (M.Alui (M.Add, lr, lr, 3));
  if checked then emit st (M.Branch_to (M.Geu, lr, r13, lab slow));
  ins st (M.Alui (M.And, r13, lr, 3));
  ins st (M.Alui (M.Xor, r13, r13, 3));
  emit st (M.Branch_to (M.Ne, r13, 0, lab slow));
  ins st (M.Alu (M.Add, lr, s, lr))

let get_word (st : Machine.state) checked =
  let s = st.msp and i = st.msp - 1 in
  let slow = label () and done_ = label () in
  word_at st s i slow checked;
  ins st (M.Load (M.W, i, lr, -3));
  Machine.tag_int st i;
  emit st (M.Jump (lab done_));
  emit st (M.label (lab slow));
  Machine.call_c st "ml_bytes_get_word" 2;
  emit st (M.label (lab done_))

let set_word (st : Machine.state) checked =
  let s = st.msp and i = st.msp - 1 and w = st.msp - 2 in
  let slow = label () and done_ = label () in
  word_at st s i slow checked;
  ins st (M.Alui (M.Sar, w, w, 1));
  ins st (M.Store (M.W, w, lr, -3));
  emit st (M.Li (w, Int32.one));
  emit st (M.Jump (lab done_));
  emit st (M.label (lab slow));
  Machine.call_c st "ml_bytes_set_word" 3;
  emit st (M.label (lab done_))

(* a.(i) and a.(i) <- v inline too, the index checked against the
 * block's size in its header (runtime/ml/ml.c's index): the calls of
 * ml_array_get and ml_array_set, with index and wosize, were half of
 * quicksort's instructions (6.0 times ocamlopt's time, translated by
 * tiny-arm64, languages/ml/tests/speed.sh). As string_get: a on top,
 * i below it (v below i for a set), the result in the lowest's
 * register; out of bounds, the runtime's call reports the error. *)

(* the index in register i, untagged, into lr, then the jump to slow
 * if it is not below a's size, read into r13 *)
let index (st : Machine.state) a i slow =
  ins st (M.Load (M.W, r13, a, -4));
  ins st (M.Alui (M.Shr, r13, r13, 10));
  ins st (M.Alui (M.Sar, lr, i, 1));
  emit st (M.Branch_to (M.Geu, lr, r13, lab slow));
  ins st (M.Alui (M.Shl, lr, lr, 2));
  ins st (M.Alu (M.Add, lr, a, lr))

(* Array.length a, its header's size, as the runtime's wosize (a call of
 * ml_array_length was 15 instructions of micro-machine's step) *)
let array_length (st : Machine.state) =
  let a = st.msp in
  ins st (M.Load (M.W, a, a, -4));
  ins st (M.Alui (M.Shr, a, a, 10));
  Machine.tag_int st a

let array_get (st : Machine.state) =
  let a = st.msp and i = st.msp - 1 in
  let slow = label () and done_ = label () in
  index st a i slow;
  ins st (M.Load (M.W, i, lr, 0));
  emit st (M.Jump (lab done_));
  emit st (M.label (lab slow));
  Machine.call_c st "ml_array_get" 2;
  emit st (M.label (lab done_))

let array_set (st : Machine.state) =
  let a = st.msp and i = st.msp - 1 and v = st.msp - 2 in
  let slow = label () and done_ = label () in
  index st a i slow;
  ins st (M.Store (M.W, v, lr, 0));
  emit st (M.Li (v, Int32.one));
  emit st (M.Jump (lab done_));
  emit st (M.label (lab slow));
  Machine.call_c st "ml_array_set" 3;
  emit st (M.label (lab done_))

(*****************************************************************************)
(* branch: on a function's code *)
(*****************************************************************************)

let negate (r : Machine.rel) : Machine.rel =
  match r with
  | Machine.Eq -> Machine.Ne
  | Machine.Ne -> Machine.Eq
  | Machine.Lt -> Machine.Ge
  | Machine.Ge -> Machine.Lt
  | Machine.Gt -> Machine.Le
  | Machine.Le -> Machine.Gt

(* a comparison then a jump on its bool, one jump on the comparison; a
 * jump on not b, one on b *)
let branches (code : Machine.ir list) : Machine.ir list =
  let rec go acc code =
    match code with
    | Machine.Op (Machine.Cmp r) :: Machine.Jz l :: rest ->
        go (Machine.Jrel (negate r, l) :: acc) rest
    | Machine.Op (Machine.Cmp r) :: Machine.Jnz l :: rest ->
        go (Machine.Jrel (r, l) :: acc) rest
    | Machine.Op Machine.Not :: Machine.Jz l :: rest -> go acc (Machine.Jnz l :: rest)
    | Machine.Op Machine.Not :: Machine.Jnz l :: rest -> go acc (Machine.Jz l :: rest)
    | i :: rest -> go (i :: acc) rest
    | [] -> List.rev acc
  in
  if on "branch" then go [] code else code

let instruction (st : Machine.state) (i : Machine.ir) =
  match i with
  | _ when st.mdead -> Machine.instruction st i
  | Machine.Alloc (tag, n) when on "alloc" ->
      alloc st tag n; Machine.filled st n
  | Machine.Blank (tag, n) when on "alloc" ->
      alloc st tag n; Machine.blanked st n
  | Machine.CallC ("ml_string_length", 1) when on "index" -> string_length st
  | Machine.CallC ("ml_string_get", 2) when on "index" -> string_get st
  | Machine.CallC ("ml_bytes_set", 3) when on "index" -> bytes_set st
  | Machine.CallC ("ml_bytes_get_word", 2) when on "index" -> get_word st true
  | Machine.CallC ("ml_bytes_set_word", 3) when on "index" -> set_word st true
  | Machine.CallC ("ml_bytes_unsafe_get_word", 2) when on "index" ->
      get_word st false
  | Machine.CallC ("ml_bytes_unsafe_set_word", 3) when on "index" ->
      set_word st false
  | Machine.CallC ("ml_array_length", 1) when on "index" -> array_length st
  | Machine.CallC ("ml_array_get", 2) when on "index" -> array_get st
  | Machine.CallC ("ml_array_set", 3) when on "index" -> array_set st
  | _ -> Machine.instruction st i
