/* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. */
/* mini-xv6 on the Pi1 (plan_kernel.md): the machine as the OCaml kernel
 * sees it (Machine.ml's externals), built up in kernels/steps/step1-5/:
 * physical memory by physical address, the user's translation table
 * (TTBR0), the system timer, the PL011, the file system's image; and
 * the aborts from user mode, as runtime.c's user_fault wants them.
 * Physical memory is reached by physical address, which fits an OCaml
 * int: the kernel's own addresses (KERNBASE and up) never reach OCaml. */

#include <mlvalues.h>
#include <alloc.h>
#ifdef __GNUC__
#include <string.h>
#endif
#include "board.h"

/* the system's registers and instructions, which C cannot say: the
 * board's assembly (start.s; l.s for mini-asm) */
void set_ttbr0(unsigned table);         /* the user's table, the TLB emptied */
void wait_for_interrupt(void);
unsigned fault_address(int instruction);   /* FAR, or IFAR */
unsigned fault_status(int instruction);    /* DFSR, or IFSR */
unsigned empty_table(void);             /* the table of no process: its physical address */

#define MAILBOX (IO_PHYS + 0xB880)
#define REG(pa) (*(volatile unsigned *)((unsigned long)(pa) + (IO_BASE - IO_PHYS)))   /* the devices at 0xFE000000 */

void exit(int status);
#ifdef CORES
/* (a core's own: runtime.c) */
extern unsigned long *cur_tfs[];
int core(void);
#define cur_tf (cur_tfs[core()])
#else
extern unsigned long *cur_tf;
#endif
void user_fault(int ec, unsigned long esr, unsigned long elr, unsigned long far);

/*****************************************************************************/
/* The primitives */
/*****************************************************************************/

/* The caches. On the board the processor is some thirty times slower
 * without them (every instruction and every word is read from the
 * memory itself); the emulators have none, and nothing below changes
 * what they do. Written from the ARM1176's manual, and run on the
 * author's Pi1 since 2026-10-08
 * (docs/plans/plan_playground_speed.md). They are on when the kernel
 * says so (caches_on: mini-9pi's Main); until then, and for a kernel
 * that never does, the lines below do nothing.
 *
 * With the data cache on, what the kernel writes is in the cache for a
 * while and not in the memory, and three readers do not look in the
 * cache:
 * - the processor's own walk of the translation tables: an entry
 *   written (phys_set32) and a new table's zeros (phys_zero) are
 *   written through to the memory (cache_clean_range);
 * - the instructions' cache, which is another one, filled from the
 *   memory and never from the data cache: a page of a program's code
 *   (phys_write, phys_write_sub, phys_copy: a page read from the
 *   program's file, a page copied at a fork) is written through, and
 *   the instructions' cache, which may hold what that page of memory
 *   was before (another program's code), is emptied
 *   (cache_sync_range). Three things there, each learnt on the board
 *   (docs/plans/bugs/ix.md, 2026-10-08: rio, and rc at an ls, died
 *   with the caches on):
 *   - a line "written through" is only handed to the write buffer, a
 *     small queue between the cache and the memory: the buffer is
 *     waited for (the drain, DSB), or the instructions' cache may be
 *     filled from the memory before the write is there;
 *   - all of the instructions' cache is emptied, not the page's
 *     lines: principia's 9pi and Linux do no other on the ARM1176;
 *   - the branch predictor, which remembers where the branches at
 *     some addresses went, is emptied too: the code at those
 *     addresses is another's now. The same at each change of process
 *     (set_ttbr0), whose addresses are the next one's.
 *   9pi goes further and empties both caches at each change of
 *   process (its cacheuwbinv): here only when asked, caches_careful,
 *   kept for a board that would need it;
 * - the devices that read and write memory themselves: the VideoCore
 *   (the framebuffer, the mailbox's request) and the USB controller
 *   (its DMA pages). Their memory is not cached at all: start.s maps
 *   the RAM a second time, at UNCACHED_BASE, without the cache, and
 *   these ranges (uncached_add) are reached there and only there.
 * A process's page seen at two addresses, the kernel's and its own, is
 * no trouble on this processor: the data cache's ways are a page each
 * (16 KB, 4 ways), so the two addresses name the same line. */
void caches_enable(void);
void cache_clean_range(unsigned long from, unsigned long to);
int host_code(unsigned long pa, unsigned long n);
void cache_sync_range(unsigned long from, unsigned long to);

