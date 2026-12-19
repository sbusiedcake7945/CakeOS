#include "cake/syscall.h"

static inline long cake_unlink(const char *n, unsigned long l) { return cake_sys3(14, (long)n, (long)l, 0); }
static inline long cake_create(const char *n, unsigned long l) { return cake_sys3(13, (long)n, (long)l, 0); }

int main(int argc, char **argv)
{
    if (argc < 3) { cake_puts("usage: mv <source> <target>\n"); return 1; }
    long src = cake_open(argv[1], cake_strlen(argv[1]));
    if (src < 0) { cake_puts("mv: unable to open: "); cake_puts(argv[1]); cake_puts("\n"); return 1; }
    cake_unlink(argv[2], cake_strlen(argv[2]));
    cake_create(argv[2], cake_strlen(argv[2]));
    long dst = cake_open(argv[2], cake_strlen(argv[2]));
    if (dst < 0) { cake_puts("mv: cannot create: "); cake_puts(argv[2]); cake_puts("\n"); cake_close(src); return 1; }
    char buf[2048];
    long n;
    while ((n = cake_read(src, buf, 2048)) > 0) cake_write(dst, buf, n);
    cake_close(src);
    cake_close(dst);
    cake_unlink(argv[1], cake_strlen(argv[1]));
    return 0;
}
