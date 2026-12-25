/* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. */
/* A part of mini-ml's runtime: runtime.c includes it. */

/*****************************************************************************/
/* Marshal: a value as bytes, and back (lib_core's Marshal.ml in C) */
/*****************************************************************************/

/* OPTIMIZATION (marshal_c): Marshal.ml's writer and reader in C, the
 * same bytes; Marshal.ml says which one runs (its in_c) and keeps its
 * own, the readable one, that the tests compare with this. The format
 * is Marshal.ml's header comment. In ML, reading was 8.5% of mini-ld's
 * instructions when it links mini-asm (plan_9pi_self_speed.md): there
 * is a call and a bound check for each byte, and the table of the
 * blocks read is a value. With this C, that link takes 9.5% fewer
 * instructions.
 *
 * Nothing moves while either runs. The writer makes no ML value until
 * the end, and its table of the blocks met is the system's memory, by
 * their addresses. The reader first makes room in the old generation
 * for every word the header counts (as OCaml's intern.c), then makes
 * the blocks there, with no collection until it returns (gc.c's
 * no_collection); its table of the blocks read is the system's memory
 * too. On Plan 9 that memory is not given back (m_alloc's), so the
 * tables are kept from one call to the next, and grow by doubling. */

enum {
	Mheader = 20,
	Code_block = 0x80, Code_int = 0x40, Code_string = 0x20,
	Code_int8 = 0x00, Code_int16 = 0x01, Code_int32 = 0x02, Code_int64 = 0x03,
	Code_shared8 = 0x04, Code_shared16 = 0x05, Code_shared32 = 0x06,
	Code_floats32 = 0x07, Code_block32 = 0x08,
	Code_string8 = 0x09, Code_string32 = 0x0A,
	Code_double_big = 0x0B, Code_double_little = 0x0C, Code_floats8 = 0x0E,
	Code_custom = 0x12, Code_custom_len = 0x18, Code_custom_fixed = 0x19
};
static uchar mmagic[4] = { 0x84, 0x95, 0xA6, 0xBE };

/* p, a table of the system's memory of *cap bytes, with n bytes at
 * least: the same, or a larger one with p's bytes, the rest zeros */
static void*
m_grow(void *p, value *cap, value n)
{
	void *q;
	value old;

	if(n <= *cap)
		return p;
	old = *cap;
	*cap = n * 2 + 4096;
	q = m_alloc(*cap);
	if(p != nil){
		memmove(q, p, old);
		m_free(p, old);
	}
	return q;
}

/*****************************************************************************/
/* Writing */
/*****************************************************************************/

static uchar *wbuf;
static value wlen, wcap;
/* the blocks met: a slot's block (0 when free) and its number; used,
 * the slots taken in this call, for the next one to free */
static value *wkeys, *wnums, *wused;
static value wslots, wkeyscap, wnumscap, wusedcap;
static value wcount, wwords32, wwords64, wsharing;

static void
w_room(value n)
{
	wbuf = m_grow(wbuf, &wcap, wlen + n);
}

/* n's low bytes, 4 at most, the high one first (in a word: r_get) */
static void
w_put(uvalue n, int bytes)
{
	w_room(bytes);
	while(bytes-- > 0)
		wbuf[wlen++] = n >> (8 * bytes);
}

static void
w_put64(uvlong n)
{
	w_put(n >> 32, 4);
	w_put(n, 4);
}

static void
w_bytes(void *p, value n)
{
	w_room(n);
	memmove(wbuf + wlen, p, n);
	wlen += n;
}

/* (Marshal.ml's hash: an address's bits mixed, as blocks made together
 * are neighbours) */
static value
w_slot(value *keys, value slots, value v)
{
	uvalue h;

	h = ((uvalue)v >> 2) * 0x9E3779B;
	h = (h ^ (h >> 15)) & (slots - 1);
	while(keys[h] != 0 && keys[h] != v)
		h = (h + 1) & (slots - 1);
	return h;
}