static unsigned long unc_lo[4], unc_hi[4];
static int unc_n;
void uncached_add(unsigned long pa, unsigned long n)
{
  if (unc_n < 4) { unc_lo[unc_n] = pa; unc_hi[unc_n] = pa + n; unc_n++; }
}
static int uncached(unsigned long pa)
{
  int i;
  for (i = 0; i < unc_n; i++) if (pa >= unc_lo[i] && pa < unc_hi[i]) return 1;
  return 0;
}
static volatile unsigned char *p2v(unsigned long pa)
{
  return (volatile unsigned char *)(pa + (uncached(pa) ? UNCACHED_BASE : KERNBASE));
}
/* old: #define P2V(pa) ((volatile unsigned char *)((unsigned)(pa) + KERNBASE)) */
#define P2V(pa) p2v((unsigned)(pa))
/* what was written at [pa], [n] bytes: through to the memory (clean),
 * and out of the instructions' cache too (sync) */
static void written(unsigned long pa, unsigned long n, int code)
{
  unsigned long va = pa + KERNBASE;
  if (n == 0 || uncached(pa)) return;
#ifdef WEB
  /* the kernel built for a page (web/host.s): an emulator has no data
   * cache to clean, a line at a time; of the instructions' it has what
   * it decoded and translated, and is told which were written
   * (old: cache_sync_range(va, va + 1), its loop once and all of the
   * instructions' cache invalidated: the emulator then forgot every
   * block it had translated, at each page any program was given) */
  if (code) host_code(pa, n);
  return;
#endif
  if (code) cache_sync_range(va, va + n); else cache_clean_range(va, va + n);
}

/* a request to the VideoCore, which reads and writes it by itself: on a
 * cache's line, 32 bytes, and alone on its lines, reached where the
 * memory is not cached
 * (old: static volatile unsigned fbinfo_[14];
 *   #define fbinfo ((volatile unsigned *)(((unsigned long)fbinfo_ + 15) & ~15UL))) */
#define VC(a) ((volatile unsigned *)((((unsigned long)(a) + 31) & ~31UL) - KERNBASE + UNCACHED_BASE))
#define VC_PA(p) ((unsigned long)(p) - UNCACHED_BASE)

/* what every board has: physical memory, the console, the framebuffer */
#define BOARD_RAM_TOP            /* board_ram_top, below: the firmware asked */
#include "../machine.c"

/* The processor's speed, in MHz, measured: its cycles counted during
 * 10 ms of the timer (which a faster processor does not hasten), as
 * principia's 9pi does for its "cpu0:" line (clockinit). So the
 * firmware's config.txt can be seen to have been obeyed (arm_freq: 700
 * unless said, 800 to 1000 overclocked), where asking the firmware
 * would give what it was told and not what the processor does. 0 under
 * the emulators, which do not count cycles: 9pi's line there too. */
void cycles_start(void);
unsigned cycles(void);
void delay_us(unsigned us);
value cpu_mhz(value unit)
{
  unsigned t0, t1;
  (void)unit;
  cycles_start();
  t0 = cycles();
  delay_us(10000);
  t1 = cycles();
  return Val_long((100 * (t1 - t0) + 500000 - 1) / 1000000);
}

/* (Arch's: the user's pages said shared between the cores) */
value pages_shared(value unit)
{
  (void)unit;
#ifdef PI2
  return Val_bool(1);
#else
  return Val_bool(0);
#endif
}

static int caches_are_on;
value caches_on(value unit) { (void)unit; caches_enable(); caches_are_on = 1; return Val_unit; }

/* The Pi 2's other cores (docs/plans/plan_multicore.md, stage 2):
 * started, and idle. Each is at start.s's wait, or in the firmware's
 * own loop until this address of the start (0x8000) is written to its
 * mailbox 3 (the cores' controller: 0x8C + 16 times the core, the
 * register that sets the mailbox's bits); it goes on when core_go is
 * its number, comes to core_main on its own stacks with the MMU on,
 * and says so (core_up). One at a time, each waited for a tenth of a
 * second: an emulator with one core leaves the count at 1.
 * (old: or a start that keeps them, l2.s, ix's assembler's, which
 * starts them since 2026-11-18)
 * A core started waits in runtime.c's core_run until the kernel says
 * that processes may run on it (cores_run).
 * (core_go is not 0 at first: it must be in the image's data, not in
 * the bss the first core clears while the others may look at it.) */
