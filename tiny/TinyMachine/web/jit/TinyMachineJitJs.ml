(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* See TinyMachineJitJs.mli *)

module M = TinyLibMachine
module U = Js_of_ocaml.Js.Unsafe
module Js = Js_of_ocaml.Js

type memory = TinyMachineCPU.memory

(* a place reached so many times is translated: making a function costs
 * more than the ARM JIT's words (the text, then the browser's parse) *)
let hot = 100
(* the blocks kept at most: past it, every one is forgotten and made
 * again when hot again, as the ARM JIT's region when full *)
let most = 32768

let made_n = ref 0
let entered_n = ref 0
let stale_n = ref 0
let flushes_n = ref 0
(* the instructions run by the blocks (a float: past 2^31) *)
let ran_n = ref 0.
let stats () = (!made_n, !entered_n, !stale_n)

(*****************************************************************************)
(* The runtime: the table of blocks and the loop, in JavaScript *)
(*****************************************************************************)

(* E's places, in JavaScript:
 *   S          an Int32Array: S[0] the pc after a run, S[1] 1 when a
 *              block left before an instruction the interpreter must do
 *   TP, TF, TL the table of blocks by physical place: its place (-1
 *              none), its function, its length. A slot is the place's
 *              word index with its bits above 2^16 folded in: by the
 *              index alone, places 256 KB apart (the same address in
 *              two programs, their bases so far apart) share a slot,
 *              and two programs running in turn reset each other's
 *              counts
 *              (officedraw.events: 46.5 to 47.8 million instructions
 *              by the blocks)
 *   HP, HC     the places counted, and how often
 *   run        the loop: from pc, k instructions at most, the window
 *              (lo, size, base), the address mask, the registers and
 *              the memory; the instructions run, the pc in S[0]
 *   miss       OCaml's: the function of the block at a physical place
 *              put in E.got, or null there (not returned: a function
 *              returned by Js.wrap_callback's is wrapped as one of
 *              OCaml's, and each call of it would go through
 *              caml_call_gen, its len lost)
 *   stale      OCaml's: a place whose block's words changed
 *   make       a block's text made a function, with div and rem *)
let runtime = {|
  var SIZE = 65536, MASK = SIZE - 1;
  var S = E.S;
  var TP = new Int32Array(SIZE).fill(-1), TF = new Array(SIZE);
  var TL = new Int32Array(SIZE);
  var HP = new Int32Array(SIZE).fill(-1), HC = new Int32Array(SIZE);
  var MIN = -2147483648;
  var div = function (a, b) {
    return b === 0 ? -1 : (a === MIN && b === -1) ? a : (a / b) | 0; };
  var rem = function (a, b) {
    return b === 0 ? a : (a === MIN && b === -1) ? 0 : (a % b) | 0; };
  E.make = function (src) {
    return (new Function("S", "div", "rem", src))(S, div, rem); };
  E.flush = function () { TP.fill(-1); TF.fill(null); HP.fill(-1); };
  E.run = function (pc, k, lo, size, base, am, R, M8, M32) {
    var ran = 0, hot = E.hot;
    S[1] = 0;
    for (;;) {
      var a = pc & am, i = (a - lo) >>> 0;
      if (i >= size) break;
      var p = base + i, s = ((p >>> 2) ^ (p >>> 16)) & MASK, f;
      if (TP[s] === p) f = TF[s];
      else {
        if (HP[s] !== p) { HP[s] = p; HC[s] = 1; break; }
        if (HC[s] < hot) { HC[s]++; break; }
        E.miss(p); f = E.got;
        if (f === null) { HC[s] = 0; break; }
        TP[s] = p; TF[s] = f; TL[s] = f.len;
      }
      if (TL[s] > k - ran) break;
      var n = f(a, p, lo, size, base, am, R, M8, M32);
      if (n < 0) {
        TP[s] = -1; HP[s] = p; HC[s] = hot; E.stale(p); break; }
      ran += n; pc = S[0];
      if (S[1]) break;
    }
    S[0] = pc;
    return ran;
  };
|}

(*****************************************************************************)
(* A block's text *)
(*****************************************************************************)

(* as the ARM JIT's: what the code does (the others leave before
 * them), what ends a block *)
let translated (i : M.instr) = match i with M.Sys _ -> false | _ -> true
let ends (i : M.instr) = match i with M.Jal _ | M.Jalr _ -> true | _ -> false
let stops (i : M.instr) = match i with M.Branch _ -> true | i -> ends i

let u (w : int32) = Int32.to_int w land 0xffffffff

(* the instructions of a block at physical p, as the ARM JIT's
 * block_of: those translated, up to an end, 64, or the memory's end
 * before top *)
let block_of (mem : memory) p top : M.instr list =
  let rec go k acc =
    let a = p + (4 * k) in
    if k >= 64 || a + 4 > top then List.rev acc
    else
      match M.decode (u (TinyMachineCPU.get32 mem a)) with
      | Some i when translated i ->
          if stops i then List.rev (i :: acc) else go (k + 1) (i :: acc)
      | _ -> List.rev acc in
  go 0 []

(* a register read (r0 reads 0), a number as JavaScript's literal.
 * opti: the text by ^ and a Buffer, not Printf, whose formats
 * js_of_ocaml interprets: officedraw.events, 1,758 blocks made, 8.1 s
 * to 7.8 s under node (the machine busy).
 * old: let r i = if i = 0 then "0" else Printf.sprintf "R[%d]" i
 *      let add fmt = Printf.bprintf b fmt in ... *)
let r i = if i = 0 then "0" else "R[" ^ string_of_int i ^ "]"
let num n = "(" ^ string_of_int n ^ ")"
let lit (v : int32) = "(" ^ Int32.to_string v ^ ")"

(* TinyMachineCPU.alu's, on two int32s *)
let alu (op : M.alu) x y =
  match op with
  | M.Add -> "(" ^ x ^ " + " ^ y ^ ") | 0"
  | M.Sub -> "(" ^ x ^ " - " ^ y ^ ") | 0"
  | M.Mul -> "Math.imul(" ^ x ^ ", " ^ y ^ ")"
  | M.Div -> "div(" ^ x ^ ", " ^ y ^ ")"
  | M.Rem -> "rem(" ^ x ^ ", " ^ y ^ ")"
  | M.And -> x ^ " & " ^ y
  | M.Or -> x ^ " | " ^ y
  | M.Xor -> x ^ " ^ " ^ y
  | M.Shl -> x ^ " << (" ^ y ^ " & 31)"
  | M.Shr -> "(" ^ x ^ " >>> (" ^ y ^ " & 31)) | 0"
  | M.Sar -> x ^ " >> (" ^ y ^ " & 31)"
  | M.Slt -> x ^ " < " ^ y ^ " ? 1 : 0"
  | M.Sltu -> "(" ^ x ^ " >>> 0) < (" ^ y ^ " >>> 0) ? 1 : 0"

(* TinyMachineCPU.compare's *)
let compare (c : M.cmp) x y =
  match c with
  | M.Eq -> x ^ " === " ^ y
  | M.Ne -> x ^ " !== " ^ y
  | M.Lt -> x ^ " < " ^ y
  | M.Ge -> x ^ " >= " ^ y
  | M.Ltu -> "(" ^ x ^ " >>> 0) < (" ^ y ^ " >>> 0)"
  | M.Geu -> "(" ^ x ^ " >>> 0) >= (" ^ y ^ " >>> 0)"

(* The function of a block, its words [words]: (a, p, lo, size, base,
 * am, R, M8, M32), a the pc (an address, masked by am), p its physical
 * place; it gives the instructions it ran and S[0] the pc after them,
 * S[1] 1 when it left before an access outside the window; -1 when its
 * words are no longer the memory's. *)
let text (words : int32 array) (instrs : M.instr list) : string =
  let b = Buffer.create 1024 in
  let add = Buffer.add_string b in
  let n = List.length instrs in
  add "return function (a, p, lo, size, base, am, R, M8, M32) {\n";
  add "var q = p >> 2, i;\n";
  add "if (";
  Array.iteri (fun k w ->
    if k > 0 then add " || ";
    add ("M32[q + " ^ string_of_int k ^ "] !== " ^ lit w)) words;
  add ") return -1;\n";
  (* the pc of instruction k, as the interpreter's m.pc: an address *)
  let pc k = "((a + " ^ string_of_int (4 * k) ^ ") & am)" in
  (* the pc at a delta from the block's, and the instructions run *)
  let leave delta ran =
    add ("S[0] = (a + " ^ num delta ^ ") & am; return " ^ string_of_int ran
         ^ ";") in
  (* an access: i its place from lo, or the block left before it *)
  let place k a off =
    add ("i = (((" ^ r a ^ " + " ^ num off ^ ") & am) - lo) >>> 0;\n");
    add ("if (i >= size) { S[0] = " ^ pc k ^ "; S[1] = 1; return "
         ^ string_of_int k ^ "; }\n") in
  let set d e =
    if d <> 0 then add ("R[" ^ string_of_int d ^ "] = " ^ e ^ ";\n") in
  List.iteri (fun k (i : M.instr) ->
    match i with
    | M.Alu (op, d, x, y) -> set d (alu op (r x) (r y))
    | M.Alui (op, d, x, imm) -> set d (alu op (r x) (lit (Int32.of_int imm)))
    | M.Lui (d, imm) -> set d (lit (Int32.shift_left (Int32.of_int imm) 16))
    | M.Load (s, d, x, off) ->
        place k x off;
        (match s with
         | M.W -> set d "M32[(base + i) >> 2]"
         | M.B -> set d "M8[base + i]")
    | M.Store (s, d, x, off) ->
        place k x off;
        (match s with
         | M.W -> add ("M32[(base + i) >> 2] = " ^ r d ^ ";\n")
         | M.B -> add ("M8[base + i] = " ^ r d ^ ";\n"))
    | M.Branch (c, d, x, off) ->
        add ("if (" ^ compare c (r d) (r x) ^ ") { ");
        leave ((4 * k) + 4 + (4 * off)) (k + 1);
        add " }\n"
    | M.Jal (d, off) ->
        set d (pc k ^ " + 4");
        leave ((4 * k) + 4 + (4 * off)) (k + 1);
        add "\n"
    | M.Jalr (d, x, off) ->
        (* the target before the link: d may be x *)
        add ("i = ((" ^ r x ^ " + " ^ num off ^ ") & am) & ~3;\n");
        set d (pc k ^ " + 4");
        add ("S[0] = i; return " ^ string_of_int (k + 1) ^ ";\n")
    | M.Sys _ -> assert false) instrs;
  (match List.rev instrs with
   | last :: _ when ends last -> ()
   | _ -> leave (4 * n) n; add "\n");
  add "};\n";
  Buffer.contents b

(*****************************************************************************)
(* The blocks *)
(*****************************************************************************)

type jit = {
  env : U.any;
  (* the functions by their words: the same words elsewhere have the
   * same function *)
  by_words : (string, U.any) Hashtbl.t;
  (* the machine the run is for: its memory, where the blocks' words
   * are read, and the top of what is memory *)
  mutable mem : memory option;
  mutable top : int;
  (* its memory and registers as JavaScript's arrays, made once *)
  mutable arrays : (U.any * U.any * U.any) option;
}

let get o name = U.get o (Js.string name)

(* the function of the block at physical p, or null *)
let block (j : jit) p : U.any =
  match j.mem with
  | None -> U.inject Js.null
  | Some mem ->
      match block_of mem p j.top with
      | [] -> U.inject Js.null
      | instrs ->
          let n = List.length instrs in
          let words =
            Array.init n (fun k -> TinyMachineCPU.get32 mem (p + (4 * k))) in
          let key = String.concat ","
              (Array.to_list (Array.map Int32.to_string words)) in
          match Hashtbl.find_opt j.by_words key with
          | Some f -> f
          | None ->
              if Hashtbl.length j.by_words >= most then begin
                incr flushes_n;
                Hashtbl.reset j.by_words;
                ignore (U.meth_call j.env "flush" [||])
              end;
              incr made_n;
              let f = U.meth_call j.env "make"
                  [| U.inject (Js.string (text words instrs)) |] in
              U.set f (Js.string "len") (U.inject n);
              Hashtbl.replace j.by_words key f;
              f

(* the data of a Bigarray, a typed array of JavaScript's *)
let data (a : 'a) : U.any = get (Obj.magic a) "data"

let arrays (j : jit) (m : TinyMachineCPU.machine) =
  match j.arrays, j.mem with
  | Some x, Some mem when mem == m.mem -> x
  | _ ->
      let u8 = data m.mem in
      let i32 = U.new_obj (get U.global "Int32Array")
          [| U.inject (get u8 "buffer"); U.inject (get u8 "byteOffset");
             U.inject (Bigarray.Array1.dim m.mem / 4) |] in
      let x = (data m.r, u8, i32) in
      j.mem <- Some m.mem; j.arrays <- Some x;
      ignore (U.meth_call j.env "flush" [||]);
      x

let run_cpu (j : jit) (m : TinyMachineCPU.machine) lo hi off top k =
  (* the window the code sees, as the ARM JIT's run_cpu: the part of
   * [lo, hi) whose addresses, off added, run below top without going
   * around memory's end, so that the code checks only lo and the size *)
  let base = TinyMachineCPU.addr (lo + off) in
  let hi = if base >= top then lo else min hi (lo + (top - base)) in
  if lo = hi then 0
  else begin
    let r, u8, i32 = arrays j m in
    j.top <- top;
    let ran : int =
      U.meth_call j.env "run"
        [| U.inject m.pc; U.inject k; U.inject lo; U.inject (hi - lo);
           U.inject base; U.inject (!TinyMachineCPU.memsize - 1);
           r; u8; i32 |] in
    if ran > 0 then begin
      incr entered_n;
      ran_n := !ran_n +. float ran;
      let s = get j.env "S" in
      m.pc <- (Obj.magic (U.get s 0) : int)
    end;
    ran
  end

let start () =
  let s = U.new_obj (get U.global "Int32Array") [| U.inject 4 |] in
  let env = U.obj [| "S", U.inject s; "hot", U.inject hot |] in
  ignore (U.fun_call
            (U.new_obj (get U.global "Function")
               [| U.inject (Js.string "E"); U.inject (Js.string runtime) |])
            [| env |]);
  let j = { env; by_words = Hashtbl.create 4096; mem = None; top = 0;
            arrays = None } in
  U.set env (Js.string "miss")
    (U.inject (Js.wrap_callback (fun p ->
       U.set env (Js.string "got") (block j p))));
  U.set env (Js.string "stale")
    (U.inject (Js.wrap_callback (fun (_ : int) -> incr stale_n)));
  TinyMachineDevices.jit :=
    Some (fun (mc : TinyMachineDevices.machine) lo hi off top k ->
        run_cpu j mc.cpu lo hi off top k);
  (* the CPU alone, for the host's speed: its whole memory the window *)
  TinyMachineDevices.jit_alone :=
    Some (fun m k ->
        let size = Bigarray.Array1.dim m.mem in
        run_cpu j m 0 size 0 size k);
  at_exit (fun () ->
    let t, e, st = stats () in
    prerr_endline (Printf.sprintf
      "tiny-machine: -jit: %d blocks, %d runs entered, %d stale, %d %s %.0f"
      t e st !flushes_n "flushes; instructions run by them" !ran_n))

(* (the page has no capability to give: the code reads only memory) *)
let attach (_ : < Cap.open_in >) ~(checked : bool) =
  if checked then
    failwith "-jit-check: the ARM JIT's (tiny-machine-jit), not the page's";
  start ()

let () = TinyMachineDevices.jit_attach := Some attach
