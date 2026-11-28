#include "cake/syscall.h"

static inline long cake_sleep(unsigned long t)
{
    return cake_sys3(27, (long)t, 0, 0);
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
    unsigned long n = 10, i;
    if (argc > 1) {
        n = 0;
        for (i = 0; argv[1][i]; i++) n = n * 10 + (argv[1][i] - '0');
    }
    for (i = 0; i < n; i++) {
        cake_puts("tick ");
        put_dec(i);
        cake_puts("\n");
        cake_sleep(100);
    }
    cake_puts("tick bitti\n");
    return 0;
}