#ifdef CORES
volatile int core_go = -1;
volatile int core_up;
void caches_enable_core(void);
void cache_flush_all(void);
extern int core_stage[];
void core_wake(void);
void wait_for_interrupt(void);
void core_run(void);

/* The cores' controller (the BCM2836's), a core's own registers: its
 * timers' interrupts (0x40 + 4 times the core: bit 3 the virtual
 * timer's), its mailboxes' (0x50: bit 0 the first mailbox's), and the
 * mailboxes themselves, four a core (0x80 + 16 times the core: a
 * write sets bits; 0xC0: read, and a write clears). The firmware's
 * start is the fourth mailbox; a core woken from its wait is the
 * first. */
#define LOCAL(off) (*(volatile unsigned *)(LOCAL_BASE + (off)))

/* A core's own timer (ARMv7's generic timer, the virtual one, which
 * needs nothing of the hypervisor's mode the kernel left): on, for
 * [ticks] hundredths of a second (1: a process's slice, 10 ms; an idle
 * core's longer wait, runtime.c's watchdog. CNTFRQ says its rate; the
 * firmware sets 19.2 MHz, and QEMU says its own), or off (0). Set
 * again, a timer that fired no longer is (its interrupt masked, a wait
 * would end at once otherwise). */
/* (the timer's registers by the board's assembly: CNTFRQ read,
 * CNTV_TVAL written, CNTV_CTL written and read. old: gcc's assembly
 * here) */
unsigned timer_rate(void);
void timer_set(unsigned count);
void timer_control(unsigned ctl);
unsigned timer_state(void);
void core_timer(int ticks)
{
  unsigned hz;
  if (ticks) {
    hz = timer_rate();
    if (hz == 0) hz = 19200000;
    timer_set(hz / 100 * ticks);
  }
  timer_control(ticks ? 1 : 0);                                    /* enable */
}

int core_timer_fired(void)
{
  return (timer_state() & 5) == 5;                                 /* enabled, and its time has come */
}

void core_mail(int c) { LOCAL(0x80 + 16 * c) = 1; }
void core_mail_clear(void) { LOCAL(0xC0 + 16 * core()) = 1; }

void core_main(int n)
{
  if (caches_are_on) caches_enable_core();
  LOCAL(0x40 + 4 * n) = 1 << 3;
  LOCAL(0x50 + 4 * n) = 1;
  core_up = n;
  core_run();
}
value cores_start(value unit)
{
  int n, i;
  (void)unit;
  /* (the first core's mailbox too: what ends its wait when another
   * core has made a process ready) */
  LOCAL(0x50) = 1;
  for (n = 1; n < 4; n++) {
    /* the core's caches are off until core_main: what it reads before
     * (core_go, the tables, caches_are_on) must be in memory, not in
     * this core's cache. (old: not flushed; the board's cores never
     * saw core_go, which QEMU, without caches, did not show) */
    core_go = n;
    cache_flush_all();
    *(volatile unsigned *)(LOCAL_BASE + 0x8C + 16 * n) = 0x8000;
    core_wake();
    for (i = 0; i < 10000 && core_up != n; i++) delay_us(10);
    /* not up: 16 times where it stopped (start.s's core_stage: 0 not
     * out of the firmware, 1 waiting, 2 before its MMU, 3 after) */
    if (core_up != n)
      return Val_long(n + 16 * *(volatile int *)((unsigned long)&core_stage[n] - KERNBASE + UNCACHED_BASE));
  }
  return Val_long(n);
}
#else
value cores_start(value unit) { (void)unit; return Val_long(1); }
#endif
void cache_flush_all(void);
static int switch_flush;
value caches_careful(value on) { switch_flush = Bool_val(on); return Val_unit; }

/* the user's translation table: TTBR0 at [pa] (0: the empty one), the
 * TLB emptied */
value mmu_switch(value pa)
{
  /* (9pi's way, cacheuwbinv at each change of process, when asked:
   * caches_careful; not needed if the caches' other operations are
   * right, and it costs both caches at each switch) */
  if (switch_flush) cache_flush_all();
  set_ttbr0(Long_val(pa) ? (unsigned)Long_val(pa) : empty_table());
  return Val_unit;
}

/* the PL011's receive interrupt (the controller's IRQ 57, bank 2's bit
 * 25) on */
value uart_rx_enable(value unit)
{
  (void)unit;
  UART[14] = 1 << 4;                               /* IMSC: RXIM */
  ((volatile unsigned *)0xFE00B200)[5] = 1 << 25;  /* enable IRQs 2: 57 */
  return Val_unit;
}

