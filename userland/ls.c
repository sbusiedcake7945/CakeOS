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

int main(int argc, char **argv)
{
    unsigned long dir = 0;
    struct dirent e;
    long r;
    char cwd[96];

    if (argc > 1 && argv[1] && argv[1][0]) {
        r = cake_lookup(argv[1], cake_strlen(argv[1]));
        if (r < 0) {
            cake_puts("ls: bulunamadi: ");
            cake_puts(argv[1]);
            cake_puts("\n");
            return 1;
        }
        dir = (unsigned long)r;
    } else {
        cake_getcwd(cwd, 96);
        r = cake_lookup(cwd, cake_strlen(cwd));
        if (r >= 0) dir = (unsigned long)r;
    }

    char names[128][20];
    unsigned long nl[128];
    unsigned long cnt = 0, maxw = 0;
    for (unsigned long i = 0; ; i++) {
        r = cake_readdir(dir, i, &e);
        if (r <= 0) break;
        if (e.nlen == 0 || cnt >= 128) continue;
        unsigned long L = e.nlen + ((e.flags & 1) ? 1 : 0);
        if (L > 19) L = 19;
        for (unsigned long k = 0; k < e.nlen && k < 19; k++)
            names[cnt][k] = e.name[k];
        if ((e.flags & 1) && e.nlen < 19) names[cnt][e.nlen] = '/';
        nl[cnt] = L;
        if (L > maxw) maxw = L;
        cnt++;
    }
    unsigned long colw = maxw + 2;
    unsigned long cols = 80 / colw;
    if (cols < 1) cols = 1;
    for (unsigned long i = 0; i < cnt; i++) {
        cake_write(1, names[i], nl[i]);
        if ((i + 1) % cols == 0 || i + 1 == cnt) cake_puts("\n");
        else for (unsigned long p = nl[i]; p < colw; p++) cake_puts(" ");
    }
    return 0;
}
