#include "cake/syscall.h"

static void dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (!v) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

int main(void)
{
    unsigned char buf[24] __attribute__((aligned(4096)));
    int fd = cake_open("/dev/input0", 11);
    if (fd < 0) { cake_puts("evtest: open fail\n"); return 1; }
    cake_puts("evtest: 5 event bekliyor, tuslara bas\n");
    for (int i = 0; i < 5; i++) {
        long n = cake_read(fd, buf, 24);
        if (n < 24) { cake_puts("evtest: short read\n"); return 1; }
        unsigned short type = buf[16] | (buf[17] << 8);
        unsigned short code = buf[18] | (buf[19] << 8);
        unsigned long value = buf[20] | (buf[21] << 8) |
                              (buf[22] << 16) | ((unsigned long)buf[23] << 24);
        cake_puts("ev type="); dec(type);
        cake_puts(" code="); dec(code);
        cake_puts(" value="); dec(value & 1);
        cake_puts("\n");
    }
    return 0;
}
