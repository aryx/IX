(* tiny-machine's memory, as tiny-kernel's ML reaches it: its bytes and
 * words, copies, and kdraw.s's rows for KGraphics. On tiny-machine the
 * names are externals (../machine/KRaw.ml), here an array's (KRaw.ml beside
 * this file), where KGraphics, KAudio and KFS run on the host.
 *
 * Every access names an area, a region of the kernel's memory, whose
 * type says the cap it needs, as a device's does (KMachine.dev#):
 *
 *     KRaw.peekb caps fs_area a     types only if caps has Kcap.fs
 *
 * So the right to reach a region is its cap, which its module's
 * functions already take (KFS's fs, KGraphics's screen, KAudio's
 * sound); no module holds a cap of all the memory. A copy between two
 * areas needs both caps: the two areas' 'c are one type.
 *
 * The areas are made here alone, the kernel's memory map
 * (TinyKernel.mli's):
 *
 *     0x000000   image_area       the image's files (Kcap.fs)
 *     0x000000   font_area        the image again, for its font (Kcap.screen)
 *     0xa00000   fs_area          the file system's buffers (Kcap.fs)
 *     0xb40000   trapframes_area  the processes' registers
 *     0xb41000   mailbox_area     the cores' mailboxes (Kcap.switch)
 *     0xb50000   net_area         a packet (Kcap.network)
 *     0xb51000   pages_area       the pages' users (Kcap.user)
 *     0xb60000   bounce_area      the bounce buffer (Kcap.user)
 *     0xc00000   ring_area        the speaker's ring (Kcap.sound)
 *     0xd00000   screen_area      the images and the screen
 *    0x2000000   user_area        the processes' memory (Kcap.user)
 *
 * An area is also its bounds, and every access checks that its bytes
 * are inside, failing otherwise (on tiny-machine the kernel stops).
 * Here on the host it found KFS's test and tiny-mkfs writing their
 * files' bytes in fs_area's name at 1 MB, the image's region. On
 * tiny-machine a byte's and a word's check is in kruntime.c, the
 * others' in ../machine/KRaw.ml; a cap is still erased by tiny-ml
 * (plan_tiny_ml_erasure.md), an area is passed. A loop where a check
 * per byte or row costs (a sound's samples, a rectangle's rows) checks
 * its range once by inside and goes unchecked (unsafe_), in the
 * functions analyze.dl lists. The checks cost the kernel 5% to 9%
 * (KernelSpeed_test.sh, 2026-12-08, plan_kernel_caps.md).
 *
 * analyze.dl also refuses an external of raw memory outside KRaw and
 * KMachine, which no type can stop.
 *)

type 'c area
val image_area : < Kcap.fs; .. > area
val font_area : < Kcap.screen; .. > area
val fs_area : < Kcap.fs; .. > area
val trapframes_area : < Kcap.trapframes; .. > area
val mailbox_area : < Kcap.switch; .. > area
val net_area : < Kcap.network; .. > area
val pages_area : < Kcap.user; .. > area
val bounce_area : < Kcap.user; .. > area
val ring_area : < Kcap.sound; .. > area
val screen_area : < Kcap.screen; .. > area
val user_area : < Kcap.user; .. > area
(* the areas' addresses, which KMachine, KMemory and KCalls name *)
val fs_at : int
val trapframes_at : int
val mailbox_at : int
val net_at : int
val pages_at : int
val bounce_at : int
val ring_at : int

(* a byte, a word (4 bytes, the low first, at a multiple of 4: the
 * machine reads the word the address is in) *)
val peekb : 'c -> 'c area -> int -> int
val pokeb : 'c -> 'c area -> int -> int -> unit
val peek : 'c -> 'c area -> int -> int
val poke : 'c -> 'c area -> int -> int -> unit

(* [inside a at n]: n bytes at at are inside a, or a failure (on
 * tiny-machine, the kernel stops). [unsafe_peekb] and [unsafe_pokeb]:
 * a byte not checked, for a loop over a range checked once by inside;
 * unsafe_row_copy and unsafe_row_fill, row_copy's and row_fill's, for
 * rows whose span was. The addresses could be anywhere, so analyze.dl
 * lists the functions that may use them, each with why. *)
val inside : 'c area -> int -> int -> unit
val unsafe_peekb : 'c -> 'c area -> int -> int
val unsafe_pokeb : 'c -> 'c area -> int -> int -> unit
val unsafe_row_copy : 'c -> 'c area -> int -> 'c area -> int -> int -> unit
val unsafe_row_fill : 'c -> 'c area -> int -> int -> int -> unit

(* [copy caps da dst sa src n] and [zero caps a at n]: n bytes, a
 * multiple of 4 (kcopy.s's) *)
val copy : 'c -> 'c area -> int -> 'c area -> int -> int -> unit
val zero : 'c -> 'c area -> int -> int -> unit

(* A row's n bytes: copied from the first, filled with a colour, given
 * a colour where the mask's byte is not 0, mixed by a mask's levels
 * through a table (kdraw.s's). *)
val row_copy : 'c -> 'c area -> int -> 'c area -> int -> int -> unit
val row_fill : 'c -> 'c area -> int -> int -> int -> unit
val row_mask : 'c -> 'c area -> int -> int -> int -> int -> unit
val row_mix : 'c -> 'c area -> int -> int -> int -> int -> unit

(* [glyphs caps a dst width colour font s n]: a text's n characters
 * from dst, in an image width wide, through the font's mask (1024
 * wide, character c at column 8c), in a colour; glyphs_mixed mixed by
 * a table instead *)
val glyphs :
  'c -> 'c area -> int -> int -> int -> int -> string -> int -> unit
val glyphs_mixed :
  'c -> 'c area -> int -> int -> int -> int -> string -> int -> unit

(* [mix_table caps a at ink palette]: a colour's mixes, 4 rows of 256
 * bytes at at, from the palette's red, green and blue (3 bytes a
 * colour) at palette *)
val mix_table : 'c -> 'c area -> int -> int -> int -> unit

(* a string's n bytes from off, to memory at dst; memory's n bytes at a,
 * as a string *)
val row_bytes : 'c -> 'c area -> string -> int -> int -> int -> unit
val row_string : 'c -> 'c area -> int -> int -> string

(* The host's alone: the memory, an array of 16 MB; the screen, w by h,
 * as a PPM, the bytes tiny-machine -screen writes. *)
val mem : Bytes.t
val ppm : int -> int -> string