/*****************************************************************************/
/* The firmware */
/*****************************************************************************/

/* A question to the firmware (the VideoCore, which set the board up and
 * stays there): the mailbox's channel 8, a list of tagged requests in
 * memory, one here: [tag], two words given ([a], [b]), the second word
 * of its answer, or 0 when it does not answer (*ok 0 then). 9pi's
 * vcreq. The request as the framebuffer's (VC). */
static volatile unsigned vcreq_[24];
#define vcreq VC(vcreq_)
static unsigned property(unsigned tag, unsigned a, unsigned b, int *ok)
{
  unsigned long pa = VC_PA(vcreq);
  unsigned v;
  int k;
  vcreq[0] = 8 * 4; vcreq[1] = 0;                     /* the size, a request */
  vcreq[2] = tag; vcreq[3] = 8; vcreq[4] = 0;         /* the tag, its room, a request */
  vcreq[5] = a; vcreq[6] = b;
  vcreq[7] = 0;                                       /* the end */
  for (k = 0; k < 1000000 && (REG(MAILBOX + 0x18) & 0x80000000); k++)        /* FULL */
    ;
  cache_drain();
  REG(MAILBOX + 0x20) = (unsigned)((pa + BUS_ALIAS) & 0xfffffff0) | 8;
  /* (the answer waited for by the clock, two seconds at most: a count
   * of turns is a time that the processor's speed and its caches
   * change, and the USB controller's power, asked with "wait", is not
   * at once.
   * old: for (k = 0; k < 1000000; k++) { if (... EMPTY) continue; ... }) */
  for (k = 0; k < 200000; k++) {
    if (REG(MAILBOX + 0x18) & 0x40000000) { delay_us(10); continue; }   /* EMPTY */
    v = REG(MAILBOX);
    if ((v & 0xf) == 8) break;
  }
  *ok = k < 200000 && vcreq[1] == 0x80000000 && (vcreq[4] & 0x80000000);
  return *ok ? vcreq[6] : 0;
}

/* Where the ARM's memory ends (the tag 0x00010005, get ARM memory: its
 * base, 0, and its size): the VideoCore keeps what is above for
 * itself, the framebuffer in it. 496 MB of the Pi 1's 512 with the
 * card's gpu_mem=16; 448 under QEMU, whose VideoCore has 64. 0 when
 * the firmware does not say, or says more than the board has. */
unsigned long board_ram_top(void)
{
  int ok;
  unsigned size = property(0x00010005, 0, 0, &ok);
  return ok && size <= RAM_MAX ? (size & ~0xfffffUL) : 0;
}

/* Where the board's memory ends, the VideoCore's included (the tag
 * 0x00010006, get VideoCore memory: its base and its size): the 512 MB
 * the Pi 1 is sold with, for the boot's line. 0 when the firmware does
 * not say. */
unsigned long board_ram_all(void)
{
  int ok;
  unsigned size = property(0x00010006, 0, 0, &ok);
  unsigned long end = (unsigned long)vcreq[5] + size;
  return ok && end <= RAM_MAX ? (end & ~0xfffffUL) : 0;
}

/* A clock's rate in Hz (the tag 0x00030002, get clock rate; 9pi's
 * getclkrate), or 0 when the firmware does not say. [id]: 1 the SD
 * controller's, which is not the same on every board and firmware
 * (QEMU says 50 MHz; 9pi guesses 100 when it is not told). */
value clock_rate(value id)
{
  int ok;
  unsigned hz = property(0x00030002, Long_val(id), 0, &ok);
  return Val_long(ok ? (hz & 0x3fffffff) : 0);
}

/* What the board says of its processor now (the author, 2026-10-21,
 * TinyCameltry on the Pi 2 slowing from 50 frames a second to 33 after
 * a while, a reboot making it fast again, nothing of it under QEMU:
 * the board slowing itself?). [which]: 0 the chip's temperature, in
 * thousandths of a degree (the tag 0x00030006, get temperature, of
 * sensor 0); 1 the ARM's clock as measured now, in Hz (0x00030047, get
 * clock rate measured, of clock 3: the firmware lowers it when the
 * chip is hot or its power low, whatever config.txt asked); 2 the
 * firmware's throttling bits (0x00030046, get throttled, its one word:
 * bit 0 under-voltage now, 1 the ARM's frequency capped now, 2
 * throttled now, 3 the soft temperature limit now, and bits 16 to 19
 * the same since the boot). 0 when the firmware does not say (QEMU
 * answers none of them; a firmware older than the tag neither). */
