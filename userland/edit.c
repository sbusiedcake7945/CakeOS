#include "cake/syscall.h"

static inline long cake_create(const char *p, unsigned long l)
{
    return cake_sys3(13, (long)p, (long)l, 0);
}

static inline long cake_unlink(const char *p, unsigned long l)
{
    return cake_sys3(14, (long)p, (long)l, 0);
}

int main(int argc, char **argv)
{
    char line[256];

    if (argc < 2) {
        cake_puts("kullanim: edit <dosya>\n");
        return 1;
    }

    cake_unlink(argv[1], cake_strlen(argv[1]));
    if (cake_create(argv[1], cake_strlen(argv[1])) < 0) {
        cake_puts("edit: olusturulamadi\n");
        return 1;
    }

    long fd = cake_open(argv[1], cake_strlen(argv[1]));
    if (fd < 0) {
        cake_puts("edit: acilamadi\n");
        return 1;
    }

    cake_puts("satirlari gir, bitirmek icin tek basina '.'\n");

    for (;;) {
        long n = cake_read(0, line, 255);
        if (n <= 0) break;
        if (n == 1 && line[0] == '.') break;
        cake_write(fd, line, (unsigned long)n);
        cake_write(fd, "\n", 1);
    }

    cake_close(fd);
    cake_puts("kaydedildi\n");
    return 0;
}
