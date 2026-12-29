#!/usr/bin/env python3
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
"""micro-machine-jit's code against its interpreter, on random programs.

usage: random_test.py [n [seed]]     (n programs, 300; from that seed, 1)

A program is a function's frame of six locals and a loop of 120 turns,
so that its body, 5 to 60 random instructions, is translated and then
run by the JIT; its locals are written on the console at the end. The
instructions keep the stack balanced, and for the rest are what
compiled code never has: shifts by any number, the stack's words read
and written by their addresses, addresses that are not a word's or are
out of the memory (the fault said, and its pc, must be the same), and
writes into the body itself, by STORE, STOREB and the copier (devices 8
to 10), which copies and fills any bytes too. Half of the programs run
under the timer's trap, set again by its handler for 8 to 2000
instructions: it hashes the pc and the sp it finds, written at the end,
so that the JIT must stop at the very instruction the interpreter does;
in half of those a fault goes to the handler too, which writes its cause
and its pc. The two must give the same
console, messages and status. (What they do not do is
read below sp: Translate.mli.) A program that differs
is kept in the current directory, wrong_SEED.s.
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.join(HERE, "../../../../..")
JIT = os.path.join(TOP, "_mk/5/micro/micro-machine-jit")
LOCALS = 6
BINARY = ["ADD", "SUB", "MUL", "AND", "OR", "XOR", "EQ", "NE", "LT", "LE",
          "GT", "GE", "LSL", "LSR", "ASR", "DIV", "MOD"]
NUMBERS = [0, 1, 2, 3, 4, 7, 8, 30, 31, 32, 255, 256, 1020, 4096, 0x3fffff,
           0x400000, 0x12345678, 0x3fffffff, -1, -2, -4, -255, -0x40000000]


def body(r):
    """the loop's instructions; the words pushed above the locals are
    counted, so that none pops a local"""
    out, depth = [], 0
    faults = r.random() < 0.15

    def push(line):
        nonlocal depth
        out.append(line)
        depth += 1

    def number():
        return r.choice(NUMBERS) if r.random() < 0.6 else r.randrange(-99, 99)

    def small(op):
        """an operand that does not fault, most of the time"""
        if op in ("LSL", "LSR", "ASR"):
            return r.randrange(1, 31)
        return number() or 5

    def device(number, n, a, b):
        """a message to a device, its answer left on the stack"""
        return ([f"CONST {number}", f"CONST {n}"] + a + b
                + ["SP", "SETGLOBAL -4", "POP 3"])

    def routine():
        """DIV or MOD, or the copier's devices, on bytes of data at any
        two places, which may overlap, 0 to 60 of them; sometimes a
        length or an address out of the memory"""
        nonlocal depth
        a, b = r.randrange(24), r.randrange(24)
        n = r.choice([0, 1, 4, r.randrange(61), r.randrange(61)])
        if faults and r.random() < 0.3:
            n = r.choice([-1, -4, 0x100000, 0x3fffffff])
        at = lambda k: ["CONST data", f"ADD {k}"] if k else ["CONST data"]
        how = r.randrange(6)
        depth += 1
        if how == 0:
            out.extend(device(9, n, [f"LOCAL {r.randrange(LOCALS)}"], at(a)))
        elif how == 1:
            out.extend(device(8, n, at(a), at(b)))
        elif how == 2:
            # the stack's locals copied, some of them held in registers
            out.extend(device(8, 4 * r.randrange(LOCALS + 1),
                              ["FP", f"SUB {4 * LOCALS}"],
                              at(4 * r.randrange(4))))
        elif how == 3:
            # a box of a few rows, or one of a wrong size
            box = n if n < 0 or n > 60 else r.randrange(5) << 12 | n % 13
            out.extend(device(10, box, [f"CONST {r.randrange(13 << 8)}"],
                              at(a)))
        else:
            d = number() or (0 if faults else 1)
            out.extend([f"LOCAL {r.randrange(LOCALS)}", f"CONST {d}",
                        r.choice(["DIV", "MOD"])])

    for i in range(r.randrange(5, 60)):
        k = r.random()
        if k < 0.25 or depth == 0:
            push(r.choice([f"CONST {number()}", f"LOCAL {r.randrange(LOCALS)}",
                           "GLOBAL data", "SP", "FP"]))
        elif k < 0.40:
            out.append(f"SETLOCAL {r.randrange(LOCALS)}")
            depth -= 1
        elif k < 0.60:
            op = r.choice(BINARY)
            out.append(f"{op} {small(op)}")
        elif k < 0.70 and depth >= 2:
            op = r.choice(BINARY[:12])
            out.append(op)
            depth -= 1
        elif k < 0.74:
            op = r.choice(["LSL", "LSR", "ASR"])
            out += [f"CONST {r.randrange(0, 31)}", op]
        elif k < 0.78:
            out.append(r.choice(["NEG", "DUP"]))
            depth += out[-1] == "DUP"
        elif k < 0.84:
            # the stack by address: a local, or the words just pushed
            at = -4 * r.randrange(1, LOCALS + 1)
            how = r.randrange(4)
            if how == 0:
                push("FP")
                out.append(f"LOAD {at}")
            elif how == 1:
                push("SP")
                out.append(f"LOAD {4 * r.randrange(0, depth)}")
            elif how == 2:
                out += ["FP", f"CONST {number()}", f"STORE {at}"]
            else:
                out += ["SP", f"LOCAL {r.randrange(LOCALS)}",
                        f"STORE {4 * r.randrange(0, depth)}"]
        elif k < 0.92:
            i, x = r.randrange(16), r.randrange(4)
            how = r.randrange(5)
            if how == 0:
                push("CONST data")
                out += [f"CONST {i}", "LOADX"]
            elif how == 1:
                push("CONST data")
                out += [f"CONST {i}", f"LOADB {x}"]
            elif how == 2:
                out += ["CONST data", f"CONST {i}", f"LOCAL {x}", "STOREX"]
            elif how == 3:
                out += ["CONST data", f"CONST {i}", f"LOCAL {x}", "STOREB 2"]
            else:
                out += [f"LOCAL {x}", "SETGLOBAL data"]
        elif k < 0.96:
            routine()
        elif k < 0.975:
            skip = f"l{len(out)}_{i}"
            op = r.choice(["JUMPZ", "JUMPNZ"])
            if r.random() < 0.6:
                out.append(f"{r.choice(BINARY[6:12])} {number() or 1}")
            out += [f"{op} {skip}", f"CONST {number()}",
                    f"SETLOCAL {r.randrange(LOCALS)}", f"{skip}:"]
            depth -= 1
        elif k < 0.99:
            # the code written: patch's CONST, its operand's low byte or
            # its whole word; by the copier another one each turn, or
            # the write would change nothing once the code is hot
            n = r.randrange(0, 100)
            how = r.randrange(4)
            if how == 0:
                out += ["CONST patch", f"LOCAL {r.randrange(LOCALS)}",
                        "AND 127", "LSL 8", "STORE"]
            elif how == 1:
                out += ["CONST patch", "CONST 0", f"CONST {n}", "STOREB 1"]
            elif how == 2:
                out += device(9, 1, [f"LOCAL {r.randrange(LOCALS)}", "AND 127"],
                              ["CONST patch", "ADD 1"]) + ["POP 1"]
            else:
                out += ["CONST other", f"LOCAL {LOCALS}", "LSL 8", "STORE"]
                out += device(8, 4, ["CONST other"], ["CONST patch"]) + ["POP 1"]
        elif faults:
            push(r.choice([f"CONST {number()}", "SP", "CONST data"]))
            out.append(f"LOAD {r.choice([1, 2, 4096, 0x3fffff])}")
    out += ["patch:", "CONST 5", "LOCAL 1", "ADD", "SETLOCAL 1"]
    if depth > 0:
        out.append(f"POP {depth}")
    return out


def message(number, n, a, b):
    """a device's message, its answer dropped"""
    return [f"CONST {number}", f"CONST {n}", a, b, "SP", "SETGLOBAL -4",
            "POP 4"]


