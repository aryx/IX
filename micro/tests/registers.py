# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# Estimates what u-IX's stack code would be on a machine with registers
# that loads and stores (as tiny-cpu: 3 registers, or 2 and a 16-bit
# immediate, a branch that compares, an address a base and an offset),
# from a run's count of each address and its memory (micro-machine
# -profile -addresses). It is a model, not a compiler: each run of
# instructions without a jump is walked with what a code generator would
# know of the stack's words, and what it would emit is counted.
# registers.sh runs it.
#   registers.py counts [counts-before: subtracted, for a session alone]
import sys, struct, collections
OPS = ("CONST LOCAL SETLOCAL GLOBAL SETGLOBAL POP DUP LOAD STORE LOADX "
 "STOREX LOADB STOREB ADD SUB MUL DIV MOD NEG AND OR XOR LSL LSR ASR EQ NE LT "
 "LE GT GE JUMP JUMPZ JUMPNZ JUMPI CALL RET SP SETSP FP SETFP BLIT FILL "
 "EXT ENTER LEAVE CMP").split()
CMPS = {"EQ","NE","LT","LE","GT","GE"}
BIN = {"ADD","SUB","MUL","DIV","MOD","AND","OR","XOR","LSL","LSR","ASR"} | CMPS
mem = open(sys.argv[1] + '.mem', 'rb').read()
EXT = OPS.index("EXT")
JUMPS = ("JUMP", "JUMPZ", "JUMPNZ")
cnt = {}
for l in open(sys.argv[1]):
    a, c = l.split(); cnt[int(a)] = int(c)
if len(sys.argv) > 2:
    for l in open(sys.argv[2]):
        a, c = l.split(); a = int(a)
        cnt[a] = max(0, cnt.get(a, 0) - int(c))
    cnt = {a: c for a, c in cnt.items() if c}

def word(a): return struct.unpack_from('<i', mem, a)[0]
def decode(pc):
    w = word(pc)
    if w & 255 != EXT:
        # (a jump's operand is a distance in words: made an address)
        op = OPS[w & 255]
        return op, pc + 4 * (w >> 8) if op in JUMPS else w >> 8, 1
    w2 = word(pc + 4)
    v = ((w >> 8) << 23) | ((w2 >> 8) & 0x7fffff)
    return OPS[w2 & 255], v, 2

code = {pc: decode(pc) for pc in cnt}
targets = {x for op, x, n in code.values() if op in ("JUMP","JUMPZ","JUMPNZ")}
ENDS = {"JUMP","JUMPZ","JUMPNZ","JUMPI","CALL","RET","SETSP"}


import functools
sys.setrecursionlimit(100000)
def imm(c): return -32768 <= c < 32768
def li(c): return 0 if c == 0 else 1 if imm(c) else 2
HARD = {"JUMP","JUMPI","CALL","RET","SETSP"}

@functools.lru_cache(None)
def drops(f):           # the words f's RET drops under the return address
    p = f
    for _ in range(100000):
        op, x, w = decode(p)
        if op == "RET": return x
        p += 4 * w
    return 1
NPOP = dict(SETLOCAL=1, SETGLOBAL=1, LOAD=1, STORE=2, LOADX=2, STOREX=3, LOADB=2,
  STOREB=3, NEG=1, JUMPZ=1, JUMPNZ=1, JUMPI=1, BLIT=3, FILL=4, CMP=3, SETFP=1, SETSP=1)
NPUSH = {o: 1 for o in "CONST LOCAL GLOBAL DUP LOAD LOADX LOADB NEG SP FP CMP".split()}
def delta(op, x):
    if op in BIN: return (0 if x else -1)
    if op == "POP": return -x
    if op == "CALL": return -drops(x) if x else -2   # the address, one argument
    return NPUSH.get(op, 0) - NPOP.get(op, 0)

