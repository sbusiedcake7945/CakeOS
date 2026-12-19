#include "cake/syscall.h"

static inline long cake_mmap_fb(long fd, long len)
{
    return cake_sys3(65, fd, len, 0);
}

int main(void)
{
    long fd = cake_open("/dev/fb0", 8);
    unsigned char *fb;
    long i;
    if (fd < 0) { cake_puts("fbtest: cannot open /dev/fb0\n"); return 1; }
    fb = (unsigned char *)cake_mmap_fb(fd, 0);
    if ((long)fb < 0) { cake_puts("fbtest: mmap failed\n"); return 1; }
    for (i = 0; i < 6400; i++) fb[i] = 0xFF;
    cake_puts("fbtest: painted\n");
    return 0;
}