static void
w_rehash(void)
{
	value *keys, *nums;
	value old, i, k, kc, nc;

	old = wslots;
	keys = wkeys;
	nums = wnums;
	wslots = old * 2;
	kc = nc = 0;
	wkeys = m_grow(nil, &kc, wslots * sizeof(value));
	wnums = m_grow(nil, &nc, wslots * sizeof(value));
	for(i = 0; i < wcount; i++){
		k = w_slot(wkeys, wslots, keys[wused[i]]);
		wkeys[k] = keys[wused[i]];
		wnums[k] = nums[wused[i]];
		wused[i] = k;
	}
	m_free(keys, wkeyscap);
	m_free(nums, wnumscap);
	wkeyscap = kc;
	wnumscap = nc;
}

/* v's number if it was written, or -1, and it gets the next */
static value
w_number(value v)
{
	value k;

	if(wcount * 2 >= wslots)
		w_rehash();
	k = w_slot(wkeys, wslots, v);
	if(wkeys[k] != 0)
		return wnums[k];
	wused = m_grow(wused, &wusedcap, (wcount + 1) * sizeof(value));
	wkeys[k] = v;
	wnums[k] = wcount;
	wused[wcount++] = k;
	return -1;
}

static void
w_int(value n)
{
	if(n >= 0 && n < 64)
		w_put(Code_int + n, 1);
	else if(n >= -128 && n < 128)
		w_put(Code_int8 << 8 | (n & 255), 2);
	else if(n >= -32768 && n < 32768){
		w_put(Code_int16, 1);
		w_put(n, 2);
	/* 31 bits, as OCaml: what a machine of 32 bits can read */
	}else if(n >= -((value)1 << 30) && n < ((value)1 << 30)){
		w_put(Code_int32, 1);
		w_put(n, 4);
	}else{
		w_put(Code_int64, 1);
		w_put64(n);
	}
}

static void
w_shared(value ago)
{
	if(ago < 256)
		w_put(Code_shared8 << 8 | ago, 2);
	else if(ago < 65536){
		w_put(Code_shared16, 1);
		w_put(ago, 2);
	}else{
		w_put(Code_shared32, 1);
		w_put(ago, 4);
	}
}

static void
w_value(value v)
{
	value n, i, tag, d;

	for(;;){
		if(Is_int(v)){
			w_int(Long_val(v));
			return;
		}
		n = Wosize(v);
		tag = Tag(v);
		if(n == 0){
			w_put(Code_block + tag, 1);
			return;
		}
		if(wsharing){
			d = w_number(v);
			if(d >= 0){
				w_shared(wcount - d);
				return;
			}
		}
		switch(tag){
		case String_tag:
			n = length(v);
			if(n < 32)
				w_put(Code_string + n, 1);
			else if(n < 256)
				w_put(Code_string8 << 8 | n, 2);
			else{
				w_put(Code_string32, 1);
				w_put(n, 4);
			}
			w_bytes(Bytes(v), n);
			wwords32 += 2 + n / 4;
			wwords64 += 2 + n / 8;
			return;
		case Double_tag:
			/* (the low byte first: the machine's order, on every ix's) */
			w_put(Code_double_little, 1);
			w_bytes(Bytes(v), 8);
			wwords32 += 3;
			wwords64 += 2;
			return;
		case Double_array_tag:
			n = Double_array_length(v);
			if(n < 256)
				w_put(Code_floats8 << 8 | n, 2);
			else{
				w_put(Code_floats32, 1);
				w_put(n, 4);
			}
			w_bytes(Bytes(v), n * 8);
			wwords32 += 1 + 2 * n;
			wwords64 += 1 + n;
			return;
		/* (OCaml's sizes: a custom block has a word more, its operations) */
		case Int64_tag:
			w_put(Code_custom_fixed, 1);
			w_put('_' << 16 | 'j' << 8, 3);
			w_put64(Int64_val(v));
			wwords32 += 4;
			wwords64 += 3;
			return;
		case Int32_tag:
			w_put(Code_custom_fixed, 1);
			w_put('_' << 16 | 'i' << 8, 3);
			w_put((uint)Int32_val(v), 4);
			wwords32 += 3;
			wwords64 += 3;
			return;
		case Closure_tag:
			raise_with(caml_exn_Invalid_argument, "output_value: functional value");
		}
		if(tag < 16 && n < 8)
			w_put(Code_block + tag + (n << 4), 1);
		else{
			w_put(Code_block32, 1);
			w_put((uvalue)n << 10 | tag, 4);
		}
		wwords32 += 1 + n;
		wwords64 += 1 + n;
		for(i = 0; i < n - 1; i++)
			w_value(Field(v, i));
		/* the last field in the loop: a long list is not a deep stack */
		v = Field(v, n - 1);
	}
}

