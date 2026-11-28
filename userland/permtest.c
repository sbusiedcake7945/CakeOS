#include "cake/syscall.h"

static inline long cake_setuid(long u) { return cake_sys3(36, u, 0, 0); }
static inline long cake_setgid(long g) { return cake_sys3(37, g, 0, 0); }
static inline long cake_getuid(void)   { return cake_sys3(34, 0, 0, 0); }

static unsigned long parsenum(const char *s)
{
    unsigned long v = 0;
    while (*s >= '0' && *s <= '9') { v = v * 10 + (*s - '0'); s++; }
    return v;
}

static void put_dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

int main(int argc, char **argv)
{
    if (argc < 3) { cake_puts("kullanim: permtest <uid> <dosya>\n"); return 1; }
    unsigned long uid = parsenum(argv[1]);
    if (cake_setgid((long)uid) < 0) { cake_puts("setgid basarisiz\n"); return 1; }
    if (cake_setuid((long)uid) < 0) { cake_puts("setuid basarisiz\n"); return 1; }
    cake_puts("uid=");
    put_dec((unsigned long)cake_getuid());
    cake_puts(" -> ");
    cake_puts(argv[2]);
    cake_puts(" : ");
    long fd = cake_open(argv[2], cake_strlen(argv[2]));
    if (fd < 0) {
        cake_puts("ERISIM YOK\n");
        return 1;
    }
    cake_puts("OK\n");
    cake_close(fd);
    return 0;
}
