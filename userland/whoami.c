#include "cake/syscall.h"

static inline long cake_getuid(void) { return cake_sys3(34, 0, 0, 0); }

static long parse_num(const char *s) { long v = 0; while (*s >= '0' && *s <= '9') { v = v * 10 + (*s - '0'); s++; } return v; }
static void put_dec(long v)
{
    char b[24]; int n = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

static char pwbuf[2048];

int main(void)
{
    long uid = cake_getuid();
    long fd = cake_open("/etc/passwd", 11);
    if (fd >= 0) {
        long n = cake_read(fd, pwbuf, 2047);
        cake_close(fd);
        if (n > 0) {
            pwbuf[n] = 0;
            long i = 0;
            while (i < n) {
                long start = i;
                while (i < n && pwbuf[i] != '\n') i++;
                long end = i;
                if (i < n) i++;
                if (end == start) continue;
                pwbuf[end] = 0;
                char *f[6]; long fi = 0;
                f[fi++] = &pwbuf[start];
                long j = start;
                while (j < end && fi < 6) {
                    if (pwbuf[j] == ':') { pwbuf[j] = 0; f[fi++] = &pwbuf[j + 1]; }
                    j++;
                }
                if (fi >= 3 && parse_num(f[2]) == uid) {
                    cake_puts(f[0]);
                    cake_puts("\n");
                    return 0;
                }
            }
        }
    }
    cake_puts("uid=");
    put_dec(uid);
    cake_puts("\n");
    return 0;
}
