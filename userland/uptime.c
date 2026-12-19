#include "cake/syscall.h"

static void put_dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

int main(int argc, char **argv)
{
    long fd = 0;
    int closeit = 0;
    const char *fn = 0;
    if (argc >= 2) {
        fn = argv[1];
        fd = cake_open(fn, cake_strlen(fn));
        if (fd < 0) { cake_puts("uptime: cannot open: "); cake_puts(fn); cake_puts("\n"); return 1; }
        closeit = 1;
    }
    char buf[2048];
    unsigned long lines = 0, words = 0, chars = 0;
    int inword = 0;
    long n;
    while ((n = cake_read(fd, buf, 2048)) > 0) {
        for (long i = 0; i < n; i++) {
            char c = buf[i];
            chars++;
            if (c == '\n') lines++;
            if (c == ' ' || c == '\t' || c == '\n') inword = 0;
            else if (!inword) { inword = 1; words++; }
        }
    }
    if (closeit) cake_close(fd);
    put_dec(lines); cake_puts(" ");
    put_dec(words); cake_puts(" ");
    put_dec(chars);
    if (fn) { cake_puts(" "); cake_puts(fn); }
    cake_puts("\n");
    return 0;
}