# the frame's depth before each instruction, from each ENTER; and each
# one's function, whether it calls
depth, func, calls, args = {}, {}, set(), {}
for e in [p for p in code if code[p][0] == "ENTER"]:
    work = [(e + 4, 0)]; func[e] = e; depth[e] = -1
    args[e] = drops(e)
    while work:
        p, d = work.pop()
        while p in code and p not in depth:
            op, x, w = code[p]; depth[p] = d; func[p] = e
            q = p + 4 * w
            if op == "CALL": calls.add(e)
            if op == "CONST" and code.get(q, ('',))[0] == "FP" and code.get(q + 4, ('', 0))[:2] == ("GLOBAL", 20):
                work.append((x, d))
            if op == "LEAVE": break
            if op in ("JUMP", "JUMPZ", "JUMPNZ"): work.append((x, d + delta(op, x)))
            if op in ("JUMP", "JUMPI", "RET", "SETSP"): break
            d += delta(op, x); p = q

total = sum(cnt.values())
known_ = sum(c for p, c in cnt.items() if p in depth)
static = sum(w for _, _, w in code.values())
ncalls = sum(c for p, c in cnt.items() if code[p][0] == "ENTER")
leaf = sum(c for p, c in cnt.items() if code[p][0] == "ENTER" and p not in calls)
print(f"stack: {total/1e6:.1f} M run, code reached {static} words; depth known for {100*known_/total:.1f}%")
mix = collections.Counter()
for p, c in cnt.items(): mix[code[p][0]] += c
print("  " + "  ".join(f"{o} {100*c/total:.1f}%" for o, c in mix.most_common(16)))
print(f"  calls with a frame {ncalls/1e6:.1f} M, of functions that call nothing {100*leaf/ncalls:.0f}%")

