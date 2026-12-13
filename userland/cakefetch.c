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

static void trim(char *s)
{
    int i = 0, j = 0;
    while (s[i] == ' ') i++;
    while (s[i]) s[j++] = s[i++];
    s[j] = 0;
    while (j > 0 && s[j-1] == ' ') s[--j] = 0;
}

int main(void)
{
    struct sysinfo si;
    unsigned long secs, used, pct;

    cake_sysinfo(&si);
    trim(si.brand);
    secs = si.ticks / 100;

    cake_puts("\n");
    cake_puts("\n");
    cake_puts("\033[33m");
    cake_puts("        i   i   i\n");
    cake_puts("        |   |   |\n");
    cake_puts("      .-----------.\n");
    cake_puts("     |  ~~~~~~~~~  |\n");
    cake_puts("     |   cakeOS    |\n");
    cake_puts("     '-------------'\n");
    cake_puts("\033[0m");
    cake_puts("\n");
    cake_puts("OS       -> cakeOS 0.1 x86_64\n");
    cake_puts("Host     -> QEMU x86_64\n");
    cake_puts("Kernel   -> cake (Ada)\n");
    cake_puts("Init     -> init.cx\n");
    cake_puts("Uptime   -> ");
    if (secs >= 3600) { put_dec(secs / 3600); cake_puts(" hours, "); }
    put_dec((secs % 3600) / 60); cake_puts(" mins, ");
    put_dec(secs % 60); cake_puts(" secs\n");
    cake_puts("Shell    -> sh\n");
    cake_puts("Editor   -> edit\n");
    cake_puts("Terminal -> serial (COM1)\n");
    cake_puts("CPU      -> ");
    if (si.brand[0]) cake_puts(si.brand);
    else cake_puts(si.vendor);
    cake_puts("\n");
    cake_puts("GPU      -> VGA (QEMU std)\n");
    used = si.total - si.freeram;
    pct = si.total ? (used * 100) / si.total : 0;
    cake_puts("Memory   -> "); put_mb(used); cake_puts(" / "); put_mb(si.total);
    cake_puts(" ("); put_dec(pct); cake_puts("%)\n");
    used = si.disk_total - si.disk_free;
    pct = si.disk_total ? (used * 100) / si.disk_total : 0;
    cake_puts("Disk (/) -> "); put_mb(used); cake_puts(" / "); put_mb(si.disk_total);
    cake_puts(" ("); put_dec(pct); cake_puts("%) - ");
    {
        char fs[9];
        int k = 0;
        while (k < 8 && si.fstype[k] != ' ' && si.fstype[k] != 0) {
            fs[k] = si.fstype[k];
            k++;
        }
        fs[k] = 0;
        cake_puts(fs);
    }
    cake_puts("\n");
    cake_puts("Syscall  -> int 0x80\n");
    cake_puts("Locale   -> C\n");
    cake_puts("\n");
    return 0;
}
