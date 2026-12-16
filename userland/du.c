#include "cake/syscall.h"

struct dirent {
    unsigned long nlen, ino, size, flags;
    char name[64];
};

static inline long cake_readdir(unsigned long ino, unsigned long idx, struct dirent *e)
{
    return cake_sys3(8, (long)ino, (long)idx, (long)e);
}

static inline long cake_lookup(const char *p, unsigned long len)
{
    return cake_sys3(10, (long)p, (long)len, 0);
}

static char path[256];
static int plen;

static void putnum(unsigned long v)
{
    char b[24];
    int i = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v > 0 && i < 23) { b[i++] = (char)('0' + (v % 10)); v /= 10; }
    while (i > 0) { char t[2]; t[0] = b[--i]; t[1] = 0; cake_puts(t); }
}

static unsigned long walk(int depth)
{
    struct dirent e;
    unsigned long total = 0;
    long r;
    long ino = cake_lookup(path, (unsigned long)plen);
    if (ino < 0) return 0;
    for (unsigned long i = 0; ; i++) {
        r = cake_readdir((unsigned long)ino, i, &e);
        if (r <= 0) break;
        if (e.nlen == 0) continue;
        if (e.nlen == 1 && e.name[0] == '.') continue;
        if (e.nlen == 2 && e.name[0] == '.' && e.name[1] == '.') continue;
        {
            int old = plen;
            unsigned long base = total;
            if (plen > 1) path[plen++] = '/';
            for (unsigned long k = 0; k < e.nlen && plen < 250; k++) path[plen++] = e.name[k];
            path[plen] = 0;
            if (e.flags & 1) {
                if (depth < 8) total += walk(depth + 1);
            } else {
                total += e.size;
            }
            if (depth == 0) {
                putnum((total - base + 1023) / 1024);
                cake_puts(" KiB ");
                cake_puts(path);
                cake_puts("\n");
            }
            plen = old;
            path[plen] = 0;
        }
    }
    return total;
}

int main(int argc, char **argv)
{
    unsigned long t;
    if (argc > 1 && argv[1] && argv[1][0]) {
        int i = 0;
        while (argv[1][i] && plen < 250) path[plen++] = argv[1][i++];
    } else {
        cake_getcwd(path, 256);
        plen = (int)cake_strlen(path);
    }
    path[plen] = 0;
    if (plen == 0) { path[0] = '/'; plen = 1; path[1] = 0; }
    t = walk(0);
    putnum((t + 1023) / 1024);
    cake_puts(" KiB total\n");
    return 0;
}
