/* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. */
/* A part of mini-ml's runtime: runtime.c includes it. */

/*****************************************************************************/
/* compare and hash */
/*****************************************************************************/

/* OCaml's compare: integers before blocks, then the tags, strings by
 * their bytes, the other blocks by their sizes then their fields.
 * Floats have two orders. compare's is total: a nan equal to itself and
 * below the others. The relations' (=, <...) is IEEE's: a nan is
 * unordered with any float, itself too, which cmp_unordered says, and
 * then no relation holds but <>; so there a value is not known equal
 * to itself before its floats are looked at. */
static int cmp_total, cmp_unordered;

static value
cmp(value a, value b)
{
	value ta, tb, n, m, i, c;
	double x, y;

top:
	if(a == b && cmp_total)
		return 0;
	if(Is_int(a)){
		if(Is_int(b))
			return a < b ? -1 : a > b;
		return -1;
	}
	if(Is_int(b))
		return 1;
	ta = Tag(a);
	tb = Tag(b);
	if(ta != tb)
		return ta < tb ? -1 : 1;
	if(ta == String_tag){
		if(a == b)
			return 0;
		n = length(a);
		m = length(b);
		/* OPTIMIZATION: a word at a time while the two are the same,
		 * the words both have whole; then the bytes (names compared by
		 * Hashtbl and List.assoc: mini-ml compiling its Typing.ml spent
		 * 5% of its instructions in cmp).
		 * old: i = 0, the bytes' loop alone */
		for(i = 0; i + W <= n && i + W <= m && Field(a, i / W) == Field(b, i / W); i += W)
			;
		for(; i < n && i < m; i++)
			if(Bytes(a)[i] != Bytes(b)[i])
				return Bytes(a)[i] < Bytes(b)[i] ? -1 : 1;
		return n < m ? -1 : n > m ? 1 : 0;
	}
	if(ta == Double_tag){
		x = Double_val(a);
		y = Double_val(b);
		if(x < y) return -1;
		if(x > y) return 1;
		if(x == y) return 0;
		if(!cmp_total){
			cmp_unordered = 1;
			return 1;
		}
		return x == x ? 1 : y == y ? -1 : 0;
	}
	/* a Float.Array: its lengths, then its floats as two floats' */
	if(ta == Double_array_tag){
		n = Double_array_length(a);
		m = Double_array_length(b);
		if(n != m)
			return n < m ? -1 : 1;
		for(i = 0; i < n; i++){
			x = ((double*)a)[i];
			y = ((double*)b)[i];
			if(x < y) return -1;
			if(x > y) return 1;
			if(x == y) continue;
			if(!cmp_total){
				cmp_unordered = 1;
				return 1;
			}
			if(x == x) return 1;
			if(y == y) return -1;
		}
		return 0;
	}
	if(ta == Int64_tag)
		return Int64_val(a) < Int64_val(b) ? -1 : Int64_val(a) > Int64_val(b) ? 1 : 0;
	if(ta == Int32_tag)
		return Int32_val(a) < Int32_val(b) ? -1 : Int32_val(a) > Int32_val(b) ? 1 : 0;
	if(ta == Closure_tag)
		raise_with(caml_exn_Invalid_argument, "equal: functional value");
	n = Wosize(a);
	m = Wosize(b);
	if(n != m)
		return n < m ? -1 : 1;
	if(n == 0)
		return 0;
	for(i = 0; i < n - 1; i++){
		c = cmp(Field(a, i), Field(b, i));
		if(c != 0)
			return c;
	}
	/* the last field without a call: a long list is not a deep stack */
	a = Field(a, n - 1);
	b = Field(b, n - 1);
	goto top;
}

value
compare(value a, value b)
{
	cmp_total = 1;
	return Val_int(cmp(a, b));
}

/* the relations, of two values not both integers (the compiled code
 * compares those) */
static value
relation(value a, value b)
{
	cmp_total = 0;
	cmp_unordered = 0;
	return cmp(a, b);
}

/* OPTIMIZATION (strings): two strings compared by strings.c's
 * string_equal, a word a turn, not cmp's walk (Lower calls it for = and
 * <> on strings it knows; these for strings it does not, List.assoc's).
 * old: relation's cmp for both */
#define Both_strings(a, b) \
	(!Is_int(a) && !Is_int(b) && Tag(a) == String_tag && Tag(b) == String_tag)