def model(cached, fpless, best):
    k, st = collections.Counter(), collections.Counter()
    heads = [p for p in sorted(cnt)]
    done = set()
    for h in heads:
        if h in done: continue
        # a run: to a jump always taken, or to a target
        run, p = [], h
        while p in code and p not in done and (p == h or p not in targets):
            run.append(p); done.add(p)
            op, x, w = code[p]; p += 4 * w
            if op in HARD: break
        prev = after_call.get(h)
        d = depth.get(h, 1000 if h not in func else 0)
        # slot -> [value, written]; a slot not there is in memory
        slots, regs = {}, {}
        c = 0
        def cost(kind, n=1):
            if n: k[kind] += c * n; st[kind] += n
        if prev or h in targets:     # a call's result, an if's: in a register
            slots[d - 1] = [('r', 0), not prev]
        def get(s):
            if s in slots: return slots[s][0]
            return ('s', s)
        def need(v):
            if v[0] == 'c': cost('const', li(v[1]))
            elif v[0] == 'cmp': cost('compare')
            elif v[0] == 's':
                if not (cached and v[1] in regs): cost('load local')
                regs[v[1]] = 1
        def push(v):
            nonlocal d
            slots[d] = [v, False]; regs.pop(d, None); d += 1
        def pop():
            nonlocal d
            d -= 1; v = get(d); slots.pop(d, None); regs.pop(d, None); return v
        R = ('r', 1)
        for i, p in enumerate(run):
            op, x, w = code[p]; c = cnt[p]
            nx = code[run[i + 1]][0] if i + 1 < len(run) else ''
            if op == "CONST": push(('c', x))
            elif op == "LOCAL":
                v = get(x)
                if v[0] in 'c' and v[0] != 'cmp': push(v)
                elif v[0] == 's' : push(v)
                elif cached and v[0] == 'r': push(v)
                else:
                    if v[0] == 'cmp': cost('compare')
                    if not slots[x][1]: cost('store local')
                    slots[x] = [('r', 0), True]; push(('s', x))
                    if not cached: slots.pop(x)
            elif op == "SETLOCAL":
                v = pop()
                if nx == "LEAVE":
                    if v[0] == 'c': cost('result', max(1, li(v[1])))
                    elif v[0] in ('s', 'cmp'): need(v)
                    else: cost('result')
                else:
                    # those that read the slot's old word lazily: loaded now
                    for s, e in slots.items():
                        if e[0] == ('s', x) and s != x: need(e[0]); e[0] = R
                    regs.pop(x, None)
                    if v[0] == 's' and v != ('s', x): need(v); v = R
                    if v != ('s', x): slots[x] = [v, False]
            elif op == "GLOBAL": cost('load', 1 if imm(x) else 2); push(R)
            elif op == "SETGLOBAL": need(pop()); cost('store', 1 if imm(x) else 2)
            elif op == "POP":
                for _ in range(x): pop()
            elif op == "DUP":
                v = pop()
                if v[0] in ('s', 'cmp'): need(v); v = R
                push(v); push(v)
            elif op == "LOAD": need(pop()); cost('load'); push(R)
            elif op == "STORE": need(pop()); need(pop()); cost('store')
            elif op in ("LOADX", "LOADB"):
                j = pop(); need(pop()); cost('load')
                if j[0] != 'c': need(j); cost('address', 2 if op == "LOADX" else 1)
                push(R)
            elif op in ("STOREX", "STOREB"):
                need(pop()); j = pop(); need(pop()); cost('store')
                if j[0] != 'c': need(j); cost('address', 2 if op == "STOREX" else 1)
            elif op in BIN:
                y = ('c', x) if x else pop()
                need(pop())
                if op in CMPS:
                    if y[0] != 'c' or not imm(y[1]) or nx in ("JUMPZ", "JUMPNZ"): need(y)
                    push(('cmp',))
                else:
                    if y[0] != 'c' or not imm(y[1]) or op in ("MUL","DIV","MOD"): need(y)
                    cost('arith'); push(R)
            elif op == "NEG": need(pop()); cost('arith'); push(R)
            elif op in ("JUMPZ", "JUMPNZ"):
                v = pop()
                if v[0] != 'cmp': need(v)
                cost('branch')
                # a local set and still in a register is stored before the
                # paths part, unless the machine's code keeps it there
                if not best:
                    for s, e in slots.items():
                        if e[0][0] == 's' and e[0][1] != s: need(e[0]); e[0] = R
                        if not e[1] and s != d - 1: 
                            if e[0][0] in ('c', 'cmp'): need(e[0])
                            cost('store local'); e[1] = True
            elif op == "JUMP": cost('branch')
            elif op == "JUMPI": need(pop()); cost('branch')
            elif op == "CALL":
                if x == 0: need(pop())
                cost('call')
                if not best: cost('sp')
            elif op == "ENTER":
                d = 0; slots.clear()
                lf = best and func.get(p) not in calls
                cost('frame', 0 if lf else 2 if fpless else 4)
            elif op == "LEAVE":
                cost('frame', 0 if fpless else 2); slots.clear()
            elif op == "RET":
                lf = best and func.get(run[i-1]) not in calls
                cost('frame', 1 if lf else 3); slots.clear()
            elif op in ("SP", "FP"): cost('arith'); push(R)
            elif op in ("SETSP", "SETFP"): need(pop()); cost('arith')
            else:
                for _ in range(NPOP[op]): need(pop())
                cost('device')
                if op in NPUSH: push(R)
        # the run's end: the words still in registers are stored; the top
        # one, before a target, goes to the register it is awaited in
        last = code[run[-1]][0]
        for s, (v, written) in slots.items():
            if written or s >= d: continue
            if v == ('s', s): continue
            if last == "RET": continue
            need(v); cost('store local')
    return k, st
after_call = {}
for p in code:
    if code[p][0] == "CALL" and code[p][1] != word(36): after_call[p + 4 * code[p][2]] = True
base_static = static
for name, a in [("A. RISC5's compiler: an expression in registers, fp", (False, False, False)),
        ("B. A without fp, slots known in registers in a block", (True, True, False)),
        ("C. B, leaf functions without a frame, stores put off past branches", (True, True, True))]:
    k, st = model(*a)
    t, z = sum(k.values()), sum(st.values())
    print(f"{name}: {t/1e6:.1f} M ({100*(t-total)/total:+.0f}%), code {z} words ({100*(z-static)/static:+.0f}%)")
    print("  " + "  ".join(f"{o} {100*c/t:.1f}%" for o, c in k.most_common()))