value
ml_marshal_to_string(value v, value flags)
{
	value s, i, kc, nc;

	/* the slots of the last call freed (it may have raised) */
	for(i = 0; i < wcount; i++)
		wkeys[wused[i]] = 0;
	if(wslots == 0){
		wslots = 64;
		kc = nc = 0;
		wkeys = m_grow(nil, &kc, wslots * sizeof(value));
		wnums = m_grow(nil, &nc, wslots * sizeof(value));
		wkeyscap = kc;
		wnumscap = nc;
	}
	wcount = wwords32 = wwords64 = 0;
	/* No_sharing (the first constructor) not asked: a block met
	 * before is written as such */
	wsharing = 1;
	for(; !Is_int(flags); flags = Field(flags, 1))
		if(Field(flags, 0) == Val_int(0))
			wsharing = 0;
	wlen = 0;
	w_room(Mheader);
	wlen = Mheader;
	w_value(v);
	i = wlen;
	wlen = 0;
	w_bytes(mmagic, 4);
	w_put(i - Mheader, 4);
	w_put(wcount, 4);
	w_put(wwords32, 4);
	w_put(wwords64, 4);
	wlen = i;
	s = string_alloc(wlen);
	memmove(Bytes(s), wbuf, wlen);
	return s;
}

/*****************************************************************************/
/* Reading */
/*****************************************************************************/

static uchar *rsrc, *rend;
static value *robjs;
static value robjscap, rcount, rmax;

/* the reading undone, then failwith */
static void
r_fail(char *msg)
{
	no_collection = 0;
	ml_old_end(Val_unit);
	failwith(msg);
}

/* the next bytes, 4 at most, high one first. (In a word, not a
 * uvlong: on 32 bits mini-cc's shift of a uvlong is a call, and this
 * was 355 instructions a call in mini-ld's link on arm.) */
static uvalue
r_get(int bytes)
{
	uvalue n;

	if(rend - rsrc < bytes)
		r_fail("input_value: truncated object");
	for(n = 0; bytes-- > 0; rsrc++)
		n = n << 8 | *rsrc;
	return n;
}

/* the next 8 bytes */
static uvlong
r_get64(void)
{
	uvlong hi;

	hi = r_get(4);
	return hi << 32 | r_get(4);
}

/* the next bytes, 4 at most, as a signed number */
static value
r_signed(int bytes)
{
	int shift;

	shift = 8 * (W - bytes);
	return (value)(r_get(bytes) << shift) >> shift;
}

static value
r_numbered(value v)
{
	if(rcount < rmax)
		robjs[rcount] = v;
	rcount++;
	return v;
}

static value
r_shared(value ago)
{
	if(ago <= 0 || ago > rcount || rcount - ago >= rmax)
		r_fail("input_value: ill-formed message");
	return robjs[rcount - ago];
}

static value
r_string(value n)
{
	value s;

	if(rend - rsrc < n)
		r_fail("input_value: truncated object");
	s = string_alloc(n);
	memmove(Bytes(s), rsrc, n);
	rsrc += n;
	return r_numbered(s);
}

static value
r_floats(value n)
{
	value a;

	if(n < 0 || n > (rend - rsrc) / 8)
		r_fail("input_value: truncated object");
	if(n == 0)
		return r_numbered((value)(caml_atom0 + 1));
	a = ml_alloc(n * (sizeof(double) / W), Double_array_tag);
	memmove(Bytes(a), rsrc, n * 8);
	rsrc += n * 8;
	return r_numbered(a);
}

/* "_j" an int64, "_i" an int32; before its bytes, 12 of sizes if the
 * code says so */
static value
r_custom(int code)
{
	uchar *name;

	if(rend - rsrc < 3)
		r_fail("input_value: truncated object");
	name = rsrc;
	rsrc += code == Code_custom_len ? 15 : 3;
	if(name[0] == '_' && name[1] == 'j' && name[2] == 0)
		return r_numbered(copy_int64(r_get64()));
	if(name[0] == '_' && name[1] == 'i' && name[2] == 0)
		return r_numbered(copy_int32((int)r_get(4)));
	r_fail("input_value: unknown custom block");
	return 0;
}

