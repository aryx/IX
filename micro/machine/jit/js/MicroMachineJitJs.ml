(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See MicroMachineJitJs.mli *)

module U = Js_of_ocaml.Js.Unsafe
module Js = Js_of_ocaml.Js

(* a place reached so many times after a jump is translated *)
let hot = 100
(* the blocks kept at most: past it, every one is forgotten *)
let most = 32768
(* a block's instructions at most *)
let longest = 64

let made_n = ref 0
let entered_n = ref 0
let stale_n = ref 0
let ran_n = ref 0.
let stats () = (!made_n, !entered_n, !stale_n, !ran_n)

(*****************************************************************************)
(* The runtime: the table of blocks and the loop, in JavaScript *)
(*****************************************************************************)

(* E's places, in JavaScript:
 *   S          an Int32Array: S[0] 1 when the last block stopped before
 *              an instruction that is Machine.step's
 *   TP, TF, TL the table of blocks by address: its address (-1 none),
 *              its function, its length (a slot by the address's word
 *              index, its bits above 2^16 folded in)
 *   HP, HC     the places counted, and how often
 *   run        the loop: from R (the host's int array: R[1] pc, R[2]
 *              sp, R[3] fp, R[4] the stack's limit), k instructions at
 *              most, the memory's bytes and words; the instructions run
 *   miss       OCaml's: the function of the block at an address put in
 *              E.got, or null there (not returned: Js.wrap_callback
 *              would wrap a function as an OCaml closure)
 *   make       a block's text made a function, with L and W, a word
 *              loaded and stored at any address *)
let runtime = {|
  var SIZE = 65536, MASK = SIZE - 1;
  var S = E.S;
  var TP = new Int32Array(SIZE).fill(-1), TF = new Array(SIZE);
  var TL = new Int32Array(SIZE);
  var HP = new Int32Array(SIZE).fill(-1), HC = new Int32Array(SIZE);
  // Word.load's and Word.store's: little-endian, a word of 31 bits
  var L = function (M8, M32, a) {
    var v = (a & 3)
      ? M8[a] | (M8[a + 1] << 8) | (M8[a + 2] << 16) | (M8[a + 3] << 24)
      : M32[a >> 2];
    return (v << 1) >> 1; };
  var W = function (M8, M32, a, w) {
    if (a & 3) {
      M8[a] = w; M8[a + 1] = w >> 8; M8[a + 2] = w >> 16; M8[a + 3] = w >> 24;
    } else M32[a >> 2] = w; };
  E.make = function (src) {
    return (new Function("S", "L", "W", src))(S, L, W); };
  E.flush = function () { TP.fill(-1); TF.fill(null); HP.fill(-1); };
  E.run = function (R, k, M8, M32) {
    var ran = 0, hot = E.hot, size = M8.length;
    S[0] = 0;
    for (;;) {
      var pc = R[1];
      if ((pc & 3) || pc < 0 || pc > size - 4) break;
      var s = ((pc >>> 2) ^ (pc >>> 16)) & MASK, f;
      if (TP[s] === pc) f = TF[s];
      else {
        if (HP[s] !== pc) { HP[s] = pc; HC[s] = 1; break; }
        if (HC[s] < hot) { HC[s]++; break; }
        E.miss(pc); f = E.got;
        if (f === null) { HC[s] = 0; break; }
        TP[s] = pc; TF[s] = f; TL[s] = f.len;
      }
      if (TL[s] > k - ran) break;
      var n = f(R, M8, M32, size);
      if (n < 0) {
        TP[s] = -1; HP[s] = pc; HC[s] = hot; E.stale(pc); break; }
      ran += n;
      if (S[0] || E.single) break;
    }
    return ran;
  };
|}

(*****************************************************************************)
(* A block's text *)
(*****************************************************************************)

(* Machine's Word.word and Word.load, on the words of the memory *)
let word (w : int) : int = (w land 0x3fffffff) - (w land (1 lsl 30))
let load (mem : bytes) (a : int) : int =
  word (Int32.to_int (Bytes.get_int32_le mem a))

let ext = Opcode.code Opcode.Ext
let nops = List.length Opcode.all

(* An instruction: its address, opcode, operand, and the words it takes
 * (2 after an EXT), decoded as Machine.step does *)
type instr = { at : int; op : Opcode.t; x : int; words : int }

let decode (mem : bytes) (pc : int) : instr option =
  if pc < 0 || pc + 4 > Bytes.length mem then None
  else
    let w = load mem pc in
    let w, x, words =
      if w land 0xff <> ext then (w, w asr 8, 1)
      else if pc + 8 > Bytes.length mem then (ext, 0, 0)
      else
        let w2 = load mem (pc + 4) in
        (w2, word (((w asr 8) lsl 23) lor ((w2 asr 8) land 0x7fffff)), 2)
    in
    let c = w land 0xff in
    if words = 0 || c >= nops then None
    else Some { at = pc; op = Opcode.of_code c; x; words }

(* what the code does (the others are Machine.step's) *)
let translated (op : Opcode.t) : bool =
  match op with
  | Opcode.Halt | Opcode.Io | Opcode.Blit | Opcode.Fill | Opcode.Cmp
  | Opcode.Ext -> false
  | _ -> true

(* an instruction after which the block has no way on *)
let ends (op : Opcode.t) : bool =
  match op with
  | Opcode.Jump | Opcode.Jumpi | Opcode.Call | Opcode.Ret -> true
  | _ -> false

(* the instructions of the block at pc: those translated, up to an end,
 * or [longest] *)
let block_of (mem : bytes) (pc : int) : instr list =
  let rec go pc k acc =
    if k >= longest then List.rev acc
    else
      match decode mem pc with
      | Some i when translated i.op ->
          if ends i.op then List.rev (i :: acc)
          else go (pc + (4 * i.words)) (k + 1) (i :: acc)
      | _ -> List.rev acc in
  go pc 0 []

let num (n : int) : string = "(" ^ string_of_int n ^ ")"

(* the pops and pushes of an instruction, checked before it: the stack's
 * words read in memory, the last push at the limit or above *)
let pops (i : instr) : int =
  match i.op with
  | Opcode.Setlocal | Opcode.Setglobal | Opcode.Load | Opcode.Neg
  | Opcode.Jumpz | Opcode.Jumpnz | Opcode.Jumpi | Opcode.Ret
  | Opcode.Setsp | Opcode.Setfp -> 1
  | Opcode.Store | Opcode.Loadx | Opcode.Loadb -> 2
  | Opcode.Storex | Opcode.Storeb -> 3
  | Opcode.Add | Opcode.Sub | Opcode.Mul | Opcode.Div | Opcode.Mod
  | Opcode.And | Opcode.Or | Opcode.Xor | Opcode.Lsl | Opcode.Lsr
  | Opcode.Asr | Opcode.Eq | Opcode.Ne | Opcode.Lt | Opcode.Le
  | Opcode.Gt | Opcode.Ge -> if i.x <> 0 then 1 else 2
  | Opcode.Call -> if i.x <> 0 then 0 else 1
  | _ -> 0

let pushes (i : instr) : int =
  match i.op with
  | Opcode.Const | Opcode.Local | Opcode.Global | Opcode.Dup
  | Opcode.Load | Opcode.Loadx | Opcode.Loadb | Opcode.Neg | Opcode.Call
  | Opcode.Enter | Opcode.Sp | Opcode.Fp
  | Opcode.Add | Opcode.Sub | Opcode.Mul | Opcode.Div | Opcode.Mod
  | Opcode.And | Opcode.Or | Opcode.Xor | Opcode.Lsl | Opcode.Lsr
  | Opcode.Asr | Opcode.Eq | Opcode.Ne | Opcode.Lt | Opcode.Le
  | Opcode.Gt | Opcode.Ge -> 1
  | _ -> 0

(* Machine.binary's, on two words a and b, as js_of_ocaml compiles it:
 * Word.word is (v << 1) >> 1 on 32 bits *)
let binary (op : Opcode.t) : string =
  let w e = "((" ^ e ^ ") << 1) >> 1" in
  match op with
  | Opcode.Add -> w "(a + b) | 0"
  | Opcode.Sub -> w "(a - b) | 0"
  | Opcode.Mul -> w "Math.imul(a, b)"
  | Opcode.Div -> w "(a / b) | 0"
  | Opcode.Mod -> w "a % b"
  | Opcode.And -> "a & b"
  | Opcode.Or -> "a | b"
  | Opcode.Xor -> "a ^ b"
  | Opcode.Lsl -> w "a << b"
  | Opcode.Lsr -> w "((a & 0x3fffffff) | (a & 0x40000000)) >>> b"
  | Opcode.Asr -> "a >> b"
  | Opcode.Eq -> "a === b ? 1 : 0"
  | Opcode.Ne -> "a !== b ? 1 : 0"
  | Opcode.Lt -> "a < b ? 1 : 0"
  | Opcode.Le -> "a <= b ? 1 : 0"
  | Opcode.Gt -> "a > b ? 1 : 0"
  | _ -> "a >= b ? 1 : 0"

(* The function of a block, its words from [first], [n] of them:
 * (R, M8, M32, size); it gives the instructions it ran, R's pc, sp and
 * fp as after them; S[0] 1 when it stopped before an instruction that
 * is Machine.step's; -1 when its words are no longer the memory's. *)
let text (mem : bytes) (first : int) (n : int) (instrs : instr list) :
    string =
  let b = Buffer.create 2048 in
  let add = Buffer.add_string b in
  add "return function (R, M8, M32, size) {\n";
  add "var p = R[1], sp = R[2], fp = R[3], lim = R[4], q = p >> 2;\n";
  add "var a, b, c, v;\n";
  add "if (";
  for k = 0 to n - 1 do
    if k > 0 then add " || ";
    add ("M32[q + " ^ string_of_int k ^ "] !== "
         ^ num (Int32.to_int (Bytes.get_int32_le mem (first + (4 * k)))))
  done;
  add ") return -1;\n";
  (* an address of the block's, from its start p: the function is
   * every place's with its words (a CALL's return address, where it
   * stops); a jump's target, the operand, is an address *)
  let here (a : int) : string =
    "((p + " ^ string_of_int (a - first) ^ ") | 0)" in
  (* the registers back, the instructions run: before instruction k at
   * pc (by Machine.step, stopped), or after it, on at pc *)
  let back pc ran stopped =
    "{ R[1] = " ^ pc ^ "; R[2] = sp; R[3] = fp;"
    ^ (if stopped then " S[0] = 1;" else "")
    ^ " return " ^ string_of_int ran ^ "; }" in
  let leave k (i : instr) = back (here i.at) k true in
  (* the checks before an instruction: its pops in memory, its pushes
   * above the limit; an address a word's or a byte's *)
  let checks k (i : instr) =
    let np = pops i and nq = pushes i in
    if np > 0 then
      add ("if ((sp >>> 0) > size - " ^ string_of_int (4 * np) ^ ") "
           ^ leave k i ^ "\n")
    else if nq > 0 then add ("if (sp > size) " ^ leave k i ^ "\n");
    if nq > 0 then
      add ("if (((sp + " ^ string_of_int (4 * (np - nq)) ^ ") | 0) < lim) "
           ^ leave k i ^ "\n") in
  let word_at k i e =
    add ("a = " ^ e ^ "; if ((a >>> 0) > size - 4) " ^ leave k i ^ "\n") in
  let byte_at k i e =
    add ("a = " ^ e ^ "; if ((a >>> 0) >= size) " ^ leave k i ^ "\n") in
  (* opti: the values this block pushed, kept in locals (t0, t1...),
   * the top first: a pop of one reads its local, not memory. A push
   * still writes memory, which stays exact; a write anywhere else, or
   * sp changed otherwise, forgets them all, since it may be one of
   * their words. web_bench.sh's run under node: 23.1 s to 19.7 s,
   * the loads and stores from 20% of its profile to 2%.
   * old: let top j = "L(M8, M32, sp + 4j)", let push e = "v = e;
   *      sp = (sp - 4) | 0; W(M8, M32, sp, v);" *)
  let kept : string list ref = ref [] and locals = ref 0 in
  let forget () = kept := [] in
  (* the stack's top words, before the pops: top 0, under it 1... *)
  let top j =
    match List.nth_opt !kept j with
    | Some t -> t
    | None ->
        "L(M8, M32, "
        ^ (if j = 0 then "sp" else "sp + " ^ string_of_int (4 * j)) ^ ")" in
  let rec dropped n l =
    if n = 0 then l else match l with [] -> [] | _ :: r -> dropped (n - 1) r in
  let drop np =
    if np > 0 then begin
      kept := dropped np !kept;
      add ("sp = (sp + " ^ string_of_int (4 * np) ^ ") | 0;\n")
    end in
  (* (W's aligned case written here: the pushes are most of the
   * stores) *)
  let push e =
    let t = "t" ^ string_of_int !locals in
    incr locals;
    add ("var " ^ t ^ " = " ^ e ^ "; sp = (sp - 4) | 0; if (sp & 3) "
         ^ "W(M8, M32, sp, " ^ t ^ "); else M32[sp >> 2] = " ^ t ^ ";\n");
    kept := t :: !kept in
  let ran = ref 0 in
  List.iteri (fun k (i : instr) ->
    ran := k + 1;
    let next = i.at + (4 * i.words) in
    checks k i;
    match i.op with
    | Opcode.Const -> push (num i.x)
    | Opcode.Local ->
        word_at k i ("(fp - " ^ num (4 * (i.x + 1)) ^ ") | 0");
        push "L(M8, M32, a)"
    | Opcode.Setlocal ->
        word_at k i ("(fp - " ^ num (4 * (i.x + 1)) ^ ") | 0");
        add ("v = " ^ top 0 ^ ";\n"); drop 1;
        add "W(M8, M32, a, v);\n"; forget ()
    | Opcode.Global ->
        word_at k i (num i.x);
        push "L(M8, M32, a)"
    | Opcode.Setglobal ->
        word_at k i (num i.x);
        add ("v = " ^ top 0 ^ ";\n"); drop 1;
        add "W(M8, M32, a, v);\n"; forget ()
    | Opcode.Pop ->
        if i.x >= 0 then kept := dropped i.x !kept else forget ();
        add ("sp = (sp + " ^ num (4 * i.x) ^ ") | 0;\n")
    | Opcode.Dup ->
        word_at k i "sp";
        push "L(M8, M32, a)"
    | Opcode.Load ->
        word_at k i ("(" ^ top 0 ^ " + " ^ num i.x ^ ") | 0");
        drop 1; push "L(M8, M32, a)"
    | Opcode.Store ->
        word_at k i ("(" ^ top 1 ^ " + " ^ num i.x ^ ") | 0");
        add ("v = " ^ top 0 ^ ";\n"); drop 2;
        add "W(M8, M32, a, v);\n"; forget ()
    | Opcode.Loadx ->
        word_at k i ("(((" ^ top 1 ^ " + ((4 * " ^ top 0 ^ ") | 0)) | 0) + "
                     ^ num i.x ^ ") | 0");
        drop 2; push "L(M8, M32, a)"
    | Opcode.Storex ->
        word_at k i ("(((" ^ top 2 ^ " + ((4 * " ^ top 1 ^ ") | 0)) | 0) + "
                     ^ num i.x ^ ") | 0");
        add ("v = " ^ top 0 ^ ";\n"); drop 3;
        add "W(M8, M32, a, v);\n"; forget ()
    | Opcode.Loadb ->
        byte_at k i ("(((" ^ top 1 ^ " + " ^ top 0 ^ ") | 0) + "
                     ^ num i.x ^ ") | 0");
        drop 2; push "M8[a]"
    | Opcode.Storeb ->
        byte_at k i ("(((" ^ top 2 ^ " + " ^ top 1 ^ ") | 0) + "
                     ^ num i.x ^ ") | 0");
        add ("M8[a] = " ^ top 0 ^ ";\n"); drop 3; forget ()
    | Opcode.Add | Opcode.Sub | Opcode.Mul | Opcode.Div | Opcode.Mod
    | Opcode.And | Opcode.Or | Opcode.Xor | Opcode.Lsl | Opcode.Lsr
    | Opcode.Asr | Opcode.Eq | Opcode.Ne | Opcode.Lt | Opcode.Le
    | Opcode.Gt | Opcode.Ge ->
        if i.x <> 0 then begin
          add ("b = " ^ num i.x ^ "; a = " ^ top 0 ^ ";\n"); drop 1
        end else begin
          add ("b = " ^ top 0 ^ "; a = " ^ top 1 ^ ";\n");
          (match i.op with
           | Opcode.Div | Opcode.Mod ->
               add ("if (b === 0) " ^ leave k i ^ "\n")
           | _ -> ());
          drop 2
        end;
        push (binary i.op)
    | Opcode.Neg ->
        add ("a = " ^ top 0 ^ ";\n"); drop 1;
        push "((-a | 0) << 1) >> 1"
    | Opcode.Jump -> add (back (num i.x) !ran false ^ "\n")
    | Opcode.Jumpz | Opcode.Jumpnz ->
        add ("v = " ^ top 0 ^ ";\n"); drop 1;
        add ("if (v " ^ (if i.op = Opcode.Jumpz then "===" else "!==")
             ^ " 0) " ^ back (num i.x) !ran false ^ "\n")
    | Opcode.Jumpi ->
        add ("v = " ^ top 0 ^ ";\n"); drop 1;
        add ("R[1] = v; R[2] = sp; R[3] = fp; return " ^ string_of_int !ran
             ^ ";\n")
    | Opcode.Call ->
        if i.x <> 0 then add ("c = " ^ num i.x ^ ";\n")
        else begin add ("c = " ^ top 0 ^ ";\n"); drop 1 end;
        push (here next);
        add ("R[1] = c; R[2] = sp; R[3] = fp; return " ^ string_of_int !ran
             ^ ";\n")
    | Opcode.Ret ->
        add ("c = " ^ top 0 ^ ";\n"); drop 1;
        add ("sp = (sp + " ^ num (4 * i.x) ^ ") | 0;\n");
        add ("R[1] = c; R[2] = sp; R[3] = fp; return " ^ string_of_int !ran
             ^ ";\n")
    | Opcode.Enter -> push "fp"; add "fp = sp;\n"
    | Opcode.Leave ->
        word_at k i "fp";
        add "sp = fp; fp = L(M8, M32, sp); sp = (sp + 4) | 0;\n";
        forget ()
    | Opcode.Sp -> push "sp"
    | Opcode.Setsp -> add ("v = " ^ top 0 ^ "; sp = v;\n"); forget ()
    | Opcode.Fp -> push "fp"
    | Opcode.Setfp -> add ("v = " ^ top 0 ^ ";\n"); drop 1; add "fp = v;\n"
    | Opcode.Halt | Opcode.Io | Opcode.Blit | Opcode.Fill | Opcode.Cmp
    | Opcode.Ext -> assert false) instrs;
  (* the block's end without a jump: at the next instruction, stopped
   * if it is Machine.step's *)
  (match List.rev instrs with
   | last :: _ when ends last.op -> ()
   | last :: _ ->
       let next = last.at + (4 * last.words) in
       let stopped =
         List.length instrs < longest
         && (match decode mem next with
             | Some i -> not (translated i.op)
             | None -> true) in
       add (back (here next) !ran stopped ^ "\n")
   | [] -> ());
  add "};\n";
  Buffer.contents b

(*****************************************************************************)
(* The blocks *)
(*****************************************************************************)

type jit = {
  env : U.any;
  by_words : (string, U.any) Hashtbl.t;
  mutable mem : bytes;
  (* the memory's bytes, and its words on the same buffer *)
  mutable m8 : U.any;
  mutable m32 : U.any;
}

let get o name = U.get o (Js.string name)

(* the function of the block at pc, or null *)
let block (j : jit) (pc : int) : U.any =
  match block_of j.mem pc with
  | [] -> U.inject Js.null
  | instrs ->
      let n = List.fold_left (fun n (i : instr) -> n + i.words) 0 instrs in
      let key = Bytes.sub_string j.mem pc (4 * n) in
      match Hashtbl.find_opt j.by_words key with
      | Some f -> f
      | None ->
          if Hashtbl.length j.by_words >= most then begin
            Hashtbl.reset j.by_words;
            ignore (U.meth_call j.env "flush" [||])
          end;
          incr made_n;
          let f = U.meth_call j.env "make"
              [| U.inject (Js.string (text j.mem pc n instrs)) |] in
          U.set f (Js.string "len") (U.inject (List.length instrs));
          Hashtbl.replace j.by_words key f;
          f

let the_jit : jit option ref = ref None

(* -check's: one block a run, and the block at an address listed *)
let single = ref false

let listing (mem : bytes) (pc : int) : string =
  String.concat "" (List.map (fun (i : instr) ->
    Printf.sprintf "  %d: %s %d\n" i.at (Opcode.name i.op) i.x)
    (block_of mem pc))

let start () =
  match Sys.backend_type with
  | Sys.Native | Sys.Bytecode -> false
  | Sys.Other _ ->
      let s = U.new_obj (get U.global "Int32Array") [| U.inject 4 |] in
      let env = U.obj [| "S", U.inject s; "hot", U.inject hot |] in
      ignore (U.fun_call
                (U.new_obj (get U.global "Function")
                   [| U.inject (Js.string "E"); U.inject (Js.string runtime) |])
                [| env |]);
      let j = { env; by_words = Hashtbl.create 4096; mem = Bytes.empty;
                m8 = U.inject Js.null; m32 = U.inject Js.null } in
      U.set env (Js.string "miss")
        (U.inject (Js.wrap_callback (fun pc ->
           U.set env (Js.string "got") (block j pc))));
      U.set env (Js.string "stale")
        (U.inject (Js.wrap_callback (fun (_ : int) -> incr stale_n)));
      the_jit := Some j;
      true

(* the memory's arrays: its bytes are a Uint8Array once written to
 * (js_of_ocaml's MlBytes; to_uint8Array shares it, and makes it one if
 * it is not); its words a view of the same buffer *)
let arrays (j : jit) (mem : bytes) =
  let m8 : U.any =
    Obj.magic (Js_of_ocaml.Typed_array.Bytes.to_uint8Array mem) in
  if mem != j.mem || m8 != j.m8 then begin
    if mem != j.mem then begin
      Hashtbl.reset j.by_words;
      ignore (U.meth_call j.env "flush" [||])
    end;
    j.mem <- mem; j.m8 <- m8;
    j.m32 <- U.new_obj (get U.global "Int32Array")
        [| U.inject (get m8 "buffer"); U.inject (get m8 "byteOffset");
           U.inject (Bytes.length mem / 4) |]
  end

let run (mem : bytes) (regs : int array) (k : int) : int =
  match !the_jit with
  | None -> 0
  | Some j ->
      arrays j mem;
      U.set j.env (Js.string "single") (U.inject (Js.bool !single));
      let ran : int =
        U.meth_call j.env "run"
          [| U.inject regs; U.inject k; j.m8; j.m32 |] in
      if ran > 0 then begin
        incr entered_n;
        ran_n := !ran_n +. float ran
      end;
      ran
