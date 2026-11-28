#include "cake/syscall.h"

static inline long cake_chown(const char *p, unsigned long l, unsigned long u, unsigned long g)
{
    return cake_sys3(38, (long)p, (long)l, (long)((g << 32) | u));
}

static unsigned long parsenum(const char *s)
{
    unsigned long v = 0;
    while (*s >= '0' && *s <= '9') { v = v * 10 + (*s - '0'); s++; }
    return v;
}

int main(int argc, char **argv)
{
    if (argc < 4) { cake_puts("kullanim: chown <uid> <gid> <dosya>\n"); return 1; }
    if (cake_chown(argv[3], cake_strlen(argv[3]), parsenum(argv[1]), parsenum(argv[2])) < 0) {
        cake_puts("chown: basarisiz\n");
        return 1;
    }
    return 0;
}
