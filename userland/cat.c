#include "cake/syscall.h"

int main(int argc, char **argv)
{
    if (argc < 2) { cake_puts("usage: cat <file>...\n"); return 1; }
    int rc = 0;
    for (int i = 1; i < argc; i++) {
        long fd = cake_open(argv[i], cake_strlen(argv[i]));
        if (fd == -2) {
            cake_puts("cat: permission denied: ");
            cake_puts(argv[i]);
            cake_puts("\n");
            rc = 1;
            continue;
        }
        if (fd < 0) {
            cake_puts("cat: cannot open: ");
            cake_puts(argv[i]);
            cake_puts("\n");
            rc = 1;
            continue;
        }
        char buf[2048];
        long n;
        while ((n = cake_read(fd, buf, 2048)) > 0) cake_write(1, buf, n);
        cake_close(fd);
    }
    return rc;
}
