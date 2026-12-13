#include "cake/syscall.h"

static unsigned char buf[65536];
static char ob[32];
static int op;

static void flush(void)
{
    ob[op] = 0;
    cake_puts(ob);
    op = 0;
}

static void putc_(char c)
{
    if (op < 31) ob[op++] = c;
}

static void putu(unsigned long v)
{
    char t[32];
    int n = 0;
    if (v == 0) {
        putc_('0');
        return;
    }
    while (v) {
        t[n++] = '0' + (int)(v % 10);
        v /= 10;
    }
    while (n) putc_(t[--n]);
}

static int slen(const char *s)
{
    int n = 0;
    while (s[n]) n++;
    return n;
}

static unsigned long unum(const char *s)
{
    unsigned long v = 0;
    while (*s >= '0' && *s <= '9') {
        v = v * 10 + (unsigned long)(*s - '0');
        s++;
    }
    return v;
}

static const char *opt(const char *s, const char *key)
{
    int i = 0;
    while (key[i]) {
        if (s[i] != key[i]) return 0;
        i++;
    }
    return s + i;
}

static void die(const char *a, const char *b)
{
    cake_puts("dd: ");
    cake_puts(a);
    if (b) {
        cake_puts(" ");
        cake_puts(b);
    }
    cake_puts("\n");
}

int main(int argc, char **argv)
{
    const char *inp = 0;
    const char *outp = 0;
    unsigned long bs = 512;
    unsigned long count = 0;
    int have_count = 0;
    long infd, outfd, n, w;
    unsigned long done = 0;
    long i;

    for (i = 1; i < argc; i++) {
        const char *v;
        v = opt(argv[i], "if=");
        if (v) { inp = v; continue; }
        v = opt(argv[i], "of=");
        if (v) { outp = v; continue; }
        v = opt(argv[i], "bs=");
        if (v) { bs = unum(v); continue; }
        v = opt(argv[i], "count=");
        if (v) { count = unum(v); have_count = 1; continue; }
    }

    if (!inp || !outp) {
        die("need if= and of=", 0);
        return 1;
    }
    if (bs == 0 || bs > 65536) {
        die("bad bs", 0);
        return 1;
    }

    infd = cake_open(inp, slen(inp));
    if (infd < 0) {
        die("cannot open input", inp);
        return 1;
    }

    outfd = cake_open_w(outp, slen(outp));
    if (outfd < 0) {
        die("cannot open output", outp);
        cake_close(infd);
        return 1;
    }

    while (!have_count || done < count) {
        n = cake_read(infd, buf, bs);
        if (n < 0) {
            die("read failed", inp);
            cake_close(infd);
            cake_close(outfd);
            return 1;
        }
        if (n == 0) break;

        w = cake_write(outfd, buf, (unsigned long)n);
        if (w != n) {
            die("write failed", outp);
            cake_close(infd);
            cake_close(outfd);
            return 1;
        }

        done++;
    }

    cake_close(infd);
    cake_close(outfd);

    putu(done);
    putc_(' ');
    putu(bs);
    cake_puts(" byte blocks copied\n");
    flush();
    return 0;
}
