#include "cake/syscall.h"

static inline long cake_chmod(const char *p, unsigned long l, unsigned long m)
{
    return cake_sys3(39, (long)p, (long)l, (long)m);
}

static unsigned long parseoct(const char *s)
{
    unsigned long v = 0;
    while (*s >= '0' && *s <= '7') { v = v * 8 + (*s - '0'); s++; }
    return v;
}

int main(int argc, char **argv)
{
    if (argc < 3) { cake_puts("kullanim: chmod <oktal> <dosya>\n"); return 1; }
    if (cake_chmod(argv[2], cake_strlen(argv[2]), parseoct(argv[1])) < 0) {
        cake_puts("chmod: basarisiz\n");
        return 1;
    }
    return 0;
}