value board_sense(value which)
{
  int ok;
  unsigned v = 0;
  switch (Long_val(which)) {
  case 0: v = property(0x00030006, 0, 0, &ok); break;
  case 1: v = property(0x00030047, 3, 0, &ok); break;
  case 2: property(0x00030046, 0, 0, &ok); v = ok ? vcreq[5] : 0; break;
  default: ok = 0;
  }
  return Val_long(ok ? (v & 0x3fffffff) : 0);
}

/* Where mini-qemu's Tinycpu is (the tag 0x0001f001, mini-qemu's own:
 * one word, its physical address), or 0 when the board has none: a
 * Pi's firmware and QEMU answer no such tag. */
value tinycpu_base(value unit)
{
  int ok;
  (void)unit;
  property(0x0001f001, 0, 0, &ok);
  return Val_long(ok ? (vcreq[5] & 0x3fffffff) : 0);
}

/* A byte of the board's Ethernet address (the tag 0x00010003, get
 * board MAC address: six bytes, the first of the answer's two words
 * and half of the second), or -1 when the firmware does not say. The
 * address is the firmware's to give: the boards' adapter (SMSC's
 * LAN9512 and LAN9514) has no memory of its own for one, and 9pi asks
 * the same (vcore.c's getethermac). */
value board_mac(value which)
{
  int ok;
  unsigned i = Long_val(which);
  property(0x00010003, 0, 0, &ok);
  if (!ok || i > 5) return Val_long(-1);
  return Val_long((vcreq[5 + i / 4] >> (8 * (i % 4))) & 0xff);
}

/* The board's revision (the tag 0x00010002, get board revision: one
 * word), or 0 when the firmware does not say. */
value board_rev(value unit)
{
  int ok;
  (void)unit;
  property(0x00010002, 0, 0, &ok);
  return Val_long(ok ? (vcreq[5] & 0x3fffffff) : 0);
}

/* The firmware's own revision (the tag 0x00000001, get firmware
 * revision: one word, the second its files were built at, since 1970;
 * the emulators say 346337), a half of it: [half] 0 its low 16 bits, 1
 * its high ones (the word does not fit an OCaml int of 31 bits). 0
 * when the firmware does not say. */
value firmware_rev(value half)
{
  int ok;
  property(0x00000001, 0, 0, &ok);
  return Val_long(ok ? (vcreq[5] >> (16 * Long_val(half))) & 0xffff : 0);
}

/* The display's size as the firmware has it (the tag 0x00040003, get
 * physical width and height): before a framebuffer is asked, the mode
 * it chose for the monitor, from what the monitor says of itself
 * (HDMI's EDID); the width in the high 16 bits, the height in the low
 * ones, or 0. An emulator says 640 by 480. */
value display_size(value unit)
{
  int ok;
  (void)unit;
  property(0x00040003, 0, 0, &ok);
  return Val_long(ok ? ((vcreq[5] & 0x3fff) << 16) | (vcreq[6] & 0xffff) : 0);
}

/* The USB controller powered (the tag 0x00028001, set power state: the
 * device 3, on, and the answer when it is; 9pi's setpower(PowerUsb,
 * 1)): the firmware may have left it off, and an emulator's is always
 * on. */
void usb_power(void)
{
  int ok;
  property(0x00028001, 3, 1 | 2, &ok);
}

/*****************************************************************************/
/* The timer */
/*****************************************************************************/

#define TIMER ((volatile unsigned *)0xFE003000)    /* CS, CLO, CHI, C0-C3 */
#define INTC ((volatile unsigned *)0xFE00B200)     /* basic pending, pending 1 ... */

/* the next tick in [us] microseconds: compare 3's match cleared, the
 * compare set; its IRQ (3) enabled. The match is on equality: a
 * compare the counter is already past when it is written rings only
 * when the counter comes round, 71 minutes later, the clock stopped
 * until then. Under QEMU a vCPU held up by the host between the read
 * and the write does it (the whole build on the card, its times all
 * 0.00r after 73 minutes, bugs/ix.md); so set again until the compare
 * is ahead, or has rung.
 * old: TIMER[6] = TIMER[1] + Long_val(us); */
value timer_arm(value us)
{
  TIMER[0] = 1 << 3;
  do
    TIMER[6] = TIMER[1] + Long_val(us);
  while ((int)(TIMER[6] - TIMER[1]) <= 0 && !(TIMER[0] & (1 << 3)));
  INTC[4] = 1 << 3;                               /* enable IRQs 1 */
  return Val_unit;
}

