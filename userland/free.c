#include "cake/syscall.h"

struct sysinfo {
    unsigned long total, freeram, ticks, disk_total, disk_free;
    char vendor[12];
    char brand[48];
    char fstype[8];
};

static inline long cake_sysinfo(struct sysinfo *i)
{
    return cake_sys3(11, (long)i, 0, 0);
}

static void put_dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

static void put_mb(unsigned long bytes)
{
    put_dec(bytes / (1024 * 1024));
    cake_puts(" MiB");
}

int main(void)
{
    struct sysinfo si;
    unsigned long used, pct;

    if (cake_sysinfo(&si) < 0) {
        cake_puts("free: sysinfo basarisiz\n");
        return 1;
    }

    used = si.total - si.freeram;
    pct = si.total ? (used * 100) / si.total : 0;

    cake_puts("total memory: "); put_mb(si.total);   cake_puts("\n");
    cake_puts("used memory:  "); put_mb(used);        cake_puts("\n");
    cake_puts("free memory:  "); put_mb(si.freeram);  cake_puts("\n");
    cake_puts("usage:        "); put_dec(pct);        cake_puts("%\n");

    return 0;
}
