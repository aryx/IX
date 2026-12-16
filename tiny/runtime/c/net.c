// Claude Code, Copyright (C) 2026 Yoann Padioleau, LGPL (see TinyC.ml)
//
// reach(host, port): dial, by an address ("10.0.0.1") or by a name
// ("example.com"). A name's address is asked by DNS (RFC 1035) of the
// wire's other end, in a datagram to its port 53: the query sent again
// each second, three times, and the first address of the answer. Who
// has names is the other end (tiny-machine -net-out asks its host; on
// a wire alone, every name is tiny-machine's own).
//
// A query: an ID, the flags (recursion desired), one question, the
// name as labels (07 example 03 com 00), its type and class (A, IN).
// An answer: the same, then its records, each a name (labels, or a
// pointer of two bytes, c0 and an offset), a type, a class, a time to
// live, the data's length and the data; an alias (type 5) may come
// before the address (type 1, 4 bytes).
#include "user.h"

// the index after the name at i in a's n bytes, -1 past the end
static int
skip(uchar *a, int i, int n)
{
	while(i < n && a[i] != 0 && a[i] < 0xc0)
		i += 1 + a[i];
	if(i >= n)
		return -1;
	return a[i] == 0 ? i + 1 : i + 2;
}

static int
get16(uchar *a, int i)
{
	return (a[i] << 8) | a[i + 1];
}

// the address of name in address, "" when it has none; -1 when nothing
// answers
static int
lookup(char *name, char *address)
{
	uchar q[300], a[512];
	char *p, *l;
	int fd, n, i, k, t, tries, records;

	if(strlen(name) > 250)
		return -1;
	memset(q, 0, 12);
	q[0] = 0x12;
	q[1] = 0x34;
	q[2] = 1;
	q[5] = 1;
	i = 12;
	for(p = name; *p != 0; p = l){
		for(l = p; *l != 0 && *l != '.'; l++)
			;
		q[i] = l - p;
		for(k = 0; k < l - p; k++)
			q[i + 1 + k] = p[k];
		i += 1 + (l - p);
		if(*l == '.')
			l++;
	}
	q[i++] = 0;
	q[i++] = 0;
	q[i++] = 1;
	q[i++] = 0;
	q[i++] = 1;
	fd = dial("udp!10.0.0.1", 53);
	if(fd < 0)
		return -1;
	n = -1;
	for(tries = 0; tries < 3 && n < 0; tries++){
		write(fd, (char*)q, i);
		t = ticks() + 400;
		while(n < 0 && ready(&fd, 1, t) >= 0){
			n = read(fd, (char*)a, sizeof a);
			if(n < 12 || a[0] != 0x12 || a[1] != 0x34 || !(a[2] & 0x80))
				n = -1;
		}
	}
	close(fd);
	if(n < 0)
		return -1;
	address[0] = 0;
	i = skip(a, 12, n) + 4;
	for(records = get16(a, 6); records > 0 && i > 4; records--){
		i = skip(a, i, n);
		if(i < 0 || i + 10 > n)
			break;
		k = get16(a, i + 8);
		if(get16(a, i) == 1 && k == 4 && i + 14 <= n){
			sprint(address, "%d.%d.%d.%d", a[i + 10], a[i + 11], a[i + 12], a[i + 13]);
			break;
		}
		i += 10 + k;
	}
	return 0;
}

int
reach(char *host, int port)
{
	char address[16], *p;

	for(p = host; *p == '.' || (*p >= '0' && *p <= '9'); p++)
		;
	if(*p == 0)
		return dial(host, port);
	if(lookup(host, address) < 0 || address[0] == 0)
		return -1;
	return dial(address, port);
}
