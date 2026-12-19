#include "cake/syscall.h"

static char buf[32768];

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
        if (fd < 0) { cake_puts("tail: unable to open: "); cake_puts(fn); cake_puts("\n"); return 1; }
        closeit = 1;
    }

    long total = 0, n;
    while (total < 32768 && (n = cake_read(fd, buf + total, 32768 - total)) > 0) total += n;
    if (closeit) cake_close(fd);

    long total_lines = 0;
    int ends_nl = (total > 0 && buf[total - 1] == '\n');
    for (long j = 0; j < total; j++) if (buf[j] == '\n') total_lines++;
    if (!ends_nl && total > 0) total_lines++;

    long start_line = (long)total_lines - (long)want + 1;
    if (start_line < 1) start_line = 1;

    long from = 0;
    if (start_line > 1) {
        long seen = 0;
        for (long j = 0; j < total; j++) {
            if (buf[j] == '\n') {
                seen++;
                if (seen == start_line - 1) { from = j + 1; break; }
            }
        }
    }
    if (total > from) cake_write(1, buf + from, total - from);
    return 0;
}