/* the value read, into dest */
static void
r_value(value *dest)
{
	value v, n, i, tag;
	int code;

	for(;;){
		if(rsrc >= rend)
			r_fail("input_value: truncated object");
		code = *rsrc++;
		if(code >= Code_block){
			tag = code & 15;
			n = (code >> 4) & 7;
		}else if(code >= Code_int){
			*dest = Val_int(code & 63);
			return;
		}else if(code >= Code_string){
			*dest = r_string(code & 31);
			return;
		}else switch(code){
		case Code_int8: *dest = Val_long(r_signed(1)); return;
		case Code_int16: *dest = Val_long(r_signed(2)); return;
		case Code_int32: *dest = Val_long(r_signed(4)); return;
		case Code_int64:
			if(W == 4)
				r_fail("input_value: integer too large");
			*dest = Val_long((value)r_get64());
			return;
		case Code_shared8: *dest = r_shared(r_get(1)); return;
		case Code_shared16: *dest = r_shared(r_get(2)); return;
		case Code_shared32: *dest = r_shared(r_get(4)); return;
		case Code_block32:
			n = r_get(4);
			tag = n & 255;
			n = (uvalue)n >> 10;
			break;
		case Code_string8: *dest = r_string(r_get(1)); return;
		case Code_string32: *dest = r_string(r_get(4)); return;
		case Code_double_big:
			*dest = r_numbered(copy_double_bits(r_get64()));
			return;
		case Code_double_little:
			if(rend - rsrc < 8)
				r_fail("input_value: truncated object");
			v = copy_double_bits(0);
			memmove(Bytes(v), rsrc, 8);
			rsrc += 8;
			*dest = r_numbered(v);
			return;
		case Code_floats8: *dest = r_floats(r_get(1)); return;
		case Code_floats32: *dest = r_floats(r_get(4)); return;
		case Code_custom:
		case Code_custom_len:
		case Code_custom_fixed:
			*dest = r_custom(code);
			return;
		default:
			r_fail("input_value: ill-formed message");
		}
		/* a block: its fields but the last, then the last in the loop */
		if(n == 0){
			*dest = (value)(caml_atom0 + 1);
			return;
		}
		v = r_numbered(ml_alloc(n, tag));
		*dest = v;
		for(i = 0; i < n - 1; i++){
			/* (a small integer here, the commonest field, without a call) */
			if(rsrc < rend && *rsrc >= Code_int && *rsrc < Code_block)
				Field(v, i) = Val_int(*rsrc++ & 63);
			else
				r_value(&Field(v, i));
		}
		dest = &Field(v, n - 1);
	}
}

/* the header's i-th number, of the five */
static value
r_header(uchar *h, int i)
{
	h += 4 * i;
	return (value)((uint)h[0] << 24 | h[1] << 16 | h[2] << 8 | h[3]);
}

value
ml_marshal_from_string(value s, value ofs)
{
	uchar *h;
	value v, o, len, need;

	o = Long_val(ofs);
	if(o < 0 || o + Mheader > length(s))
		raise_with(caml_exn_Invalid_argument, "Marshal.from_string");
	h = Bytes(s) + o;
	if(memcmp(h, mmagic, 4) != 0)
		failwith("input_value: bad object");
	len = r_header(h, 1);
	if(len < 0 || o + Mheader + len > length(s))
		raise_with(caml_exn_Invalid_argument, "Marshal.from_string");
	rmax = r_header(h, 2);
	robjs = m_grow(robjs, &robjscap, (rmax + 1) * sizeof(value));
	/* room for every word, in the old generation (the collection
	 * moves the string); a large string's bytes are not in it */
	need = r_header(h, W == 8 ? 4 : 3) + 64;
	ml_old_begin(Val_unit);
	if(ml_hp + need > ml_limit){
		push(s);
		gc(need);
		s = pop();
	}
	no_collection = 1;
	rsrc = Bytes(s) + o + Mheader;
	rend = rsrc + len;
	rcount = 0;
	r_value(&v);
	no_collection = 0;
	ml_old_end(Val_unit);
	return v;
}
