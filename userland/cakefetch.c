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

static long read_file(const char *path, char *buf, unsigned long cap)
{
    int fd = cake_open(path, cake_strlen(path));
    long n;
    if (fd < 0) return -1;
    n = cake_read(fd, buf, cap - 1);
    cake_close(fd);
    if (n < 0) return -1;
    buf[n] = 0;
    return n;
}

static void get_key(const char *buf, const char *key, char *out, unsigned long cap)
{
    unsigned long kl = cake_strlen(key), i = 0, o = 0;
    out[0] = 0;
    while (buf[i]) {
        unsigned long s = i, e, v, k;
        int match = 1;
        while (buf[i] && buf[i] != '\n') i++;
        e = i;
        if (buf[i] == '\n') i++;
        if (e - s <= kl || buf[s + kl] != '=') continue;
        for (k = 0; k < kl; k++)
            if (buf[s + k] != key[k]) { match = 0; break; }
        if (!match) continue;
        v = s + kl + 1;
        if (v < e && buf[v] == '"') {
            v++;
            if (e > v && buf[e - 1] == '"') e--;
        }
        for (k = v; k < e && o < cap - 1; k++) out[o++] = buf[k];
        out[o] = 0;
        return;
    }
}

int main(void)
{
    struct sysinfo si;
    unsigned long secs, used, pct;

    cake_sysinfo(&si);
    trim(si.brand);
    secs = si.ticks / 100;

    char osr[256], os_name[96], host[64];
    long hn;
    os_name[0] = 0;
    host[0] = 0;
    if (read_file("/etc/os-release", osr, sizeof osr) > 0)
        get_key(osr, "PRETTY_NAME", os_name, sizeof os_name);
    hn = read_file("/etc/hostname", host, sizeof host);
    if (hn > 0) {
        while (hn > 0 && (host[hn-1] == '\n' || host[hn-1] == '\r' || host[hn-1] == ' '))
            host[--hn] = 0;
    } else {
        host[0] = 0;
    }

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
    cake_puts("OS       -> ");
    cake_puts(os_name[0] ? os_name : "CakeOS 0.1");
    cake_puts("\n");
    cake_puts("Host     -> ");
    cake_puts(host[0] ? host : "cake");
    cake_puts("\n");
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
