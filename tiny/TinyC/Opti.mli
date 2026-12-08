(* tiny-cc's optimizations, each switchable: -O3 all of them (tiny/'s
 * Buildfiles' CCOPT), -O<name> one, -O0 none, the default. Without them
 * tiny-cc is its simple compiler, TinyC.mli's example: every variable
 * in memory, every constant loaded, every value on the stack machine's
 * registers. They are gathered here, as tiny-ml's TinyML/Opti and
 * mini-cc's languages/c/opti/: one is a pass on Lower's code, the
 * others decisions that Machine asks for, where it makes the code
 * (Machine's state, the slots' aliases, stays Machine's).
 *
 * - unused: a value dropped does not need what only computed it from
 *   the value below with a constant (x++ as a statement: x += 1, then
 *   - 1, then dropped). A pass on Lower's code.
 * - regs: the function's scalar variables (Lower.lower_function()'s)
 *   in the registers its stack machine never reaches, the heaviest
 *   first (registers()), after a first run that tells how deep it goes.
 * - alias: a slot of the stack reads a variable's register in place,
 *   not a copy (Machine's src and fix).
 * - imm: a constant is an operation's immediate, loaded only for
 *   another use (immediate()).
 * - udiv: an unsigned / or % by a power of two up to 65536 is a shift
 *   or an and, not a call of the runtime's __udivmod, since TinyCPU
 *   divides signed only (T22 of notes_tiny_opti_inventory.md:
 *   CompCert's benchmarks from 3.62 to 1.99 times gcc -O3's time).
 * - fuse: an instruction writes the variable's register a Set gives
 *   its value to, and a copy into a slot that is dropped goes (fused(),
 *   dropped_copy()).
 *
 * Machine.ml's header follows a byte copy loop through them: 31
 * instructions a byte at -O0, 23 with regs, 20 with alias, 13 with imm
 * and unused, 11 with fuse (self-quick 59.2 s to 39.8 s). And udiv:
 *
 *     unsigned g(unsigned i) { return i / 32 + i % 32; }
 *
 *     -O0: li r2, 32; stw r1, -4(sp); stw r2, -8(sp); call __udivmod
 *          ... the same again for the %
 *     -O3: shri r1, r4, 5; andi r2, r4, 31; add r1, r1, r2
 *
 * Objects compiled with and without them link together: the calling
 * convention is the same (every argument in memory, the result in r13).
 *)

(* The optimizations' names, in the order above; the ones on. *)
val passes : string list
val enabled : string list ref

(* [on name]: whether the optimization is on. [select o]: -O<o> taken,
 * 3 all of them, 0 none, a name that one too; false if o is none of
 * them. *)
val on : string -> bool
val select : string -> bool

(* unused: the code, what only computed a dropped value left out *)
val computed : Lower.ir list -> Lower.ir list
val unused : Lower.ir list -> Lower.ir list

(* regs: [registers deepest vars], the variables kept in registers, each
 * its register and its type ([] when regs is off); deepest, the first
 * run's depth, run only then *)
val registers :
  (unit -> int) -> (Tree.place * (Types.ty * int)) list ->
  (Tree.place * (int * Types.ty)) list

(* imm and udiv: [immediate o u c], when the operand is the constant c
 * (None: it is not one, or imm is off), the instruction and its
 * immediate; u for an unsigned operation *)
val immediate :
  Tree.binop -> bool -> int32 option -> (TinyLibMachine.alu * int) option

(* fuse: [fused last v r size], the last line made to write r, the
 * variable's register, rather than v, for a Set of a word; [dropped_copy
 * last top]: the last line copies into the slot top, dropped now *)
val fused :
  TinyLibMachine.line option -> int -> int -> int ->
  TinyLibMachine.line option
val dropped_copy : TinyLibMachine.line option -> int -> bool
