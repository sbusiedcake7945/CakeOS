#include "cake/syscall.h"

static unsigned long parsenum(const char *s)
{
    unsigned long v = 0;
    while (*s >= '0' && *s <= '9') { v = v * 10 + (*s - '0'); s++; }
    return v;
}

int main(int argc, char **argv)
{
    unsigned long want = 10;
    const char *fn = 0;
    int i = 1;

    while (i < argc) {
        if (argv[i][0] == '-' && argv[i][1] == 'n') {
            if (argv[i][2]) {
                want = parsenum(&argv[i][2]);
            } else if (i + 1 < argc) {
                want = parsenum(argv[i + 1]);
                i++;
            }
        } else if (argv[i][0] != '-') {
            fn = argv[i];
        }
        i++;
    }

    long fd = 0;
    int closeit = 0;
    if (fn) {
        fd = cake_open(fn, cake_strlen(fn));
        if (fd < 0) { cake_puts("head: cannot open: "); cake_puts(fn); cake_puts("\n"); return 1; }
        closeit = 1;
    }

    char buf[2048];
    unsigned long lines = 0;
    long n;
    while (lines < want && (n = cake_read(fd, buf, 2048)) > 0) {
        long end = 0;
        for (long j = 0; j < n; j++) {
            if (buf[j] == '\n') {
                lines++;
                if (lines >= want) { end = j + 1; break; }
            }
        }
        if (end == 0) end = n;
        cake_write(1, buf, end);
        if (lines >= want) break;
    }
    if (closeit) cake_close(fd);
    return 0;
}
