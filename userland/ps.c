#include "cake/syscall.h"

struct pinfo {
    unsigned long pid, ppid, cr3, state;
    char name[16];
};

static inline long cake_getpid(void)
{
    return cake_sys3(24, 0, 0, 0);
}

static inline long cake_procinfo(long i, struct pinfo *p)
{
    return cake_sys3(26, i, (long)p, 0);
}

static void put_dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

static void put_hex(unsigned long v)
{
    const char *h = "0123456789abcdef";
    char b[20];
    int n = 0;
    cake_puts("0x");
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = h[v & 15]; v >>= 4; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

static int slen(const char *s)
{
    int i = 0;
    while (s[i]) i++;
    return i;
}

static void col(const char *s, int w)
{
    cake_puts(s);
    for (int i = slen(s); i < w; i++) cake_puts(" ");
}

static void col_dec(unsigned long v, int w)
{
    char b[24];
    int n = 0;
    if (v == 0) b[n++] = '0';
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    b[n] = 0;
    for (int i = 0; i < n / 2; i++) {
        char t = b[i]; b[i] = b[n-1-i]; b[n-1-i] = t;
    }
    col(b, w);
}

static void col_name(const char *s, int w)
{
    char b[17];
    int n = 0;
    while (n < 16 && s[n] && s[n] != ' ') { b[n] = s[n]; n++; }
    b[n] = 0;
    col(b, w);
}

static const char *sname(unsigned long s)
{
    switch (s) {
        case 1: return "run";
        case 2: return "ready";
        case 3: return "block";
        case 4: return "zombie";
        default: return "free";
    }
}

int main(void)
{
    struct pinfo p;

    cake_puts("current pid: ");
    put_dec((unsigned long)cake_getpid());
    cake_puts("\n\n");

    col("PID", 6);
    col("PPID", 7);
    col("STATE", 9);
    col("NAME", 14);
    cake_puts("CR3\n");

    for (long i = 0; i < 64; i++) {
        if (cake_procinfo(i, &p) != 1) continue;
        col_dec(p.pid, 6);
        col_dec(p.ppid, 7);
        col(sname(p.state), 9);
        col_name(p.name, 14);
        put_hex(p.cr3);
        cake_puts("\n");
    }
    return 0;
}