value
ml_equal(value a, value b)
{
	if(Both_strings(a, b))
		return Val_bool(string_equal(a, b));
	return Val_bool(relation(a, b) == 0 && !cmp_unordered);
}

value
ml_notequal(value a, value b)
{
	if(Both_strings(a, b))
		return Val_bool(!string_equal(a, b));
	return Val_bool(relation(a, b) != 0 || cmp_unordered);
}
value ml_lessthan(value a, value b) { return Val_bool(relation(a, b) < 0 && !cmp_unordered); }
value ml_lessequal(value a, value b) { return Val_bool(relation(a, b) <= 0 && !cmp_unordered); }
value ml_greaterthan(value a, value b) { return Val_bool(relation(a, b) > 0 && !cmp_unordered); }
value ml_greaterequal(value a, value b) { return Val_bool(relation(a, b) >= 0 && !cmp_unordered); }

/* Hashtbl.hash: a bounded walk, breadth first, as OCaml's (4.00 on):
 * the values in a queue, a block's fields after it in their order, at
 * most limit of them; count meaningful ones (ints, strings, floats)
 * mixed in, a block's tag and size mixed in but not counted.
 * old: ocaml-light's hash.c, depth first from a block's last field,
 * blocks counted: an element of mini-netscape's tree was hashed by its
 * last descendants' values, and Hacker News's comments' rows, alike
 * at their end, were 13,852 of a page's 27,841 elements in one bucket
 * (868 by OCaml's walk) */
#define Alpha 65599
#define Beta 19
#define HASH_QUEUE 256

value
hash_univ_param(value count, value limit, value obj)
{
	value queue[HASH_QUEUE];
	value v, i, n, rd, wr, num, sz;
	uvalue acc;
	double d;

	acc = 0;
	num = Long_val(count);
	sz = Long_val(limit);
	if(sz < 0 || sz > HASH_QUEUE)
		sz = HASH_QUEUE;
	rd = 0;
	wr = 0;
	if(sz > 0)
		queue[wr++] = obj;
	while(rd < wr && num > 0){
		v = queue[rd++];
		if(Is_int(v)){
			num--;
			acc = acc * Alpha + Long_val(v);
			continue;
		}
		switch(Tag(v)){
		case String_tag:
			/* OPTIMIZATION: 4 bytes a turn, as one 32-bit number, the
			 * same on a 32-bit and a 64-bit machine (Hashtbl's mix
			 * keeps the low 30 bits); the last ones a byte each
			 * (mini-ld's link: 2.7 million bytes hashed, a multiply
			 * and 12 more instructions each).
			 * old: for(i = length(v) - 1; i >= 0; i--)
			 *		acc = acc * Alpha + Bytes(v)[i]; */
			num--;
			n = length(v);
			for(i = 0; i + 4 <= n; i += 4)
				acc = acc * Alpha + ((unsigned int*)Bytes(v))[i / 4];
			for(; i < n; i++)
				acc = acc * Alpha + Bytes(v)[i];
			break;
		case Double_tag:
			/* all its bytes, -0.0 as 0.0 (compare's equal).
			 * old: its first W, the low half of a float on a 32-bit
			 * board, zero for 1.0, 0.5 or 120.0: mini-netscape's
			 * shapes, records of such floats, were most in one bucket
			 * of Redraw's table, 36 compared at each look */
			num--;
			d = Double_val(v);
			if(d == 0.0)
				d = 0.0;
			/* (its two halves, as a string's words) */
			for(i = 1; i >= 0; i--)
				acc = acc * Alpha + ((unsigned int*)&d)[i];
			break;
		case Int32_tag:
		case Int64_tag:
			num--;
			for(i = (Tag(v) == Int64_tag ? 2 : 1) - 1; i >= 0; i--)
				acc = acc * Alpha + ((unsigned int*)Bytes(v))[i];
			break;
		case Closure_tag:
			break;
		default:
			n = Wosize(v);
			acc = acc * Beta + Tag(v);
			acc = acc * Beta + n;
			/* (fields that are values: the collector's < 251) */
			if(Tag(v) < 251)
				for(i = 0; i < n && wr < sz; i++)
					queue[wr++] = Field(v, i);
			break;
		}
	}
	return Val_int(acc & (((uvalue)1 << (8 * W - 2)) - 1));
}