value timer_pending(value unit) { (void)unit; return Val_bool((TIMER[0] & (1 << 3)) != 0); }

/* the timer's microseconds (CLO), their 30 low bits: a clock that goes
 * on whatever the kernel does, to count the ticks by (mini-9pi's
 * Main.devices; 18 minutes before it turns round) */
value timer_now(value unit) { (void)unit; return Val_long(TIMER[1] & 0x3fffffff); }

/* a user's abort (start.s: kind 2 a prefetch abort, 3 a data abort;
 * 1 an undefined instruction):
 * runtime.c's user_fault, as arm64 says it: the exception class of an
 * abort from user mode (0x20 an instruction's, 0x24 a data's), a
 * syndrome (the class, and the FSR: its status), the faulting
 * instruction (the abort's lr less 8 or 4), the fault's address (FAR,
 * IFAR) */
void user_abort(int kind)
{
  unsigned far, fsr;
  int ec = kind == 3 ? 0x24 : 0x20;
  /* the saved pc back on the faulting instruction (the abort's
   * lr 8 or 4 past it), so that a fault the kernel resolves (mini-9pi's
   * demand paging) restarts it */
  cur_tf[15] -= kind == 3 ? 8 : 4;
  if (kind == 1) {
    /* an undefined instruction (arm64's class 0, "unknown"), no
     * address */
    user_fault(0, 0, cur_tf[15], 0);
    return;
  }
  far = fault_address(kind != 3);
  fsr = fault_status(kind != 3);
  /* a data abort's write (the DFSR's bit 11) as arm64's WnR (ISS
   * bit 6) */
  user_fault(ec, ((unsigned long)ec << 26) | (fsr & 0x40f) | (kind == 3 && (fsr & 0x800) ? 0x40 : 0),
             cur_tf[15], far);
}

/* Is there a device at this register? Read with start.s (or l.s, the
 * kernel by ix's own tools) told that a fault here is an answer and not
 * the kernel's end (kernel_data): an emulator may have no memory at all
 * where a board has a device (QEMU's raspi: the PWM), and a driver asks
 * before it writes. (old: l.s had no such entry: a probe of nothing
 * halted there, as any fault, the first sound of a program under QEMU.) */
volatile unsigned probing[2];

value io_probe(value off)
{
  volatile unsigned *p = (volatile unsigned *)(IO_BASE + Long_val(off));
  probing[1] = 0;
  probing[0] = 1;
  (void)*p;
  probing[0] = 0;
  return Val_bool(probing[1] == 0);
}

/* a kernel's fault: the machine stops, saying which and where (the
 * kernel is whichever is built on this machine: mini-xv6, mini-9pi).
 * A fault while it says so (the screen's bytes, the UART, another
 * core's fault meanwhile) comes back here: that second one is said on
 * the screen alone, and a third stops at once, so that the screen keeps
 * what was said. (The screen full of k, the message's first letter,
 * was mini-cc's: Ssa_gen's post-index access kept puts_'s s from
 * moving on.) */
static unsigned kfaults;

static void lw_hex(unsigned v)
{
  char hex[9];
  int i;
  for (i = 0; i < 8; i++) hex[i] = "0123456789abcdef"[(v >> (4 * (7 - i))) & 15];
  hex[8] = 0;
  lastwords(hex);
}

void kfault(int kind, unsigned lr)
{
  static const char *names[] = { "", "undefined instruction", "prefetch abort", "data abort" };
  unsigned far = fault_address(0);
  kfaults++;
  if (kfaults > 2) exit(3);
  if (kfaults == 2) {
    lastwords("\nand a kernel fault while saying it: ");
    lastwords(names[kind]);
    lastwords(", lr ");
    lw_hex(lr);
    lastwords(", far ");
    lw_hex(far);
    lastwords("\n");
    exit(3);
  }
  puts_("kernel fault: in the kernel, ");
  puts_(names[kind]);
  puts_(", lr ");
  puthex(lr);
  puts_(", far ");
  puthex(far);
  puts_("\n");
  exit(3);
}

/* a delay of [us] microseconds: the system timer's counter (CLO) */
void delay_us(unsigned us)
{
  volatile unsigned *clo = (volatile unsigned *)(IO_BASE + 0x3004);
  unsigned t = *clo;
  while (*clo - t < us)
    ;
}
