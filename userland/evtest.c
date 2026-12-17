#include "cake/syscall.h"

static long parse_num(const char *s)
{
    long v = 0;
    while (*s >= '0' && *s <= '9') { v = v * 10 + (*s - '0'); s++; }
    return v;
}

static void dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

int main(void)
{
    char line[16];
    char path[16];
    unsigned char buf[24];
    long dev, fd;

    for (;;) {
        cake_puts("evtest: select device (0-7): ");
        long n = cake_read(0, line, 15);
        if (n <= 0) continue;
        while (n > 0 && (line[n-1] == '\n' || line[n-1] == '\r')) n--;
        line[n] = 0;
        if (n == 0) continue;
        dev = parse_num(line);
        if (dev < 0 || dev > 7) { cake_puts("evtest: invalid device\n"); continue; }
        break;
    }

    path[0] = '/'; path[1] = 'd'; path[2] = 'e'; path[3] = 'v'; path[4] = '/';
    path[5] = 'i'; path[6] = 'n'; path[7] = 'p'; path[8] = 'u'; path[9] = 't';
    path[10] = '0' + dev;
    path[11] = 0;

    fd = cake_open(path, 11);
    if (fd < 0) {
        cake_puts("evtest: cannot open: ");
        cake_puts(path);
        cake_puts("\n");
        return 1;
    }

    cake_puts("evtest: ");
    cake_puts(path);
    cake_puts(" open, press Esc to quit\n");

    for (;;) {
        long r = cake_read(fd, buf, 24);
        if (r < 24) continue;
        long type = buf[16] | (buf[17] << 8);
        long code = buf[18] | (buf[19] << 8);
        long value = buf[20] | (buf[21] << 8) |
                     (buf[22] << 16) | ((long)buf[23] << 24);
        if (type == 1 && value == 2) continue;
        cake_puts("ev  type="); dec(type);
        cake_puts("  code="); dec(code);
        cake_puts("  value="); dec(value);
        cake_puts("\n");
        if (type == 1 && code == 1 && value == 1) break;
    }
    cake_puts("evtest: closed\n");
    return 0;
}