def written(value):
    """the word that value pushes, on the console"""
    out = []
    for shift in (0, 8, 16, 24):
        out += ["CONST 0", "CONST 1"] + value
        out += [f"ASR {shift}"] if shift else []
        out += ["CONST 0", "SP", "SETGLOBAL -4", "POP 4"]
    return out


def traps(r):
    """the instructions that set the traps, and their handler"""
    refuge = r.choice(["CONST 0", "CONST refuge"])
    # again: enough for the handler to return, and an instruction more
    first, again = r.randrange(1, 2000), r.randrange(8, 2000)
    start = (["SP", "SETGLOBAL refuge"]
             + message(1, 5, "CONST handler", refuge)
             + message(6, 3, f"CONST {first}", "CONST 0"))
    handler = (["handler:", "ENTER", "LOCAL -4", "EQ 1", "JUMPZ fault",
                "GLOBAL hash", "MUL 31", "LOCAL -2", "ADD", "MUL 31", "FP",
                "ADD", "SETGLOBAL hash"]
               + message(6, 3, f"CONST {again}", "CONST 0")
               + ["LEAVE", "RET 2", "fault:"]
               + written(["LOCAL -4"]) + written(["LOCAL -2"])
               + ["CONST 0", "CONST 0", "CONST 4", "CONST 0", "SP",
                  "SETGLOBAL -4", "hash:", ".word 0", "refuge:", ".word 0"])
    return start, handler


