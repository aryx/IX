#!/bin/bash
# Claude Code
# Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
#
# The numbers behind docs/plans/done/plan_kernel_caps.md: for each power of
# the machine a kernel's module may use (physical memory, a device's
# registers, the pages, the processes...), how many of mini-9pi's
# modules use it, by how many calls, and which; tiny-kernel's the same
# (its peek and poke, KRaw). A module is a .ml of the kernel's own (not
# its user programs', tests', or the libraries they share).
# usage: scripts/stats/kernel_powers.sh
cd "$(dirname "$0")/../.."
K=$(git ls-files kernels/9pi | grep '\.ml$' |
  grep -v '/tests/\|/user/\|lib_usb\|lib_fat\|lib_xv6fs')
T=$(git ls-files tiny/TinyKernel | grep '\.ml$')
echo "mini-9pi: $(echo "$K" | wc -l) modules"
power() { # name pattern files
  local files=$(grep -l "$2" $3)
  local n=$(echo "$files" | grep -c .)
  local s=$(grep -o "$2" $3 | wc -l)
  printf '  %-22s %2d modules, %3d calls: %s\n' "$1" $n $s \
    "$(echo "$files" | xargs -r -n1 basename | sed 's/\.ml$//' | tr '\n' ' ')"
}
power "physical memory" 'Machine\.Phys\.' "$K"
# (by Kphys's areas, the caps of plan_kernel_caps.md's C2)
for a in user screen disk usb image; do
  power "  Kphys, $a" "Kphys\.${a}_area" "$K"
done
# (the pages a driver allocates, C3)
for o in fs sound; do
  power "  Kpage, $o" "Kpage\.$o\b" "$K"
done
power "a device's registers" 'Machine\.io_' "$K"
# (by Kio's devices, C4)
for r in sd usb sound random; do
  power "  Kio, $r" "Kio\.$r\b" "$K"
done
power "pages (kalloc)" 'Mmu\.kalloc' "$K"
power "page tables" 'Mmu\.\(set_entry\|map\|unmap\)' "$K"
power "graphics memory" 'Machine\.Imag\.' "$K"
power "trap frames" 'Machine\.tf_' "$K"
power "address spaces, switch" \
  'Machine\.mmu_switch\|Machine\.swtch\|Machine\.proc_' "$K"
# (Proc.procs hidden since C6: its walks and slots by Kcap.procs)
power "the process table" 'Proc\.\(all\|find\|install\) caps' "$K"
power "user memory" 'Usermem\.\|Fault\.validaddr' "$K"
echo "tiny-kernel: $(echo "$T" | wc -l) modules"
power "peek, poke" 'KMachine\.peek\|KMachine\.poke' "$T"
power "KRaw (memory, screen)" 'KRaw\.' "$T"
