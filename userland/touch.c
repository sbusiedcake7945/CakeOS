#include "cake/syscall.h"

static inline long cake_create(const char *p, unsigned long l)
{
    return cake_sys3(13, (long)p, (long)l, 0);
}

int main(int argc, char **argv)
{
    if (argc < 2) {
        cake_puts("kullanim: touch <dosya>...\n");
        return 1;
    }
    for (int i = 1; i < argc; i++) {
        if (cake_create(argv[i], cake_strlen(argv[i])) < 0) {
            cake_puts("touch: olusturulamadi: ");
            cake_puts(argv[i]);
            cake_puts("\n");
        }
    }
    return 0;
}