def program(seed):
    r = random.Random(seed)
    start, handler = traps(random.Random(-seed)) if seed % 2 else ([], [])
    lines = ["main:"] + start + ["CALL f", *["CONST 0"] * 4, "SP",
             "SETGLOBAL -4", "f:", "ENTER"]
    lines += [f"CONST {r.choice(NUMBERS)}" for _ in range(LOCALS)]
    lines += ["CONST 120", "loop:"] + body(r)
    lines += [f"LOCAL {LOCALS}", "SUB 1", "DUP", f"SETLOCAL {LOCALS}",
              "JUMPNZ loop"]
    for i in range(LOCALS):
        lines += written([f"LOCAL {i}"])
    lines += written(["GLOBAL hash"]) if handler else []
    lines += ["LEAVE", "RET 0"] + handler + ["other:", "CONST 77", "data:"]
    lines += [f".word {r.choice(NUMBERS)}" for _ in range(40)]
    return "\n".join(lines) + "\n"


def run(option, path):
    p = subprocess.run([JIT, "-m", "1"] + option + [path], timeout=60,
                       capture_output=True)
    err = [l for l in p.stderr.decode().splitlines() if "the JIT:" not in l]
    counts = [l for l in p.stderr.decode().splitlines() if "the JIT:" in l]
    return (p.returncode, p.stdout, err), counts


def one(seed):
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "p.s")
        with open(path, "w") as f:
            f.write(program(seed))
        plain, _ = run([], path)
        jit, counts = run(["-jit", "-count"], path)
        return seed, plain, jit, counts


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 300
    first = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    wrong = faulted = ran = over = 0
    with ThreadPoolExecutor(8) as pool:
        for seed, plain, jit, counts in pool.map(one, range(first, first + n)):
            faulted += plain[0] in (3, 4)
            words = counts[0].replace(",", "").split() if counts else []
            ran += int(words[-1]) if words else 0
            over += int(words[words.index("written") - 1]) if words else 0
            if plain != jit:
                wrong += 1
                with open(f"wrong_{seed}.s", "w") as f:
                    f.write(program(seed))
                print(f"FAIL  program {seed}: {plain} but the JIT's {jit}")
    if wrong == 0:
        print(f"ok    {n} random programs, {faulted} faults: the JIT's "
              f"code ran {ran} instructions, {over} blocks written over")
    sys.exit(wrong != 0)


main()
