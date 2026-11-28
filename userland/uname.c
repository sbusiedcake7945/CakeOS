#include "cake/syscall.h"

struct sysinfo_s {
    unsigned long total, free, ticks, disk_total, disk_free;
    unsigned char cpu[48];
    char fs[8];
};

static char host[64];
static struct sysinfo_s si;

static void read_host(void)
{
    long fd = cake_open("/etc/hostname", 14);
    long n;
    if (fd < 0) { host[0] = 0; return; }
    n = cake_read(fd, host, 63);
    cake_close(fd);
    if (n <= 0) { host[0] = 0; return; }
    host[n] = 0;
    while (n > 0 && (host[n-1] == '\n' || host[n-1] == '\r' || host[n-1] == ' '))
        host[--n] = 0;
}

static int has(char *a, char c)
{
    int i;
    if (!a || a[0] != '-') return 0;
    for (i = 1; a[i]; i++)
        if (a[i] == c) return 1;
    return 0;
}

static void put_cpu(void)
{
    int i = 0;
    while (i < 48 && si.cpu[i]) { cake_write(1, &si.cpu[i], 1); i++; }
    if (i == 0) cake_puts("unknown");
}

int main(int argc, char **argv)
{
    int all = 0, any = 0, first = 1;
    int i;

    if (cake_sys3(11, (long)&si, 0, 0) != 0)
        return 1;
    read_host();

    for (i = 1; i < argc; i++) {
        if (has(argv[i], 'a')) all = 1;
        if (has(argv[i], 's') || has(argv[i], 'n') || has(argv[i], 'r') ||
            has(argv[i], 'v') || has(argv[i], 'm') || has(argv[i], 'p') ||
            has(argv[i], 'i') || has(argv[i], 'o'))
            any = 1;
    }
    if (!any && !all) { cake_puts("cakeOS\n"); return 0; }

    #define SEP do { if (!first) cake_puts(" "); first = 0; } while (0)

    if (all || (!all && any)) {
        for (i = 0; i < 8; i++) {
            char c = "snrvm pio"[i];
            int want;
            switch (c) {
            case 's': want = all || has(argv[1],'s'); break;
            default: want = 0; break;
            }
            (void)want;
        }
    }

    if (all) {
        cake_puts("cakeOS ");
        cake_puts(host[0] ? host : "cake");
        cake_puts(" 0.1 0.1 (x86_64) x86_64 ");
        put_cpu();
        cake_puts(" x86_64 cakeOS\n");
        return 0;
    }

    for (i = 1; i < argc; i++) {
        char *a = argv[i];
        int j;
        for (j = 1; a[j]; j++) {
            SEP;
            switch (a[j]) {
            case 's': cake_puts("cakeOS"); break;
            case 'n': cake_puts(host[0] ? host : "cake"); break;
            case 'r': cake_puts("0.1"); break;
            case 'v': cake_puts("0.1 (x86_64)"); break;
            case 'm': cake_puts("x86_64"); break;
            case 'p': put_cpu(); break;
            case 'i': cake_puts("x86_64"); break;
            case 'o': cake_puts("cakeOS"); break;
            default: first = 1; break;
            }
        }
    }
    cake_puts("\n");
    return 0;
}
