#!/usr/bin/env python3
# Claude Code
# Copyright (C) 2026 Yoann Padioleau; LGPL 2.1: see license.txt
"""Where the guest's instructions go, from QEMU's hotblocks plugin.

usage: hotblocks.py hotblocks.txt kernel.nm [n [program.nm]]

hotblocks.txt is the plugin's report (inline=on,limit=0, under
-d plugin -D file): a block's address, its translations, its
instructions and its executions. kernel.nm is mini-nm -n of the
kernel's kernel.img.aout. A block's instructions times its executions
are counted to the kernel's function holding its address, and to that
function's module; an anonymous function (fN_fun, cfN_fun) goes to the
module of the named function before it, the linker keeping a module's
code together, and a function of C or assembly (a name without a dot)
to "C". The lock's spin (klock_take, klock_try) is a core waiting, not
the kernel's work: counted apart. Addresses under the kernel's are the
programs', counted as one line (their address spaces overlap), or,
with program.nm, to that program's functions and modules, as the
kernel's: for a session where one program does nearly all the work
(mini-ld's link, 2026-12-25). program.nm is mini-nm -n of the
program, or its -map file made into nm's form ("ADDR T NAME").
"""
import bisect
import collections
import re
import sys

SPIN = ("klock_take", "klock_try")


def read_symbols(path):
    addrs, names = [], []
    for line in open(path):
        parts = line.split()
        if len(parts) != 3 or parts[1] not in ("T", "t", "L", "l"):
            continue
        addrs.append(int(parts[0], 16))
        names.append(parts[2])
    return addrs, names


def module_of(names):
    mods, cur = [], "C"
    for n in names:
        if "." in n:
            cur = n.split(".")[0]
            mods.append(cur)
        elif re.match(r"c?f[0-9]+_", n):
            mods.append(cur)
        else:
            mods.append("C")
    return mods


def main():
    blocks, nm = sys.argv[1], sys.argv[2]
    top = int(sys.argv[3]) if len(sys.argv) > 3 else 40
    addrs, names = read_symbols(nm)
    mods = module_of(names)
    base = addrs[0]
    by_fun = collections.Counter()
    by_mod = collections.Counter()
    prog = read_symbols(sys.argv[4]) if len(sys.argv) > 4 else None
    pmods = module_of(prog[1]) if prog else None
    by_pfun = collections.Counter()
    by_pmod = collections.Counter()
    user = kernel = spin = 0
    for line in open(blocks):
        if not line.startswith("0x"):
            continue
        pc, _, insns, execs = [x.strip() for x in line.split(",")]
        pc, w = int(pc, 16), int(insns) * int(execs)
        if pc < base:
            user += w
            if prog and pc >= prog[0][0]:
                i = bisect.bisect_right(prog[0], pc) - 1
                by_pfun[prog[1][i]] += w
                by_pmod[pmods[i]] += w
            continue
        i = bisect.bisect_right(addrs, pc) - 1
        if names[i] in SPIN:
            spin += w
            continue
        kernel += w
        by_fun[names[i]] += w
        by_mod[mods[i]] += w
    total = user + kernel + spin
    print(f"instructions: {total:,}; the programs' {100*user/total:.1f}%, "
          f"the kernel's {100*kernel/total:.1f}%, "
          f"the lock's spin {100*spin/total:.1f}%")
    print(f"\nthe kernel's by module (% of the kernel's)")
    for m, w in by_mod.most_common(top):
        print(f"{100*w/kernel:6.2f}%  {m}")
    print(f"\nthe kernel's by function (% of the kernel's)")
    for f, w in by_fun.most_common(top):
        print(f"{100*w/kernel:6.2f}%  {f}")
    if prog:
        print(f"\nthe program's by module (% of the programs')")
        for m, w in by_pmod.most_common(top):
            print(f"{100*w/user:6.2f}%  {m}")
        print(f"\nthe program's by function (% of the programs')")
        for f, w in by_pfun.most_common(top):
            print(f"{100*w/user:6.2f}%  {f}")


main()
