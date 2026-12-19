#include "cake/syscall.h"

struct utsname {
    char sysname[65];
    char nodename[65];
    char release[65];
    char version[65];
    char machine[65];
    char domainname[65];
};

static inline long cake_uname(struct utsname *u)
{
    return cake_sys3(63, (long)u, 0, 0);
}

static void putstr(const char *s) { cake_write(1, s, cake_strlen(s)); }

int main(int argc, char **argv)
{
    struct utsname u;
    int fs = 0, fn = 0, fr = 0, fv = 0, fm = 0, fa = 0;
    int i, j, first = 1;
    if (cake_uname(&u) < 0) { putstr("uname: failed\n"); return 1; }
    if (argc < 2) fs = 1;
    for (i = 1; i < argc; i++) {
        if (argv[i][0] != '-') { putstr("usage: uname [-snrvma]\n"); return 1; }
        for (j = 1; argv[i][j]; j++) {
            switch (argv[i][j]) {
            case 's': fs = 1; break;
            case 'n': fn = 1; break;
            case 'r': fr = 1; break;
            case 'v': fv = 1; break;
            case 'm': fm = 1; break;
            case 'a': fa = 1; break;
            default: putstr("usage: uname [-snrvma]\n"); return 1;
            }
        }
    }
    if (fa) { fs = 1; fn = 1; fr = 1; fv = 1; fm = 1; }
    if (fs) { putstr(u.sysname); first = 0; }
    if (fn) { if (!first) putstr(" "); putstr(u.nodename); first = 0; }
    if (fr) { if (!first) putstr(" "); putstr(u.release); first = 0; }
    if (fv) { if (!first) putstr(" "); putstr(u.version); first = 0; }
    if (fm) { if (!first) putstr(" "); putstr(u.machine); first = 0; }
    putstr("\n");
    return 0;
}
