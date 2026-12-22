/* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. */
/* A part of mini-ml's runtime: runtime.c includes it. */

/*****************************************************************************/
/* Bigarray: bytes past a block's largest size */
/*****************************************************************************/

/* A Bigarray.Array1 of chars or of int32s (lib_core's Bigarray, the
 * kinds mini-ml has) is a record of three fields, its data, its length
 * in bytes and the size of an element (ints: 1 or 4).
 * The data is a block of no pointers whose header does not hold its
 * size: on 32 bits a header holds 4M words (16 MB), and tiny-machine's
 * memory is 256 MB. The length is the record's, so the compiled code's
 * bounds check reads the field, not the header (Ir's BigGet and
 * BigSet). OCaml's bigarray is the same idea: a custom block holding
 * a pointer to memory from malloc, and its dimensions.
 *
 * The data is a large block (gc.c's large_alloc: the system's memory,
 * not copied, freed when a major collection does not reach it; on
 * Plan 9 the break's, a dead one kept to make another in). In a
 * kernel, which has no large blocks, it is an ordinary block in the
 * half, so no larger than the header allows. */

/* the data of n bytes, zeros */
value
ml_bigarray_data(value n)
{
	value words, b;

	if(Long_val(n) < 0)
		ml_raise_c(bound_exn);
	words = (Long_val(n) + W - 1) / W;
	if(words == 0)
		words = 1;
#ifdef LARGE
	if(words + 1 > YOUNG / 2)
		return large_alloc(words, String_tag);
#endif
	if((uvalue)words > Max_wosize)
		fatal("Fatal error: a Bigarray too large\n");
	b = ml_alloc(words, String_tag);
	memset((void*)b, 0, words * W);
	return b;
}

/* the data at an address: memory that is not the collector's, which
 * leaves a pointer outside its spaces as it is (gc.c's copy). A segment
 * attached: tiny-machine's memory on mini-9pi, mini-qemu's Tinycpu's
 * (Bigarray.Array1.at) */
value
ml_bigarray_at(value a)
{
	return (value)Long_val(a);
}

/* and the other way: a Bigarray's data's address, for a system call
 * that reads into it (Unix.read_bigarray). An int: on Plan 9 a
 * program's addresses are below 1 GB, which 31 bits hold; on a 32-bit
 * Linux one may not be */
value
ml_bigarray_address(value a)
{
	uvalue p = (uvalue)Field(a, 0);
	if(p >> (8 * sizeof(value) - 2))
		fatal("Fatal error: a Bigarray's address too large for an int\n");
	return Val_long(p);
}

#define Big_data(a) Bytes(Field(a, 0))
#define Big_dim(a) Long_val(Field(a, 1))
#define Big_size(a) Long_val(Field(a, 2))

/* Array1.fill */
value
ml_bigarray_fill(value a, value c)
{
	memset(Big_data(a), Long_val(c), Big_dim(a));
	return Val_unit;
}

/* the compiled code's when it is not in place (simple's, and ssa's
 * when there is no room for an int32's block); i to i+n-1 checked */
static uchar*
big_at(value a, value i, int n)
{
	value k;

	k = Long_val(i);
	if(k < 0 || k + n > Big_dim(a))
		ml_raise_c(bound_exn);
	return Big_data(a) + k;
}

value
ml_bigstring_get8(value a, value i)
{
	return Val_int(*big_at(a, i, 1));
}

value
ml_bigstring_set8(value a, value i, value v)
{
	*big_at(a, i, 1) = Long_val(v);
	return Val_unit;
}

value
ml_bigstring_get32(value a, value i)
{
	uchar *p;

	p = big_at(a, i, 4);
	return copy_int32(p[0] | (p[1] << 8) | (p[2] << 16) | ((uint)p[3] << 24));
}

value
ml_bigstring_set32(value a, value i, value v)
{
	uchar *p;
	uint n;

	p = big_at(a, i, 4);
	n = Int32_val(v);
	p[0] = n;
	p[1] = n >> 8;
	p[2] = n >> 16;
	p[3] = n >> 24;
	return Val_unit;
}

/* Array1.get and set where the compiler did not know the element's
 * kind (Lower, Typing.big_chars and big_int32s: a function on any
 * Bigarray), by the size in the array: a char or an int32 */
value
ml_bigarray_get(value a, value i)
{
	if(Big_size(a) == 1)
		return ml_bigstring_get8(a, i);
	return ml_bigstring_get32(a, Val_long(Long_val(i) * 4));
}

value
ml_bigarray_set(value a, value i, value v)
{
	if(Big_size(a) == 1)
		return ml_bigstring_set8(a, i, v);
	return ml_bigstring_set32(a, Val_long(Long_val(i) * 4), v);
}
