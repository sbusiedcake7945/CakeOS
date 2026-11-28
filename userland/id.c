#include "cake/syscall.h"

static inline long cake_getuid(void) { return cake_sys3(34, 0, 0, 0); }
static inline long cake_getgid(void) { return cake_sys3(35, 0, 0, 0); }

static void put_dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

int main(void)
{
    cake_puts("uid="); put_dec((unsigned long)cake_getuid());
    cake_puts(" gid="); put_dec((unsigned long)cake_getgid());
    cake_puts("\n");
    return 0;
}
